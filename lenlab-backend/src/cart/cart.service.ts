import { BadRequestException, Injectable, ServiceUnavailableException } from '@nestjs/common';
import { DemoModeService } from '../common/demo/demo-mode.service.js';
import { DemoCartItem, DemoStore } from '../common/demo/demo-store.js';
import { ProductsService } from '../products/products.service.js';
import { SupabaseService } from '../supabase/supabase.service.js';
import { AddBundleDto, AddCartItemDto, UpdateCartItemDto } from './dto/cart.dto.js';

@Injectable()
export class CartService {
  constructor(
    private readonly supabase: SupabaseService,
    private readonly productsService: ProductsService,
    private readonly demoMode: DemoModeService,
    private readonly demoStore: DemoStore,
  ) {}

  async getCart(userId: string) {
    if (this.demoMode.enabled) {
      return this.toCartResponse(this.demoStore.getCart(userId), true);
    }

    const { data: items, error } = await this.supabase.client
      .from('cart_items')
      .select('id, product_id, variant_id, product_variant_id, quantity, products(*, product_variants(id, name, price, stock, color, size, sku, image_id, is_sellable))')
      .eq('user_id', userId);

    if (error) {
      throw new ServiceUnavailableException('Không thể tải giỏ hàng');
    }

    return this.toCartResponse((items ?? []).filter(item => {
      const product = item.products as { type?: string | null } | null;
      return product?.type == null || product.type === 'physical';
    }), false);
  }

  private toCartResponse(items: DemoCartItem[] | any[], useDemoProducts: boolean) {
    const lines = items.map((item: any) => {
      const product = item.products || {};
      const demoProduct = useDemoProducts ? this.demoStore.getProduct(item.product_id) : undefined;
      const resolvedProduct = product.id ? product : demoProduct || {};
      const variant = resolvedProduct.product_variants?.find((v: any) => item.product_variant_id ? v.id === item.product_variant_id : v.name === item.variant_id);
      const unitPrice = Number(variant?.price ?? resolvedProduct.price ?? 0);
      return {
        id: item.id,
        productId: item.product_id,
        product: { ...resolvedProduct, price: unitPrice },
        quantity: item.quantity,
        variantId: variant?.id,
        variantLabel: [variant?.color, variant?.size].filter(Boolean).join(' · ') || item.variant_id,
        available: !!variant && variant.is_sellable !== false && variant.stock >= item.quantity && product.status === 'active',
        variant: item.variant_id || 'Tiêu chuẩn',
        total: unitPrice * item.quantity,
      };
    });

    const subtotal = lines.reduce((acc, curr) => acc + curr.total, 0);

    return {
      lines,
      subtotal,
      itemCount: lines.reduce((acc, curr) => acc + curr.quantity, 0),
    };
  }

  async addItem(userId: string, dto: AddCartItemDto) {
    const product = await this.productsService.findOne(dto.productId);
    if (!product) {
      throw new BadRequestException('Sản phẩm không tồn tại');
    }
    if (product.stock !== undefined && product.stock !== null && product.stock < dto.quantity) {
      throw new BadRequestException(`Sản phẩm chỉ còn ${product.stock} sản phẩm trong kho`);
    }

    if (this.demoMode.enabled) {
      if (!dto.variant) throw new BadRequestException('Thiếu phân loại');
      const items = [...this.demoStore.getCart(userId)];
      const existing = items.find(
        (item) => item.product_id === dto.productId && item.variant_id === dto.variant,
      );
      if (existing) {
        existing.quantity += dto.quantity;
      } else {
        items.push({
          id: this.demoStore.id('cart-item'),
          user_id: userId,
          product_id: dto.productId,
          variant_id: dto.variant,
          quantity: dto.quantity,
        });
      }
      this.demoStore.saveCart(userId, items);
      return this.toCartResponse(items, true);
    }

    const variant = product.product_variants?.find((v: any) =>
      dto.variantId ? v.id === dto.variantId && (dto.variant === undefined || dto.variant === v.name)
        : v.name === dto.variant);
    if (product.status !== 'active' || !variant || variant.is_sellable === false) {
      throw new BadRequestException('Sản phẩm hoặc biến thể không tồn tại');
    }

    // Kiểm tra sản phẩm đã có trong giỏ chưa
    const { data: existing, error: existingError } = await this.supabase.client
      .from('cart_items')
      .select('id, quantity')
      .eq('user_id', userId)
      .eq('product_id', dto.productId)
      .eq('product_variant_id', variant.id)
      .maybeSingle();

    if (existingError) {
      throw new ServiceUnavailableException('Không thể kiểm tra giỏ hàng');
    }

    if (existing) {
      const newQty = existing.quantity + dto.quantity;
      if (newQty > variant.stock) throw new BadRequestException('Số lượng vượt quá tồn kho');
      const { error } = await this.supabase.client
        .from('cart_items')
        .update({ quantity: newQty, updated_at: new Date().toISOString() })
        .eq('id', existing.id);
      if (error) {
        throw new ServiceUnavailableException('Không thể cập nhật giỏ hàng');
      }
    } else {
      if (dto.quantity > variant.stock) throw new BadRequestException('Số lượng vượt quá tồn kho');
      const { error } = await this.supabase.client.from('cart_items').insert({
        user_id: userId,
        product_id: dto.productId,
        variant_id: variant.name,
        product_variant_id: variant.id,
        quantity: dto.quantity,
      });
      if (error?.code === '23503' &&
          error.message.includes('cart_items_variant_reference_fk')) {
        throw new BadRequestException('Biến thể không còn bán. Vui lòng tải lại sản phẩm.');
      }
      if (error) {
        throw new ServiceUnavailableException('Không thể thêm sản phẩm vào giỏ hàng');
      }
    }

    return this.getCart(userId);
  }

