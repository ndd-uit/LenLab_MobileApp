import {
  ConflictException,
  Injectable,
  Logger,
  ServiceUnavailableException,
} from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import { ChatMessageDto } from './dto/chatbot.dto.js';
import { GeminiService, type GeminiTurn } from './gemini.service.js';
import {
  faqMatch,
  normalized,
  parseAnswer,
  type ChatAnswer,
  type ChatResponse,
} from './chatbot-context.js';
import { ChatRepository } from './chat.repository.js';
import { ChatTools } from './chat.tools.js';
import { presentProductAnswer } from './chat.presenter.js';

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
    const faq = await this.repository.faq(signal);
    const buying =
      /\b(tim|mua|muon|goi y|tu van|chon|ngan sach|duoi|gia|bao nhieu|phan loai|mau|size|san pham nao|xem)\b/.test(
        normalized(message),
      );
    const match = buying ? undefined : faqMatch(message, faq);
    let answer: ChatAnswer;
    let products: Awaited<ReturnType<ChatRepository['cards']>> = [];
    if (match) {
      answer = { reply: match.answer, productIds: [] };
    } else {
      const history = userId
        ? await this.repository.recentHistory(userId, signal)
        : [];
      const turn: GeminiTurn = { remainingCalls: 6, retried: false };
      const calls = await this.gemini.plan(message, history, deadline, turn);
      // One plan, at most 3 read-only operations, one final answer. No agent loop.
      const results = await Promise.all(
        calls.map((call) => this.tools.execute(call, faq, signal)),
      );
      const ids = [
        ...new Set(
          results.flatMap((result) => result.products.map((row) => row.id)),
        ),
      ];
      const generated = await this.gemini.generateAnswer(
        message,
        JSON.stringify({ currency: 'VND', toolResults: results }),
        history,
        ids,
        deadline,
        turn,
      );
      answer = parseAnswer(JSON.stringify(generated), ids);
      products = await this.repository.cards(answer.productIds, signal);
      answer = presentProductAnswer(
        answer,
        products,
        calls.some(
          (call) =>
            call.name === 'searchProducts' || call.name === 'getProductOptions',
        ),
        results.flatMap((result) =>
          'faq' in result ? (result.faq ?? []) : [],
        ),
      );
    }
    const source = match ? 'faq' : 'gemini';
    if (userId && receipt)
      return this.repository.completeRequest(
        userId,
        receipt.requestId,
        receipt.ownerId,
        answer.reply,
        answer.productIds,
        products,
        source,
        signal,
      );
    const messages = userId
      ? await this.repository.savePair(
          userId,
          message,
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
