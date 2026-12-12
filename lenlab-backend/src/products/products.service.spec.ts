import { describe, expect, it, vi } from 'vitest';
import { ProductsService } from './products.service.js';

describe('customer product variants', () => {
  it('includes saved color and size in the catalog projection used by customer detail', async () => {
    const variant = { name: 'Áo len cổ lọ', color: 'Trắng', size: 'L', stock: 8, price: 5000 };
    const select = vi.fn();
    const qb: any = {
      select, eq: vi.fn().mockReturnThis(), or: vi.fn().mockReturnThis(),
      order: vi.fn().mockReturnThis(),
      range: vi.fn().mockResolvedValue({ data: [{ id: 'p', product_variants: [variant] }], count: 1, error: null }),
    };
    select.mockReturnValue(qb);
    const service = new ProductsService({ client: { from: () => qb } } as any, { enabled: false } as any, {} as any);
    const result = await service.findAll({ page: 1, limit: 20 });
    expect(select.mock.calls[0][0]).toMatch(/product_variants\([^)]*color[^)]*size\)/);
    expect(result.data[0].product_variants[0]).toEqual(variant);
  });
});
