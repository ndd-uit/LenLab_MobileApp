import { supportIntent } from './support-intent.js';
import { catalogAdvice } from './catalog-advisor.js';
import { careIntent } from './care-intent.js';
import { relevantIds } from './relevance.js';
import { additionalFaq, currentFaq } from './guidance.js';
import { ChatKnowledge } from './chat-knowledge.js';
import { preferences, continuation } from './chat-memory.js';
import {
  ConflictException,
  Optional,
  Injectable,
  Logger,
  ServiceUnavailableException,
} from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import { ChatMessageDto } from './dto/chatbot.dto.js';
import { GeminiService, type GeminiTurn } from './gemini.service.js';
import {
  catalogContext,
  faqMatch,
  normalized,
  parseAnswer,
  type ChatAnswer,
  type ChatResponse,
} from './chatbot-context.js';
import { ChatRepository } from './chat.repository.js';
import { ChatTools } from './chat.tools.js';
import {
  mentionedKind,
  matchesKind,
  matchesColor,
  budgetRequest,
  directProductQuery,
  shoppingFallback,
} from './shopping-fallback.js';
import {
  groundedIntro,
  noBudgetMatch,
  presentProductAnswer,
} from './chat.presenter.js';

/** Coordinates read-only tools, the provider and owned history. No database queries here. */
@Injectable()
export class ChatbotService {
  private readonly pending = new Set<string>();
  private active = 0;
  private readonly logger = new Logger(ChatbotService.name);
  constructor(
    private readonly repository: ChatRepository,
    private readonly gemini: GeminiService,
    private readonly tools: ChatTools,
    @Optional() private readonly knowledge?: ChatKnowledge,
  ) {}

