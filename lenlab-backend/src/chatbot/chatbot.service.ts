import { Injectable, ServiceUnavailableException } from '@nestjs/common';
import { SupabaseService } from '../supabase/supabase.service.js';
import { ChatMessageDto, MaterialEstimateDto } from './dto/chatbot.dto.js';
import { GeminiService } from './gemini.service.js';

@Injectable()
export class ChatbotService {
  constructor(
    private readonly supabase: SupabaseService,
    private readonly geminiService: GeminiService,
  ) {}

  async processMessage(userId: string | null, dto: ChatMessageDto) {
    const { data: faq, error: faqError } = await this.supabase.client
      .from('faq_items')
      .select('question,answer,keywords')
      .eq('is_active', true);
    if (faqError)
      throw new ServiceUnavailableException('Không thể tải dữ liệu hỗ trợ');
    const lower = dto.message.trim().toLowerCase();
    const match = faq?.find(
      (item) =>
        item.question.toLowerCase() === lower ||
        (item.keywords as string[] | null)?.some(
          (keyword) => keyword.trim() && lower.includes(keyword.toLowerCase()),
        ),
    );
    const answer =
      match?.answer ??
      (await this.geminiService.generateAnswer(
        dto.message,
        JSON.stringify(faq ?? []),
      ));

    // Lưu lại lịch sử hội thoại nếu user đã đăng nhập
    if (userId) {
      const { error } = await this.supabase.client
        .from('chat_messages')
        .insert([
          { user_id: userId, sender_type: 'user', content: dto.message },
          { user_id: userId, sender_type: 'bot', content: answer },
        ]);
      if (error)
        throw new ServiceUnavailableException(
          'Không lưu được hội thoại. Vui lòng thử lại.',
        );
    }

    return {
      reply: answer,
      sender: 'bot',
      source: match ? 'faq' : 'gemini',
      timestamp: new Date().toISOString(),
    };
  }

  async estimateMaterial(dto: MaterialEstimateDto) {
    return this.geminiService.estimateMaterial(dto.productType, dto.size);
  }

  async getChatHistory(userId: string) {
    const { data: messages, error } = await this.supabase.client
      .from('chat_messages')
      .select('*')
      .eq('user_id', userId)
      .order('created_at', { ascending: true });

    if (error)
      throw new ServiceUnavailableException('Không thể tải lịch sử trò chuyện');
    return messages || [];
  }
}
