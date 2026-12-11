import { BadRequestException, Injectable } from '@nestjs/common';
import { Type, type FunctionDeclaration } from '@google/genai';
import { ChatRepository } from './chat.repository.js';
import { catalogContext, normalized } from './chatbot-context.js';

export interface ChatToolCall {
  name: string;
  args: Record<string, unknown>;
}
export const chatToolDeclarations: FunctionDeclaration[] = [
  {
    name: 'searchProducts',
    description:
      'Tìm sản phẩm còn hàng theo tên tiếng Việt có dấu và ngân sách VND. Dùng từ khóa rộng như "mũ", "túi", không dùng cả câu. query rỗng để xem một số sản phẩm.',
    parameters: {
      type: Type.OBJECT,
      properties: {
        query: { type: Type.STRING },
        minPrice: { type: Type.NUMBER },
        maxPrice: {
          type: Type.NUMBER,
          description:
            'Giá trần bao gồm. Nếu khách muốn dưới 100.000đ thì dùng 99999.',
        },
      },
      required: ['query'],
    },
  },
  {
    name: 'getProductOptions',
    description:
      'Xem giá và phân loại hiện còn hàng của đúng ID sản phẩm, kể cả sản phẩm vừa được gợi ý trong lịch sử. Không đoán ID.',
    parameters: {
      type: Type.OBJECT,
      properties: { productId: { type: Type.STRING } },
      required: ['productId'],
    },
  },
  {
    name: 'lookupFaq',
    description:
      'Tra chính sách và hướng dẫn mua hàng. Câu hỏi cần nhân viên hoặc ngoài phạm vi cũng dùng hàm này, không đoán dữ liệu riêng tư.',
    parameters: {
      type: Type.OBJECT,
      properties: { query: { type: Type.STRING } },
      required: ['query'],
    },
  },
];

@Injectable()
export class ChatTools {
  constructor(private readonly repository: ChatRepository) {}
  async execute(
    call: ChatToolCall,
    faq: { question: string; answer: string; keywords?: string[] }[],
    signal?: AbortSignal,
  ) {
    const args = call.args;
    if (!args || typeof args !== 'object' || Array.isArray(args))
      return this.invalid();
    if (call.name === 'searchProducts') {
      const query = this.text(args.query, 80);
      const min = args.minPrice ?? 0,
        max = args.maxPrice ?? 1_000_000_000;
      if (
        typeof min !== 'number' ||
        typeof max !== 'number' ||
        !Number.isFinite(min) ||
        !Number.isFinite(max) ||
        min < 0 ||
        max < min ||
        max > 1_000_000_000
      )
        return this.invalid();
      return {
        products: catalogContext(
          await this.repository.searchProducts(query, min, max, signal),
        ),
        limited: true,
      };
    }
    if (call.name === 'getProductOptions') {
      const id = this.text(args.productId, 36);
      if (
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
          id,
        )
      )
        return this.invalid();
      return {
        products: catalogContext(await this.repository.products([id], signal)),
        limited: false,
      };
    }
    if (call.name === 'lookupFaq') {
      const query = normalized(this.text(args.query, 200));
      const terms = query.split(' ').filter((word) => word.length > 1);
      const matches = faq
        .map((item) => {
          const text = normalized(
            item.question + ' ' + (item.keywords ?? []).join(' '),
          );
          return {
            item,
            score: terms.filter((word) => ` ${text} `.includes(` ${word} `))
              .length,
          };
        })
        .filter((item) => item.score > 0)
        .sort((a, b) => b.score - a.score)
        .slice(0, 3);
      return {
        faq: matches.map(({ item }) => ({
          question: item.question,
          answer: item.answer,
        })),
        products: [],
      };
    }
    return this.invalid();
  }
  private text(value: unknown, max: number): string {
    if (typeof value !== 'string' || value.length > max) return this.invalid();
    return value.trim();
  }
  private invalid(): never {
    throw new BadRequestException(
      'Trợ lý chưa xác định được yêu cầu. Bạn thử hỏi rõ hơn nhé.',
    );
  }
}
