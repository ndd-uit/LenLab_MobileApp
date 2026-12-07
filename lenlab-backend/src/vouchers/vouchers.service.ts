import { Injectable, ServiceUnavailableException } from '@nestjs/common';
import { DemoModeService } from '../common/demo/demo-mode.service.js';
import { SupabaseService } from '../supabase/supabase.service.js';

export const MOCK_VOUCHERS = [
  {
    code: 'LENLAB50',
    title: 'Giảm 50.000đ cho đơn từ 300.000đ',
    discountType: 'fixed',
    discountValue: 50000,
    minOrderAmount: 300000,
    expiryDate: '2026-12-31',
  },
  {
    code: 'FREESHIP',
    title: 'Miễn phí vận chuyển toàn quốc',
    discountType: 'shipping',
    discountValue: 30000,
    minOrderAmount: 500000,
    expiryDate: '2026-12-31',
  },
];

@Injectable()
export class VouchersService {
  constructor(private readonly supabase: SupabaseService, private readonly demoMode: DemoModeService) {}

  async getAvailable() {
    if (this.demoMode.enabled) return MOCK_VOUCHERS;
    const { data: vouchers, error } = await this.supabase.client
      .from('vouchers')
      .select('*')
      .eq('status', 'active')
      .eq('publication', 'public');

    if (error) throw new ServiceUnavailableException('Không thể tải mã giảm giá');
    return vouchers ?? [];
  }

  async getForCustomer(userId: string) {
    const available = await this.getAvailable();
    return Promise.all(available.map(async voucher => ({
      ...voucher,
      customer_limit_reached: voucher.per_customer_limit != null &&
        await this.reachedCustomerLimit(voucher.id, userId, voucher.per_customer_limit),
    })));
  }

  private async reachedCustomerLimit(voucherId: string, userId: string, limit: number) {
    const { count, error } = await this.supabase.client
      .from('voucher_redemptions')
      .select('voucher_id', { count: 'exact', head: true })
      .eq('voucher_id', voucherId)
      .eq('user_id', userId);
    if (error || count == null) throw new ServiceUnavailableException('Không thể kiểm tra lượt dùng voucher');
    return count >= limit;
  }

  async validateVoucher(code: string, subtotal: number, userId?: string) {
    const available = await this.getAvailable();
    const voucher = available.find(v => v.code.toUpperCase() === code.toUpperCase());

    if (!voucher) {
      return {
        isValid: false,
        reason: 'Mã giảm giá không tồn tại hoặc đã hết hạn',
        discount: 0,
      };
    }

    if (userId && voucher.per_customer_limit != null &&
        await this.reachedCustomerLimit(voucher.id, userId, voucher.per_customer_limit)) {
      return { isValid: false, reason: 'Đã hết lượt của bạn', reasonCode: 'CUSTOMER_QUOTA_EXHAUSTED', discount: 0 };
    }

    const minAmount = Number(voucher.min_order_amount ?? voucher.minOrderAmount ?? 0);
    const start = voucher.start_date ? Date.parse(voucher.start_date) : 0;
    const end = voucher.end_date ? Date.parse(voucher.end_date) : Date.parse(voucher.expiryDate ?? '9999-12-31');
    if (Date.now() < start || Date.now() > end || (voucher.usage_limit != null && voucher.used_count >= voucher.usage_limit)) {
      return { isValid: false, reason: 'Mã giảm giá hết hạn hoặc hết lượt', discount: 0 };
    }
    if (subtotal < minAmount) {
      return {
        isValid: false,
        reason: `Đơn hàng tối thiểu phải từ ${minAmount.toLocaleString('vi-VN')}đ để áp dụng mã này`,
        discount: 0,
      };
    }

    const value = Number(voucher.discount_value ?? voucher.discountValue ?? 0);
    const type = voucher.discount_type ?? voucher.discountType;
    if (!['fixed', 'percent'].includes(type) || !Number.isSafeInteger(subtotal) || subtotal < 0 ||
        !Number.isFinite(value) || value < 0 || (voucher.max_discount != null && Number(voucher.max_discount) < 0)) {
      return { isValid: false, reason: 'Loại hoặc cấu hình voucher chưa hỗ trợ', discount: 0 };
    }
    // NUMERIC(12,2): keep the percentage in hundredths until rounding to whole VND.
    const hundredths = BigInt(Math.round(value * 100));
    const amount = type === 'percent' ? BigInt(subtotal) * hundredths : hundredths * 100n;
    let discount = Number((amount + 5000n) / 10000n);
    if (voucher.max_discount != null) discount = Math.min(discount, Math.round(Number(voucher.max_discount)));
    return {
      isValid: true,
      voucher,
      discount: Math.min(subtotal, discount),
    };
  }
}
