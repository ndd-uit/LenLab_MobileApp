import {
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { DemoModeService } from '../common/demo/demo-mode.service.js';
import { DemoStore } from '../common/demo/demo-store.js';
import { SupabaseService } from '../supabase/supabase.service.js';
import { QueryProductsDto } from './dto/product.dto.js';

@Injectable()
export class ProductsService {
  async categories() {
    if (this.demoMode.enabled) return [];
    const { data, error } = await this.supabase.client
      .from('categories')
      .select('id,name,icon')
      .eq('status', 'active')
      .order('name');
    if (error) throw new ServiceUnavailableException('Không thể tải danh mục');
    return data ?? [];
  }
  constructor(
    private readonly supabase: SupabaseService,
    private readonly demoMode: DemoModeService,
    private readonly demoStore: DemoStore,
  ) {}

  async findAll(query: QueryProductsDto) {
    if (this.demoMode.enabled) {
      return this.demoStore.getProducts({
        keyword: query.keyword,
        category: query.category,
        minPrice: query.minPrice,
        maxPrice: query.maxPrice,
        sortBy: query.sortBy,
        order: query.order,
        page: query.page ?? 1,
        limit: query.limit ?? 20,
      });
    }

    try {
      let qb = this.supabase.client
        .from('products')
        .select(
          '*, categories(id, name, slug, icon), product_variants(id, name, sku, price, old_price, stock, color, size), product_images(id, url, is_primary, sort_order)',
          { count: 'exact' },
        )
        .eq('status', 'active')
        .or('type.eq.physical,type.is.null');

      if (query.keyword) {
        qb = qb.ilike('name', `%${query.keyword}%`);
      }
      if (query.category) {
        qb = qb.eq('category_id', query.category);
      }
      if (query.minPrice) {
        qb = qb.gte('price', query.minPrice);
      }
      if (query.maxPrice) {
        qb = qb.lte('price', query.maxPrice);
      }
      if (query.sortBy) {
        qb = qb.order(query.sortBy, { ascending: query.order === 'asc' });
      } else {
        qb = qb
          .order('created_at', { ascending: false })
          .order('id', { ascending: true });
      }

      const page = query.page || 1;
      const limit = query.limit || 20;
      const offset = (page - 1) * limit;
      qb = qb.range(offset, offset + limit - 1);

      const { data, count, error } = await qb;

      if (error) {
        throw new ServiceUnavailableException(
          'Không thể tải danh sách sản phẩm',
        );
      }

      return {
        data: data ?? [],
        total: count ?? data?.length ?? 0,
        page,
        limit,
      };
    } catch (error) {
      if (error instanceof ServiceUnavailableException) throw error;
      throw new ServiceUnavailableException('Không thể tải danh sách sản phẩm');
    }
  }

  async findOne(id: string) {
    if (this.demoMode.enabled) {
      const product = this.demoStore.getProduct(id);
      if (!product)
        throw new NotFoundException(`Sản phẩm #${id} không tồn tại`);
      return product;
    }

    const { data: product, error } = await this.supabase.client
      .from('products')
      .select('*, categories(id, name), product_variants(*), product_images(*)')
      .eq('id', id)
      .eq('status', 'active')
      .or('type.eq.physical,type.is.null')
      .maybeSingle();

    if (error) {
      throw new ServiceUnavailableException('Không thể tải sản phẩm');
    }

    if (!product) {
      throw new NotFoundException(`Sản phẩm #${id} không tồn tại`);
    }

    return product;
  }
}
