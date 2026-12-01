import { describe, expect, it } from 'vitest';
import { VouchersService } from './vouchers.service.js';

describe('VouchersService', () => {
  const makeService = (voucher: object) => {
    const row = { status: 'active', publication: 'public', ...voucher };
    const query = {
      select: () => query,
      eq: (field: string, value: string) => ({
        eq: async (second: string, other: string) => ({
          data: Reflect.get(row, field) === value && Reflect.get(row, second) === other ? [voucher] : [],
          error: null,
        }),
      }),
    };
    return new VouchersService({ client: { from: () => query } } as any, { enabled: false } as any);
  };

  it('validates database fields and caps percentage discounts', async () => {
    const service = makeService({ code: 'SALE', discount_type: 'percent', discount_value: 20,
      min_order_amount: 100000, max_discount: 30000, start_date: '2020-01-01', end_date: '2099-01-01', usage_limit: 10, used_count: 0 });
    expect((await service.validateVoucher('sale', 50000)).isValid).toBe(false);
    expect((await service.validateVoucher('sale', 200000)).discount).toBe(30000);
  });

  it('excludes drafts from both feed and validation', async () => {
    const service = makeService({ code: 'DRAFT', publication: 'draft' });
    expect(await service.getAvailable()).toEqual([]);
    expect((await service.validateVoucher('DRAFT', 10001)).isValid).toBe(false);
  });

  it.each([[33, 10001, 3300], [33, 10050, 3317], [0.29, 5000, 15]])(
    'returns whole VND for rate %s on %s', async (rate, subtotal, expected) => {
      const service = makeService({ code: 'PCT', discount_type: 'percent', discount_value: rate });
      expect((await service.validateVoucher('PCT', subtotal)).discount).toBe(expected);
    },
  );

  it('rejects shipping until checkout supports a shipping discount', async () => {
    const service = makeService({ code: 'SHIP', discount_type: 'shipping', discount_value: 10000 });
    expect((await service.validateVoucher('SHIP', 10001)).isValid).toBe(false);
  });

  it('rejects vouchers that have exhausted their usage limit', async () => {
    const service = makeService({ code: 'USED', usage_limit: 1, used_count: 1 });
    expect((await service.validateVoucher('USED', 100000)).isValid).toBe(false);
  });
});
