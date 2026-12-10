import { describe, it, expect, vi } from 'vitest';
import { AdminCatalogService } from './catalog.service.js';

describe('new voucher customer limit', () => {
  it('persists the one-use rule for a voucher created through Admin', async () => {
    const insert = vi.fn().mockReturnThis();
    const query = {
      insert,
      select: vi.fn().mockReturnThis(),
      maybeSingle: vi.fn().mockResolvedValue({ data: { id: 'voucher', per_customer_limit: 1 }, error: null }),
    };
    const service = new AdminCatalogService({ client: { from: () => query } } as any, {} as any);
    await service.save('vouchers', undefined, {
      code: 'NEWONCE', discount_type: 'fixed', discount_value: 10000,
      usage_limit: 10, start_date: '2026-12-01T00:00:00Z', end_date: '2026-12-31T00:00:00Z',
      publication: 'draft', status: 'active',
    });
    expect(insert.mock.calls[0][0].per_customer_limit).toBe(1);
    expect(insert.mock.calls[0][0].publication).toBe('draft');
  });
});
