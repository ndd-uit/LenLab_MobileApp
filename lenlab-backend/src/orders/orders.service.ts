import {
  BadRequestException,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { DemoModeService } from '../common/demo/demo-mode.service.js';
import { DemoOrder, DemoStore } from '../common/demo/demo-store.js';
import { CartService } from '../cart/cart.service.js';
import { PaymentsService } from '../payments/payments.service.js';
import { SupabaseService } from '../supabase/supabase.service.js';
import { randomUUID } from 'node:crypto';
import { CreateOrderDto, PaymentMethod } from './dto/order.dto.js';

@Injectable()
export class OrdersService {
  constructor(
    private readonly supabase: SupabaseService,
    private readonly cartService: CartService,
    private readonly paymentsService: PaymentsService,
    private readonly demoMode: DemoModeService,
    private readonly demoStore: DemoStore,
  ) {}

  private generateOrderCode(): string {
    return `WOOL-${randomUUID()}`;
  }

  async createOrder(userId: string, dto: CreateOrderDto) {
    if (dto.paymentMethod === PaymentMethod.BANK_TRANSFER) this.paymentsService.bankConfig();
    if (dto.paymentMethod === PaymentMethod.VNPAY) throw new BadRequestException('VNPay đã ngừng hỗ trợ');
    if (dto.direct && (!dto.requestId || Array.isArray(dto.direct) || dto.items || !Number.isFinite(dto.expectedDiscount) ||
        (!dto.voucherCode && dto.expectedDiscount !== 0) || this.demoMode.enabled)) {
      throw new BadRequestException('Đơn mua ngay chỉ nhận một phân loại và không dùng giỏ hàng');
    }
    if (this.demoMode.enabled) {
      const cart = await this.cartService.getCart(userId);
      if (!cart.lines?.length) throw new BadRequestException('Giỏ hàng của bạn đang trống');
      const orderCode = `WOOL-${this.demoStore.id('order').toUpperCase()}`;
      const shippingFee = 30000;
      const discount = this.getDemoDiscount(dto.voucherCode, shippingFee);
      const order: DemoOrder = {
        id: this.demoStore.id('order'),
        user_id: userId,
        order_code: orderCode,
        recipient_name: dto.recipientName,
        phone: dto.phone,
        address: dto.address,
        payment_method: dto.paymentMethod,
        shipping_fee: shippingFee,
        discount,
        subtotal: cart.subtotal,
        total_amount: Math.max(0, cart.subtotal + shippingFee - discount),
        status: 'pending',
        payment_status: dto.paymentMethod === PaymentMethod.COD ? 'cod' : 'pending',
        note: dto.note || '',
        created_at: new Date().toISOString(),
        order_items: cart.lines.map((line: any) => ({
          id: this.demoStore.id('order-item'),
          product_id: line.productId,
          variant: line.variant,
          quantity: line.quantity,
          unit_price: line.product?.price || 0,
          products: line.product,
        })),
      };
      const orders = this.demoStore.getOrders(userId);
      this.demoStore.saveOrders(userId, [order, ...orders]);
      const paymentData = await this.paymentDataForOrder(userId, orderCode, dto.paymentMethod);
      await this.cartService.clearCart(userId);
      return { order, paymentData };
    }

    const orderCode = dto.requestId ? `WOOL-${dto.requestId}` : this.generateOrderCode();
    if (dto.items && (dto.expectedDiscount === undefined || !dto.requestId)) {
      throw new BadRequestException('Thiếu thông tin xác nhận đơn hàng');
    }
    const { data: createdOrder, error } = await this.supabase.client.rpc(dto.direct ? 'checkout_direct_order' : dto.items ? 'checkout_selected_order' : 'checkout_order', {
      p_user: userId, p_code: orderCode, p_name: dto.recipientName, p_phone: dto.phone,
      p_address: dto.address, p_method: dto.paymentMethod,
      ...(dto.direct ? { p_variant: dto.direct.id, p_quantity: dto.direct.quantity, p_price: dto.direct.unitPrice,
        ...(dto.voucherCode ? {p_voucher: dto.voucherCode, p_expected_discount: dto.expectedDiscount} : {}) } : {p_voucher: dto.voucherCode ?? null}),
      p_note: dto.note ?? null,
      ...(dto.items ? { p_items: dto.items, p_expected_discount: dto.expectedDiscount } : {}),
    });
    if (error?.code === 'P0001') throw new BadRequestException(error.message);
    if (error || !createdOrder) throw new ServiceUnavailableException('Không thể tạo đơn hàng');
    try {
      const paymentData = await this.paymentDataForOrder(userId, orderCode, dto.paymentMethod);
      return { order: createdOrder, paymentData };
    } catch {
      // The transaction has committed. Return its identity so the client can retry payment without a duplicate order.
      return { order: createdOrder, paymentData: null, paymentError: 'Đơn đã tạo; vui lòng tải lại thông tin thanh toán.' };
    }
  }

  async getOrders(userId: string) {
    if (this.demoMode.enabled) return this.demoStore.getOrders(userId);

    const { data: orders, error } = await this.supabase.client
      .from('orders')
      .select('*, order_items(*, products(*, product_images(url, is_primary, sort_order))), own_reviews:reviews!reviews_order_id_fkey(product_id)')
      .eq('user_id', userId)
      .eq('own_reviews.user_id', userId)
      .order('created_at', { ascending: false });

    if (error) {
      throw new ServiceUnavailableException('Không thể tải lịch sử đơn hàng');
    }

    return orders ?? [];
  }

  async getOrderById(userId: string, id: string) {
    if (this.demoMode.enabled) {
      const order = this.demoStore
        .getOrders(userId)
        .find((candidate) => candidate.id === id || candidate.order_code === id);
      if (!order) throw new NotFoundException('Không tìm thấy đơn hàng');
      return order;
    }

    const query = this.supabase.client
      .from('orders')
      .select('*, order_items(*, products(*, product_images(url, is_primary, sort_order))), own_reviews:reviews!reviews_order_id_fkey(product_id)')
      .eq('user_id', userId)
      .eq('own_reviews.user_id', userId);
    const displayCode = /^LEN-\d{6,}$/i.test(id);
    const field = displayCode ? 'display_code'
      : /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id) ? 'id' : 'order_code';
    const { data: order, error } = await query.eq(field, displayCode ? id.toUpperCase() : id).maybeSingle();

    if (error) {
      throw new ServiceUnavailableException('Không thể tải chi tiết đơn hàng');
    }

    if (!order) throw new NotFoundException('Không tìm thấy đơn hàng');
    return { ...order, server_time: new Date().toISOString() };
  }

  async cancelOrder(userId: string, orderId: string) {
    if (this.demoMode.enabled) {
      const order = this.demoStore.getOrders(userId).find(item => item.id === orderId);
      if (!order || order.status !== 'pending' ||
          !['cod', 'bankTransfer'].includes(order.payment_method) ||
          !['pending', 'cod', 'failed'].includes(order.payment_status)) {
        throw new BadRequestException('Chỉ có thể hủy đơn chờ xác nhận, chưa thanh toán.');
      }
      order.status = 'cancelled';
      order.cancel_reason = 'Khách hàng yêu cầu hủy đơn';
      return order;
    }
    const { data, error } = await this.supabase.client.rpc('cancel_customer_order', {
      p_user: userId, p_order: orderId,
    });
    if (error?.code === 'P0001') throw new BadRequestException(error.message);
    if (error || !data) throw new ServiceUnavailableException('Không thể hủy đơn hàng. Vui lòng tải lại để kiểm tra.');
    return data;
  }

  async reorder(userId: string, orderId: string) {
    const order = await this.getOrderById(userId, orderId);
    const items = order.order_items || [];

    for (const item of items) {
      await this.cartService.addItem(userId, {
        productId: item.product_id,
        variantId: item.product_variant_id,
        variant: item.variant || 'Tiêu chuẩn',
        quantity: item.quantity,
      });
    }

    return this.cartService.getCart(userId);
  }

  private getDemoDiscount(voucherCode: string | undefined, shippingFee: number): number {
    if (voucherCode?.toUpperCase() === 'LENLAB50') return 50000;
    if (voucherCode?.toUpperCase() === 'FREESHIP') return shippingFee;
    return 0;
  }

  private async paymentDataForOrder(
    userId: string,
    orderCode: string,
    paymentMethod: PaymentMethod,
  ) {
    if (paymentMethod === PaymentMethod.BANK_TRANSFER) {
      return this.paymentsService.getBankTransferInfo(orderCode, userId);
    }
    if (paymentMethod === PaymentMethod.VNPAY) {
      return this.paymentsService.createVNPayUrl(orderCode, userId);
    }
    return null;
  }
}
