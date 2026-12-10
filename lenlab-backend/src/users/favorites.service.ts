import { Injectable, NotFoundException, ServiceUnavailableException } from '@nestjs/common';
import { SupabaseService } from '../supabase/supabase.service.js';
import { DemoModeService } from '../common/demo/demo-mode.service.js';
import { DemoStore } from '../common/demo/demo-store.js';

@Injectable()
export class FavoritesService {
  private readonly demo = new Map<string, Set<string>>();
  constructor(private readonly db: SupabaseService, private readonly mode: DemoModeService,
    private readonly store: DemoStore) {}

  async list(userId: string) {
    if (this.mode.enabled) return { productIds: [...(this.demo.get(userId) ?? [])] };
    const productIds: string[] = [];
    for (let offset = 0; ; offset += 1000) {
      const { data, error } = await this.db.client.from('customer_favorites')
        .select('product_id').eq('user_id', userId).order('product_id').range(offset, offset + 999);
      if (error) throw new ServiceUnavailableException('Không thể tải sản phẩm yêu thích');
      productIds.push(...(data ?? []).map(row => row.product_id));
      if (!data || data.length < 1000) break;
    }
    return { productIds };
  }

  async save(userId: string, productId: string) {
    if (this.mode.enabled) {
      if (!this.store.getProduct(productId)?.published) throw new NotFoundException('Sản phẩm không còn được bán');
      const ids = this.demo.get(userId) ?? new Set<string>();
      ids.add(productId);
      this.demo.set(userId, ids);
    } else {
      const { data, error } = await this.db.client.from('products').select('id')
        .eq('id', productId).eq('status', 'active').or('type.eq.physical,type.is.null').maybeSingle();
      if (error) throw new ServiceUnavailableException('Không thể kiểm tra sản phẩm');
      if (!data) throw new NotFoundException('Sản phẩm không còn được bán');
      const result = await this.db.client.from('customer_favorites').upsert(
        { user_id: userId, product_id: productId },
        { onConflict: 'user_id,product_id', ignoreDuplicates: true },
      );
      if (result.error) throw new ServiceUnavailableException('Không thể lưu sản phẩm yêu thích');
    }
    return { productId, saved: true };
  }

  async remove(userId: string, productId: string) {
    if (this.mode.enabled) this.demo.get(userId)?.delete(productId);
    else {
      const { error } = await this.db.client.from('customer_favorites').delete()
        .eq('user_id', userId).eq('product_id', productId);
      if (error) throw new ServiceUnavailableException('Không thể bỏ yêu thích');
    }
    return { productId, saved: false };
  }
}
