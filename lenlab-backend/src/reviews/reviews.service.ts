import {
  BadRequestException,
  ConflictException,
  Injectable,
  ServiceUnavailableException,
} from '@nestjs/common';
import { SupabaseService } from '../supabase/supabase.service.js';
import { CreateReviewDto } from './dto/review.dto.js';

@Injectable()
export class ReviewsService {
  constructor(private readonly supabase: SupabaseService) {}

  async getReviewsForProduct(productId: string) {
    const { data: reviews, error } = await this.supabase.client
      .from('reviews')
      .select('*, users(full_name, avatar)')
      .eq('product_id', productId)
      .eq('is_visible', true)
      .order('created_at', { ascending: false });

    if (error) throw new ServiceUnavailableException('Không thể tải đánh giá');
    return reviews ?? [];
  }

  async createReview(userId: string, productId: string, dto: CreateReviewDto) {
    const { data: order, error: orderError } = await this.supabase.client
      .from('orders')
      .select('id, order_items(product_id)')
      .eq('id', dto.orderId)
      .eq('user_id', userId)
      .eq('status', 'delivered')
      .maybeSingle();
    if (orderError)
      throw new ServiceUnavailableException('Không thể kiểm tra đơn hàng');
    if (
      !order ||
      !order.order_items?.some(
        (item: { product_id: string }) => item.product_id === productId,
      )
    ) {
      throw new BadRequestException(
        'Chỉ có thể đánh giá sản phẩm trong đơn hàng đã giao',
      );
    }
    const newReview = {
      user_id: userId,
      product_id: productId,
      order_id: dto.orderId,
      rating: dto.rating,
      comment: dto.comment || '',
      photos: dto.photos || [],
      is_visible: true,
      created_at: new Date().toISOString(),
    };

    const { data, error } = await this.supabase.client
      .from('reviews')
      .insert(newReview)
      .select()
      .maybeSingle();

    if (error?.code === '23505')
      throw new ConflictException(
        'Bạn đã đánh giá sản phẩm này trong đơn hàng.',
      );
    if (error || !data) {
      throw new ServiceUnavailableException('Không thể lưu đánh giá');
    }

    return data;
  }
}
