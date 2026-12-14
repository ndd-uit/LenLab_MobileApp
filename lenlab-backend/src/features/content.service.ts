import { readFaqCatalog } from './faq-catalog.js';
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
    const catalog = await readFaqCatalog(this.db);
    const rows = catalog.rows
      .filter((row) => row.is_active)
      .map(({ id, category, question, answer }) => ({
        id,
        category,
        question,
        answer,
      }));
    const keyword = q?.trim().toLowerCase();
    return keyword
      ? rows.filter((item) =>
          `${item.question} ${item.answer}`.toLowerCase().includes(keyword),
        )
      : rows;
  }
}
