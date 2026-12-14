import { additionalFaq, currentFaq } from '../chatbot/guidance.js';
import { Injectable, ServiceUnavailableException } from '@nestjs/common';
import { SupabaseService } from '../supabase/supabase.service.js';
@Injectable()
export class ContentService {
  constructor(private readonly db: SupabaseService) {}
  async banners() {
    const { data, error } = await this.db.client
      .from('banners')
      .select('id,title,image,link')
      .eq('is_active', true)
      .order('sort_order')
      .order('id');
    if (error) throw new ServiceUnavailableException('Không thể tải banner');
    return data ?? [];
  }

  async faq(q?: string) {
    const { data, error } = await this.db.client
      .from('faq_items')
      .select('id,question,answer,category')
      .eq('is_active', true)
      .order('created_at');
    if (error)
      throw new ServiceUnavailableException('Không thể tải câu hỏi thường gặp');
    const rows = [
      ...(data ?? []).map(currentFaq),
      ...additionalFaq(data ?? []).map(
        ({ id, category, question, answer }) => ({
          id,
          category,
          question,
          answer,
        }),
      ),
    ];
    const keyword = q?.trim().toLowerCase();
    return keyword
      ? rows.filter((item) =>
          `${item.question} ${item.answer}`.toLowerCase().includes(keyword),
        )
      : rows;
  }
}
