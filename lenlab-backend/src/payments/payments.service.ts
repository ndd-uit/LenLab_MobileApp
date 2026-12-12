import {
  BadRequestException,
  Injectable,
  Logger,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { DemoModeService } from '../common/demo/demo-mode.service.js';
import { DemoOrder, DemoStore } from '../common/demo/demo-store.js';
import { PaymentMethod } from '../orders/dto/order.dto.js';
import { SupabaseService } from '../supabase/supabase.service.js';
import { VNPayService } from './vnpay.service.js';
import { ConfigService } from '@nestjs/config';
import { timingSafeEqual } from 'node:crypto';
import { UnauthorizedException } from '@nestjs/common';
import { fetchPaymentQr } from './payment-qr.js';

@Injectable()
export class PaymentsService {
  private readonly logger = new Logger(PaymentsService.name);

  constructor(
    private readonly supabase: SupabaseService,
    private readonly vnpayService: VNPayService,
    private readonly demoMode: DemoModeService,
    private readonly demoStore: DemoStore,
    private readonly config: ConfigService,
  ) {}

  bankConfig() {
    const bank = this.config.get<string>('SEPAY_BANK_CODE');
    const account = this.config.get<string>('SEPAY_BANK_ACCOUNT');
    const holder = this.config.get<string>('SEPAY_BANK_HOLDER');
    if (!bank || !account || !holder || !/^[A-Za-z0-9]+$/.test(account)) throw new ServiceUnavailableException('Chưa cấu hình tài khoản ngân hàng SePay');
    return { bank, account, holder };
  }

  async getBankTransferInfo(orderCode: string, userId: string) {
    const order = await this.findOrder(orderCode, userId);
    if (order.payment_method !== PaymentMethod.BANK_TRANSFER) {
      throw new BadRequestException('Đơn hàng không sử dụng chuyển khoản');
    }
    if (order.status !== 'pending' || order.payment_status !== 'pending') {
      throw new BadRequestException('Đơn hàng không còn chờ chuyển khoản');
    }
    const totalAmount = Number(order.total_amount);
    const expiresAt = 'payment_expires_at' in order ? order.payment_expires_at : null;
    if (expiresAt && Date.parse(expiresAt) <= Date.now()) {
      throw new BadRequestException('Đơn đã hết hạn thanh toán. Vui lòng tạo đơn mới.');
    }
    const { bank, account, holder } = this.bankConfig();
    const displayCode = 'display_code' in order ? order.display_code : null;
    const reference = typeof displayCode === 'string' && /^LEN-\d{6,}$/.test(displayCode)
      ? displayCode.replace('-', '')
      : `LL${orderCode.replace(/^WOOL-/, '').replaceAll('-', '').toUpperCase()}`;
    if (!/^(?:LEN\d{6,}|LL[0-9A-F]{32})$/.test(reference)) throw new BadRequestException('Mã đơn hàng không hỗ trợ thanh toán QR');
    const params = new URLSearchParams({ bank, acc: account, amount: String(totalAmount), des: reference, template: 'compact' });
    const quickQr = `https://vietqr.app/img?${params}`;

    return {
      orderCode,
      bank,
      account,
      holder,
      amount: totalAmount,
      reference,
      qrUrl: quickQr,
      expiresAt: expiresAt ?? null,
      serverTime: new Date().toISOString(),
      instruction: 'Vui lòng ghi chính xác mã đơn hàng vào nội dung chuyển khoản để hệ thống tự động xác thực.',
    };
  }

  async downloadBankTransferQr(orderCode: string, userId: string) {
    // Reuse ownership, method, status and expiry checks; downloading never
    // confirms payment or changes the order.
    const info = await this.getBankTransferInfo(orderCode, userId);
    return fetchPaymentQr(info.qrUrl);
  }

  async handleSepayWebhook(authorization: string | undefined, payload: Record<string, unknown>) {
    const key = this.config.get<string>('SEPAY_WEBHOOK_KEY');
    if (!key) throw new ServiceUnavailableException('Chưa cấu hình webhook SePay');
    const expected = Buffer.from(`Apikey ${key}`);
    const supplied = Buffer.from(authorization ?? '');
    if (expected.length !== supplied.length || !timingSafeEqual(expected, supplied)) throw new UnauthorizedException();
    const account = this.bankConfig().account;
    if (payload.transferType !== 'in' || String(payload.accountNumber ?? '') !== account) return { success: true };
    const id = String(payload.id ?? '');
    const amount = Number(payload.transferAmount);
    if (!/^\d+$/.test(id) || !Number.isSafeInteger(amount) || amount <= 0) throw new BadRequestException('Giao dịch không hợp lệ');
    const content = String(payload.content ?? '').toUpperCase();
    const matches = [...content.matchAll(/(?:^|[^A-Z0-9])(LL[0-9A-F]{32}|LEN\d{6,})(?![A-Z0-9])/g)];
    if (matches.length !== 1) return { success: true };
    const reference = matches[0][1];
    let code: string;
    if (reference.startsWith('LEN')) {
      const { data, error } = await this.supabase.client
        .from('orders')
        .select('order_code')
        .eq('display_code', `LEN-${reference.slice(3)}`)
        .maybeSingle();
      if (error) throw new ServiceUnavailableException('Không thể tra cứu mã thanh toán');
      if (!data) return { success: true };
      code = data.order_code;
    } else {
      const hex = reference.slice(2).toLowerCase();
      code = `WOOL-${hex.slice(0,8)}-${hex.slice(8,12)}-${hex.slice(12,16)}-${hex.slice(16,20)}-${hex.slice(20)}`;
    }
    const { error } = await this.supabase.client.rpc('confirm_sepay_payment', { p_transaction_id: id, p_order_code: code, p_amount: amount });
    if (error) throw new ServiceUnavailableException('Không thể đối soát giao dịch');
    return { success: true };
  }

  async createVNPayUrl(orderCode: string, userId: string, ip?: string) {
    const order = await this.findOrder(orderCode, userId);
    if (order.payment_method !== PaymentMethod.VNPAY) {
      throw new BadRequestException('Đơn hàng không sử dụng VNPay');
    }
    return {
      paymentUrl: this.vnpayService.createPaymentUrl(orderCode, Number(order.total_amount), ip),
    };
  }

  async handleVNPayIpn(query: Record<string, any>) {
    const { isValid, orderCode, rspCode, amount } = this.vnpayService.verifyIpn(query);

    if (!isValid) {
      this.logger.warn(`VNPay IPN Invalid Checksum for ${orderCode}`);
      return { RspCode: '97', Message: 'Invalid Checksum' };
    }

    const transactionStatus = query['vnp_TransactionStatus'];
    const isSuccessful = rspCode === '00' && transactionStatus === '00';
    let order: DemoOrder | Record<string, any> | undefined;
    if (this.demoMode.enabled) {
      order = this.demoStore
        .ordersForAllUsers()
        .flat()
        .find((candidate) => candidate.order_code === orderCode);
    } else {
      const result = await this.supabase.client
        .from('orders')
        .select('*')
        .eq('order_code', orderCode)
        .maybeSingle();
      if (result.error) return { RspCode: '99', Message: 'Database error' };
      order = result.data;
    }

    if (!order) {
      return { RspCode: '01', Message: 'Order not found' };
    }

    if (Number(order.total_amount) !== amount) {
      return { RspCode: '04', Message: 'Invalid amount' };
    }

    if (order.payment_status === 'confirmed' || order.payment_status === 'vnpay_paid') {
      return { RspCode: '02', Message: 'Order already confirmed' };
    }

    if (order.payment_method !== PaymentMethod.VNPAY || order.status !== 'pending') {
      return { RspCode: '04', Message: 'Invalid order state' };
    }

    if (isSuccessful) {
      if (this.demoMode.enabled) {
        order.payment_status = 'confirmed';
        order.status = 'processing';
      } else {
        const { error } = await this.supabase.client
          .from('orders')
          .update({
            payment_status: 'confirmed',
            status: 'processing',
            updated_at: new Date().toISOString(),
          })
          .eq('id', order.id)
          .eq('status', 'pending');
        if (error) return { RspCode: '99', Message: 'Database error' };
      }
      return { RspCode: '00', Message: 'Confirm Success' };
    }

    if (this.demoMode.enabled) {
      order.payment_status = 'failed';
    } else {
      const { error } = await this.supabase.client
        .from('orders')
        .update({
          payment_status: 'failed',
          updated_at: new Date().toISOString(),
        })
        .eq('id', order.id)
        .eq('status', 'pending');
      if (error) return { RspCode: '99', Message: 'Database error' };
    }
    return { RspCode: '00', Message: 'Confirm Success' };
  }

  async verifyPaymentStatus(orderId: string, userId: string) {
    if (this.demoMode.enabled) {
      const order = this.demoStore
        .getOrders(userId)
        .find((candidate) => candidate.id === orderId || candidate.order_code === orderId);
      if (!order) throw new NotFoundException('Đơn hàng không tồn tại');
      return {
        orderId: order.id,
        orderCode: order.order_code,
        orderStatus: order.status,
        paymentStatus: order.payment_status,
        totalAmount: order.total_amount,
      };
    }

    const { data: order, error } = await this.supabase.client
      .from('orders')
      .select('id, order_code, status, payment_status, total_amount')
      .eq('id', orderId)
      .eq('user_id', userId)
      .maybeSingle();

    if (error) throw new ServiceUnavailableException('Không thể kiểm tra trạng thái thanh toán');
    if (!order) {
      throw new NotFoundException('Đơn hàng không tồn tại');
    }

    return {
      orderId: order.id,
      orderCode: order.order_code,
      orderStatus: order.status,
      paymentStatus: order.payment_status,
      totalAmount: order.total_amount,
    };
  }

  private async findOrder(orderCode: string, userId: string): Promise<DemoOrder | Record<string, any>> {
    if (this.demoMode.enabled) {
      const order = this.demoStore
        .getOrders(userId)
        .find((candidate) => candidate.order_code === orderCode);
      if (!order) throw new NotFoundException('Đơn hàng không tồn tại');
      return order;
    }

    const { data, error } = await this.supabase.client
      .from('orders')
      .select('*')
      .eq('order_code', orderCode)
      .eq('user_id', userId)
      .maybeSingle();
    if (error) throw new ServiceUnavailableException('Không thể tải đơn hàng');
    if (!data) throw new NotFoundException('Đơn hàng không tồn tại');
    return data;
  }
}
