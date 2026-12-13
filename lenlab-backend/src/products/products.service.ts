import {
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { DemoModeService } from '../common/demo/demo-mode.service.js';
import { DemoStore } from '../common/demo/demo-store.js';
import { SupabaseService } from '../supabase/supabase.service.js';
import { QueryProductsDto } from './dto/product.dto.js';

import { deliveredCount, deliveredStatuses, salesProjection } from './delivered-sales.js';

function storefrontProduct(row: any) {
  const variants = (row.product_variants ?? []).filter((v: any) => v.is_sellable !== false);
  const available = variants.filter((v: any) => v.stock > 0);
  const prices = available.map((v: any) => Number(v.price));
  const price = prices.length ? Math.min(...prices) : row.price;
  const originals = new Set(available.filter((v: any) => Number(v.price) === price)
    .map((v: any) => v.old_price ?? null));
  const { matching, sales, ...product } = row;
  return { ...product, delivered_count: deliveredCount(sales), product_variants: variants, price,
    old_price: originals.size === 1 ? [...originals][0] : null,
    maximum_price: prices.length ? Math.max(...prices) : price,
    stock: available.reduce((sum:number,v:any)=>sum+Number(v.stock),0) };
}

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
          '*, categories(id, name, slug, icon), product_variants(id, name, sku, price, old_price, stock, image_id, is_sellable, color, size), product_images(id, url, is_primary, sort_order)' +
            ', matching:product_variants!inner(),' + salesProjection,
          { count: 'exact' },
        )
        .eq('status', 'active')
        .in('sales.orders.status', deliveredStatuses)
      .or('type.eq.physical,type.is.null');

      if (query.keyword) {
        qb = qb.ilike('name', `%${query.keyword}%`);
      }
      if (query.category) {
        qb = qb.eq('category_id', query.category);
      }
      // Filter parents before count/range, while preserving sold-out choices for the picker.
      qb = qb.gt('matching.stock', 0).eq('matching.is_sellable', true);
      if (query.minPrice != null) qb = qb.gte('matching.price', query.minPrice);
      if (query.maxPrice != null) qb = qb.lte('matching.price', query.maxPrice);
      if (query.sortBy === 'price') {
        // The legacy products.price is not the selling price. Sort before paging.
        const page = query.page || 1;
        const limit = query.limit || 20;
        const offset = (page - 1) * limit;
        const products: ReturnType<typeof storefrontProduct>[] = [];
        const ordered = qb.order('id', { ascending: true });
        while (true) {
          const {data,count,error} = await ordered.range(products.length, products.length + 199);
          if (error) throw new ServiceUnavailableException('Không tải được danh sách sản phẩm');
          if (!data?.length) break;
          products.push(...data.map(storefrontProduct));
          if (products.length >= (count ?? products.length)) break;
        }
        const direction = query.order === 'asc' ? 1 : -1;
        products.sort((a,b)=>direction*(a.price-b.price));
        return {data:products.slice(offset,offset+limit),total:products.length,page,limit};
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
        data: (data ?? []).map(storefrontProduct),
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
      .select('*, categories(id, name), product_variants(*), product_images(*),' + salesProjection)
      .eq('id', id)
      .eq('status', 'active')
      .in('sales.orders.status', deliveredStatuses)
      .or('type.eq.physical,type.is.null')
      .maybeSingle();

    if (error) {
      throw new ServiceUnavailableException('Không thể tải sản phẩm');
    }

    if (!product) {
      throw new NotFoundException(`Sản phẩm #${id} không tồn tại`);
    }

    return storefrontProduct(product);
  }
}