  private async withinCapacity<T>(key: string, action: () => Promise<T>) {
    if (this.pending.has(key))
      throw new ConflictException(
        'Trợ lý đang trả lời tin nhắn trước. Vui lòng chờ một chút.',
      );
    if (this.active >= 4)
      throw new ServiceUnavailableException(
        'Trợ lý đang bận. Vui lòng thử lại sau ít phút.',
      );
    this.pending.add(key);
    this.active++;
    try {
      return await action();
    } finally {
      this.pending.delete(key);
      this.active--;
    }
  }
  async processMessage(
    userId: string | null,
    dto: ChatMessageDto,
    guestKey = 'guest',
  ) {
    const deadline = Date.now() + 22000;
    const signal = AbortSignal.timeout(25000);
    const message = dto.message.trim();
    if (userId && dto.requestId) {
      const ownerId = randomUUID();
      const claim = await this.repository.claimRequest(
        userId,
        dto.requestId,
        message,
        ownerId,
        signal,
      );
      if (claim.status === 'completed') return claim.response;
      if (claim.status === 'pending')
        throw new ConflictException(
          'Tin nhắn này đang được xử lý. Vui lòng chờ một chút rồi thử lại.',
        );
      if (claim.status === 'conflict')
        throw new ConflictException(
          'Mã lần gửi đã dùng cho nội dung khác. Vui lòng gửi lại tin nhắn mới.',
        );
      try {
        return await this.withinCapacity(`user:${userId}`, () =>
          this.answer(userId, message, deadline, signal, {
            requestId: dto.requestId!,
            ownerId,
          }),
        );
      } catch (error) {
        // Completed receipts survive release, including commits whose HTTP response was lost.
        try {
          await this.repository.releaseRequest(userId, dto.requestId, ownerId);
        } catch {
          this.logger.warn('chatbot_request_release_failed');
        }
        throw error;
      }
    }
    // Compatibility for old app builds; new authenticated clients always send requestId.
    return this.withinCapacity(userId ? `user:${userId}` : guestKey, () =>
      this.answer(userId, message, deadline, signal),
    );
  }
  private async answer(
    userId: string | null,
    message: string,
    deadline: number,
    signal: AbortSignal,
    receipt?: { requestId: string; ownerId: string },
  ): Promise<ChatResponse> {
    const originalMessage = message;
    // Avoid interpreting the colloquial first-person pronoun as the bag category.
    message = message.replace(
      /^tui (?=muốn|cần|thích|đang|muon|can|thich|dang)/i,
      'tôi ',
    );
    const existing = (await this.repository.faq(signal)).map(currentFaq);
    const tips = additionalFaq(existing);
    const faq = [...existing, ...tips];
    const gift =
      /\b(qua tang|lam qua|mua qua|tang cho|tang ban|tang me|tang bo|tang dong nghiep|tang nguoi yeu|tang sinh nhat|qua cho|qua sinh nhat)\b/.test(
        normalized(message),
      );
    const buying =
      gift ||
      /\b(tim|mua|muon|goi y|tu van|phoi|phu hop|mau khac|so sanh|hop voi|chon|ngan sach|duoi|gia|bao nhieu|phan loai|mau|size|san pham nao|xem)\b/.test(
        normalized(message),
      );
    const explicit = directProductQuery(message);
    const budget = budgetRequest(message);
    const direct = explicit ?? budget?.query;
    const greeting =
      /^(?:hello+|hi|alo|xin chao|chao)(?: ban| shop| lenlab)?$/.test(
        normalized(message),
      );
    const match = greeting
      ? { answer: 'Chào bạn! Bạn muốn tìm món gì ở LENLAB hôm nay?' }
      : (faq.find((row) => normalized(row.question) === normalized(message)) ??
        supportIntent(message, faq) ??
        careIntent(message, faq) ??
        (buying || direct ? undefined : faqMatch(message, faq)) ??
        (!gift &&
        !/\b(mua|tim|duoi|goi y|bao nhieu|tam gia)\b/.test(normalized(message))
          ? faqMatch(message, tips)
          : undefined));
    let answer: ChatAnswer;
    let resolution: ChatResponse['resolution'] = match ? 'faq' : 'catalog';
    let products: Awaited<ReturnType<ChatRepository['cards']>> = [];
    const reset =
      /\b(bat dau lai|bo qua yeu cau|thoi gio|doi sang|chuyen sang)\b/;
    const recent =
      userId && !direct && !match && !reset.test(normalized(message))
        ? await this.repository.recentHistory(userId, signal)
        : [];
    const boundary = recent
      .map((t) => t.role === 'user' && reset.test(normalized(t.text)))
      .lastIndexOf(true);
    const history = recent.slice(Math.max(0, boundary));
    const advice =
      !match && !direct
        ? await catalogAdvice(this.repository, history, message, signal)
        : undefined;
    if (advice) {
      answer = advice.answer;
      products = advice.products;
    } else if (match) {
      answer = { reply: match.answer, productIds: [] };
    } else {
      const memory = preferences(history, message);
      const follow = continuation(history, message, memory);
      const alternative = follow?.more ? follow : undefined;
      const priced =
        budget ??
        follow?.priced ??
        (!direct ? budgetRequest(message, history) : undefined);
      const query = direct ?? follow?.query ?? priced?.query;
      const need = normalized(message);
      const purposeKind = /\b(lanh chan|giu am chan)\b/.test(need)
        ? 'tất len'
        : /\b(lanh tay|giu am tay)\b/.test(need)
          ? 'găng tay'
          : /\btreo .* (cap|ba lo|balo)\b/.test(need)
            ? 'móc khóa'
            : undefined;
      const requested =
        query ??
        purposeKind ??
        (!/\b(khong lay|khong muon|khong thich|tru|phoi|thay cho|hop voi|ngoai)\b/.test(
          normalized(message),
        )
          ? mentionedKind(normalized(message))
          : undefined);
      const sameKind = (name: string) =>
        !requested || matchesKind(name, requested);
      const turn: GeminiTurn = { remainingCalls: 6, retried: false };

      const changing =
        !!alternative ||
        /\b(mau khac|mon khac|cai khac|khac khong|khac nua|khac di)\b/.test(
          normalized(message),
        );
      const fallback = shoppingFallback(
        follow
          ? [
              follow.priceOnly ? 'một mẫu' : '',
              follow.query,
              memory.color,
              memory.size && 'size ' + memory.size,
            ]
              .filter(Boolean)
              .join(' ')
          : (query ?? message),
        query ? [] : history,
        changing,
        follow?.purpose ? 3 : 2,
      );
      // Reserve time for product retrieval and rechecking live cards if a provider stalls.
      const recoverLookup =
        !!this.knowledge &&
        /\b(tim|mua|mau|san pham|mon|goi y|xem|phoi|hop voi|lien quan|tu van|tang|phu kien)\b/.test(
          need,
        ) &&
        !/\b(don hang|doi tra|bao hanh|giao hang|thanh toan|chuyen khoan|khieu nai|huong dan|giat)\b/.test(
          need,
        );
      let local = !!query;
      resolution = query ? 'catalog' : 'gemini';
      const unavailable = (): ChatAnswer => {
        resolution = 'unavailable';
        return {
          reply:
            buying || gift
              ? 'Mình chưa đối chiếu được mẫu phù hợp lúc này. Bạn cho mình biết loại sản phẩm và khoảng giá muốn tìm, hoặc nhắn Trung tâm hỗ trợ nhé.'
              : 'Mình chưa tra được thông tin này. Bạn có thể thử lại sau hoặc nhắn Trung tâm hỗ trợ để được kiểm tra nhé.',
          productIds: [],
        };
      };
      // A standalone catalog discovery request already determines the tool.
      // Keep planning for follow-ups, mixed intents and ambiguous questions.
      const discovery =
        recoverLookup &&
        !history.length &&
        !gift &&
        !changing &&
        /^(?:co mon nao lien quan|(?:minh |toi |em )?(?:dang )?(?:tim|muon tim|can tim|cho xem|muon xem) (?:mau|mon|san pham))\b/.test(
          need,
        ) &&
        !/\b(so sanh|doi|lich su|chinh sach|phi ship|voucher|va ca)\b/.test(
          need,
        );
      const calls =
        query || discovery
          ? [
              {
                name: 'searchProducts',
                args: {
                  query: query ?? '',
                  ...(priced ? { maxPrice: priced.maxPrice } : {}),
                },
              },
            ]
          : await this.gemini
              .plan(message, history, deadline - 6500, turn)
              .catch((error) => {
                if (!(error instanceof ServiceUnavailableException))
                  throw error;
                local = true;
                resolution = 'fallback';
                if (!fallback && !recoverLookup) return [];
                return [{ name: 'searchProducts', args: { query: '' } }];
              });
      const lastIds = alternative
        ? [...alternative.seen]
        : changing
          ? (history
              .slice()
              .reverse()
              .find(
                (t) =>
                  t.role === 'model' &&
                  t.text.includes('ID sản phẩm đã gợi ý: '),
              )
              ?.text.split('ID sản phẩm đã gợi ý: ')
              .pop()
              ?.split(', ') ?? [])
          : [];
      if (gift) {
        for (const call of calls) {
          if (
            call.name === 'searchProducts' &&
            typeof call.args.query === 'string' &&
            /^(qua|qua tang|qua sinh nhat|qua luu niem|gift)$/.test(
              normalized(call.args.query),
            )
          ) {
            call.args = { ...call.args, query: '' };
          }
        }
        if (
          !calls.some((call) => call.name !== 'lookupFaq') &&
          calls.length < 3 &&
          !/\d/.test(message)
        ) {
          calls.push({ name: 'searchProducts', args: { query: '' } });
        }
      }
      if (
        purposeKind &&
        calls.length < 3 &&
        !calls.some(
          (c) => c.name === 'searchProducts' && c.args.query === purposeKind,
        )
      ) {
        calls.push({ name: 'searchProducts', args: { query: purposeKind } });
      }
      const docs =
        !query &&
        this.knowledge &&
        calls.some((c) => c.name !== 'getProductOptions')
          ? await this.knowledge.search(
              [memory.kind, memory.recipient, memory.color, message]
                .filter(Boolean)
                .join(' '),
              signal,
            )
          : [];
      // One plan, at most 3 read-only operations, one final answer. No agent loop.
      const results = await Promise.all(
        calls.map((call) => this.tools.execute(call, faq, signal, docs)),
      );
      const cap = priced?.maxPrice ?? memory.maxPrice;
      const constrained = requested && (memory.color || memory.size);
      const matchesOption = (
        name: string,
        v: { color?: string | null; size?: string | null },
        price: number,
      ) =>
        (cap === undefined || price <= cap) &&
        (!memory.size || normalized(v.size ?? '') === memory.size) &&
        (!memory.color || matchesColor(name, v.color, memory.color));
      for (const result of results) {
        result.products = result.products.filter(
          (item) =>
            sameKind(item.name) &&
            (!constrained ||
              item.options.some(
                (v: { color?: string; size?: string; priceVnd: number }) =>
                  matchesOption(item.name, v, v.priceVnd),
              )) &&
            (!follow?.recall ||
              !follow.seen.size ||
              follow.seen.has(item.id)) &&
            !lastIds.includes(item.id) &&
            !memory.excluded.some((kind) =>
              (' ' + normalized(item.name) + ' ').includes(' ' + kind + ' '),
            ) &&
            (cap === undefined || item.minPriceVnd <= cap),
        );
      }
      const ids = [
        ...new Set(
          results.flatMap((result) => result.products.map((row) => row.id)),
        ),
      ];
      const candidates = [
        ...new Map(
          results
            .flatMap((result) => result.products)
            .map((item) => [item.id, item]),
        ).values(),
      ];
      // A changed budget should surface fresh options first, but never hide all matches.
      const fresh = follow?.priceOnly
        ? candidates.filter((p) => !follow.seen.has(p.id))
        : [];
      const recover = (): ChatAnswer => {
        if (recoverLookup && !changing && !query) {
          const hits = relevantIds(message, candidates, [], true);
          if (hits.length)
            return {
              reply: 'Gợi ý theo mô tả sản phẩm',
              productIds: hits,
              mode: 'recommend',
              ask: 'none',
            };
        }
        if (fallback) {
          const recovered = fallback(fresh.length ? fresh : candidates);
          if (
            !recovered.productIds.length &&
            !calls.some(
              (c) =>
                c.name === 'searchProducts' || c.name === 'getProductOptions',
            )
          )
            return unavailable();
          return recovered;
        }
        return unavailable();
      };
      const useLocal = local && (!query || fallback || recoverLookup);
      if (!useLocal) resolution = 'gemini';
      const generated = useLocal
        ? recover()
        : await this.gemini
            .generateAnswer(
              message,
              JSON.stringify({
                preferences: memory,
                currency: 'VND',
                toolResults: results,
              }),
              history,
              ids,
              deadline - 2200,
              turn,
            )
            .catch((error) => {
              if (!(error instanceof ServiceUnavailableException)) throw error;
              local = true;
              resolution = 'fallback';
              return recover();
            });
      answer = parseAnswer(JSON.stringify(generated), ids);
      if (
        gift &&
        !history.length &&
        /^(co cai nao phu hop de lam qua tang khong|goi y qua tang|mua qua|tim qua tang|qua tang)$/.test(
          normalized(message),
        ) &&
        !answer.productIds.length &&
        calls.some(
          (call) => call.name === 'searchProducts' && call.args.query === '',
        )
      ) {
        answer = fallback?.(candidates) ?? answer;
      }
      if (
        (answer.ask === 'budget' && cap !== undefined) ||
        (answer.ask === 'recipient' && memory.recipient) ||
        (answer.ask === 'color' && memory.color)
      )
        answer.ask = 'none';
      if (direct && !answer.productIds.length) answer.ask = 'none';
      if (gift && !memory.recipient && answer.productIds.length && !answer.ask)
        answer.ask = 'recipient';
      if (memory.recipient && !answer.ask && (gift || answer.mode === 'gift'))
        answer.ask = 'none';
      if (gift && (!answer.mode || answer.mode === 'clarify'))
        answer.mode = 'gift';
      if (follow?.purpose && memory.gift && answer.productIds.length)
        answer.mode = 'gift';
      if (follow?.recall || constrained) answer.mode = 'detail';
      if (
        !query &&
        !changing &&
        !gift &&
        answer.mode !== 'compare' &&
        calls.some((c) => c.name === 'searchProducts')
      )
        answer.productIds = relevantIds(message, candidates, answer.productIds);
      if (purposeKind && !answer.productIds.length && candidates.length) {
        const relevant = candidates.find(
          (c) =>
            !memory.color ||
            c.options.some((v: { color?: string }) =>
              matchesColor(c.name, v.color, memory.color!),
            ),
        );
        if (relevant) answer.productIds = [relevant.id];
      }
      if (changing && answer.productIds.length) answer.mode = 'alternative';
      products = (
        await this.repository.cards(answer.productIds, signal)
      ).filter((p) => sameKind(p.name));
      if (constrained || cap !== undefined) {
        products = products.flatMap((p) => {
          const variants = p.variants.filter(
            (v: (typeof p.variants)[number]) =>
              constrained
                ? matchesOption(p.name, v, v.price)
                : cap === undefined || v.price <= cap,
          );
          const prices = variants.map(
            (v: (typeof p.variants)[number]) => v.price,
          );
          return variants.length
            ? [
                {
                  ...p,
                  variants,
                  price: Math.min(...prices),
                  maxPrice: Math.max(...prices),
                },
              ]
            : [];
        });
      }
      const top = candidates.find((p) => p.id === products[0]?.id);
      const intro =
        top &&
        !local &&
        generated.productIds[0] === top.id &&
        answer.mode !== 'detail' &&
        answer.mode !== 'compare'
          ? groundedIntro(generated.reply, top.name, top.description, message)
          : undefined;
      if (constrained && !products.length) {
        answer = {
          reply:
            'Mình chưa tìm thấy mẫu ' +
            requested +
            ' còn hàng khớp lựa chọn này. Bạn muốn thử màu hoặc kích thước khác không?',
          productIds: [],
        };
      } else if (alternative && !priced && !products.length) {
        answer = {
          reply:
            'Mình chưa tìm thấy mẫu ' +
            alternative.query +
            ' nào khác phù hợp. Bạn muốn thử loại sản phẩm khác không?',
          productIds: [],
        };
      } else if (priced && !products.length) {
        const alternatives = await this.repository.searchProducts(
          priced.query,
          priced.maxPrice + 1,
          undefined,
          signal,
        );
        answer = noBudgetMatch(
          priced.query,
          priced.amount,
          priced.strict,
          catalogContext(alternatives)
            .filter((p) => sameKind(p.name))
            .filter((p) => !lastIds.includes(p.id))
            .map((p) => p.minPriceVnd),
          Boolean(alternative || lastIds.length),
        );
      } else if ((resolution as ChatResponse['resolution']) !== 'unavailable')
        answer = presentProductAnswer(
          answer,
          products,
          calls.some(
            (call) =>
              call.name === 'searchProducts' ||
              call.name === 'getProductOptions',
          ),
          results.flatMap((result) =>
            'faq' in result ? (result.faq ?? []) : [],
          ),
          intro,
        );
    }
    const source = match ? 'faq' : 'gemini';
    if (userId && receipt)
      return {
        ...(await this.repository.completeRequest(
          userId,
          receipt.requestId,
          receipt.ownerId,
          answer.reply,
          answer.productIds,
          products,
          source,
          signal,
        )),
        resolution,
      };
    const messages = userId
      ? await this.repository.savePair(
          userId,
          originalMessage,
          answer.reply,
          answer.productIds,
          signal,
        )
      : [];
    return {
      reply: answer.reply,
      products,
      sender: 'bot',
      source,
      resolution,
      timestamp: new Date().toISOString(),
      messages: messages.map((row) => ({
        ...row,
        products: row.sender_type === 'bot' ? products : [],
      })),
    };
  }
  getChatHistory(userId: string, before?: string) {
    return this.repository.history(userId, before);
  }
}
