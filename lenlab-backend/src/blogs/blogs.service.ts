import {
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { SupabaseService } from '../supabase/supabase.service.js';

@Injectable()
export class BlogsService {
  constructor(private readonly supabase: SupabaseService) {}

  async findAll() {
    const { data, error } = await this.supabase.client
      .from('blogs')
      .select(
        '*, blog_products(*, products(*, product_images(*), product_variants(*)))',
      )
      .eq('status', 'published')
      .order('created_at', { ascending: false });

    if (error) throw new ServiceUnavailableException('Không thể tải bài viết');
    return data ?? [];
  }

  async findOne(id: string) {
    const all = await this.findAll();
    const blog = all.find((b: any) => b.id === id || b.slug === id);
    if (!blog) throw new NotFoundException('Bài viết không tồn tại');
    return blog;
  }
}
