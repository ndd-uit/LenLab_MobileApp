import { describe, expect, it } from 'vitest';
import { VouchersService } from './vouchers.service.js';

describe('VouchersService', () => {
  const makeService = (voucher: object) => {
    const query = { select: () => query, eq: async () => ({ data: [voucher], error: null }) };
    return new VouchersService({ client: { from: () => query } } as any, { enabled: false } as any);
  };

  it('validates database fields and caps percentage discounts', async () => {
    const service = makeService({ code: 'SALE', discount_type: 'percent', discount_value: 20,
      min_order_amount: 100000, max_discount: 30000, start_date: '2020-01-01', end_date: '2099-01-01', usage_limit: 10, used_count: 0 });
    expect((await service.validateVoucher('sale', 50000)).isValid).toBe(false);
    expect((await service.validateVoucher('sale', 200000)).discount).toBe(30000);
  });

  it('rejects vouchers that have exhausted their usage limit', async () => {
    const service = makeService({ code: 'USED', usage_limit: 1, used_count: 1 });
    expect((await service.validateVoucher('USED', 100000)).isValid).toBe(false);
  });
});
