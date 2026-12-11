import {
  ConflictException,
  Injectable,
  ServiceUnavailableException,
} from '@nestjs/common';
import { ChatMessageDto, MaterialEstimateDto } from './dto/chatbot.dto.js';
import { GeminiService } from './gemini.service.js';
import {
  faqMatch,
  normalized,
  parseAnswer,
  type ChatAnswer,
} from './chatbot-context.js';
import { ChatRepository } from './chat.repository.js';
import { ChatTools } from './chat.tools.js';

/** Coordinates read-only tools, the provider and owned history. No database queries here. */
@Injectable()
export class ChatbotService {
  private readonly pending = new Set<string>();
  private active = 0;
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
  processMessage(
    userId: string | null,
    dto: ChatMessageDto,
    guestKey = 'guest',
  ) {
    return this.withinCapacity(userId ? `user:${userId}` : guestKey, () =>
      this.answer(userId, dto.message.trim()),
    );
  }
  private async answer(userId: string | null, message: string) {
    const deadline = Date.now() + 22000;
    const signal = AbortSignal.timeout(25000);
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
      const calls = await this.gemini.plan(message, history, deadline);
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
      );
      answer = parseAnswer(JSON.stringify(generated), ids);
      products = await this.repository.cards(answer.productIds, signal);
      answer.productIds = products.map((product) => product.id);
    }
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
      source: match ? 'faq' : 'gemini',
      timestamp: new Date().toISOString(),
      messages: messages.map((row) => ({
        ...row,
        products: row.sender_type === 'bot' ? products : [],
      })),
    };
  }
  estimateMaterial(dto: MaterialEstimateDto) {
    return this.withinCapacity('material-estimate', () =>
      this.gemini.estimateMaterial(dto.productType, dto.size),
    );
  }
  getChatHistory(userId: string, before?: string) {
    return this.repository.history(userId, before);
  }
}