  async updateItem(userId: string, itemId: string, dto: UpdateCartItemDto) {
    if (this.demoMode.enabled) {
      const items = [...this.demoStore.getCart(userId)];
      const item = items.find((candidate) => candidate.id === itemId);
      if (!item) throw new BadRequestException('Sản phẩm không tồn tại trong giỏ hàng');
      item.quantity = dto.quantity;
      this.demoStore.saveCart(userId, items);
      return this.toCartResponse(items, true);
    }

    if (dto.variantId) {
      const {error} = await this.supabase.client.rpc('switch_cart_variant', {
        p_user:userId, p_line:itemId, p_target:dto.variantId, p_qty:dto.quantity,
      });
      if (error?.code==='P0001') throw new BadRequestException(error.message);
      if (error) throw new ServiceUnavailableException('Không thể đổi phân loại');
      return this.getCart(userId);
    }
    const { data: current, error: loadError } = await this.supabase.client
      .from('cart_items').select('id, product_variant_id, products(status, product_variants(id, is_sellable, stock))')
      .eq('id', itemId).eq('user_id', userId).maybeSingle();
    if (loadError) throw new ServiceUnavailableException('Không thể kiểm tra giỏ hàng');
    if (!current) throw new BadRequestException('Sản phẩm không tồn tại trong giỏ hàng');
    const product = current.products as any;
    const variant = product?.product_variants?.find((v: any) => v.id === current.product_variant_id && v.is_sellable !== false);
    if (product?.status !== 'active' || !variant || dto.quantity > variant.stock) {
      throw new BadRequestException('Sản phẩm hoặc số lượng không còn hợp lệ');
    }
    const { error } = await this.supabase.client
      .from('cart_items')
      .update({ quantity: dto.quantity, updated_at: new Date().toISOString() })
      .eq('id', itemId)
      .eq('user_id', userId);

    if (error) {
      throw new BadRequestException('Không thể cập nhật số lượng');
    }

    return this.getCart(userId);
  }

  async removeItem(userId: string, itemId: string) {
    if (this.demoMode.enabled) {
      const items = this.demoStore.getCart(userId).filter((item) => item.id !== itemId);
      this.demoStore.saveCart(userId, items);
      return this.toCartResponse(items, true);
    }

    const { error } = await this.supabase.client
      .from('cart_items')
      .delete()
      .eq('id', itemId)
      .eq('user_id', userId);

    if (error) {
      throw new ServiceUnavailableException('Không thể xóa sản phẩm khỏi giỏ hàng');
    }

    return this.getCart(userId);
  }

  async addBundle(userId: string, dto: AddBundleDto) {
    for (const item of dto.items) {
      await this.addItem(userId, item);
    }
    return this.getCart(userId);
  }

  async clearCart(userId: string) {
    if (this.demoMode.enabled) {
      this.demoStore.saveCart(userId, []);
      return { success: true };
    }

    const { error } = await this.supabase.client
      .from('cart_items')
      .delete()
      .eq('user_id', userId);
    if (error) {
      throw new ServiceUnavailableException('Không thể làm trống giỏ hàng');
    }
    return { success: true };
  }
}
