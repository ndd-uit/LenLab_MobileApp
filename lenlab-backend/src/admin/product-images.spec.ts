import { describe, it, expect, vi } from 'vitest';
import { ServiceUnavailableException } from '@nestjs/common';
import { AdminCatalogService, catalogResources } from './catalog.service.js';

describe('product content and images', () => {
  it('loads only the selected product images in stable display order', async () => {
    const rows = [{ id: 'photo', url: 'https://example.test/a.webp', is_primary: true, sort_order: 0 }];
    const query = {
      select: vi.fn().mockReturnThis(), eq: vi.fn().mockReturnThis(),
      order: vi.fn().mockReturnThis(),
      then: (resolve: any) => resolve({ data: rows, error: null }),
    };
    const from = vi.fn().mockReturnValue(query);
    const service = new AdminCatalogService({client: {from}} as any, {} as any);
    await expect(service.productImages('product')).resolves.toEqual(rows);
    expect(from).toHaveBeenCalledWith('product_images');
    expect(query.eq).toHaveBeenCalledWith('product_id', 'product');
    expect(query.order.mock.calls).toEqual([['sort_order'], ['id']]);
  });
  it('reports image read failure instead of displaying an empty album', async () => {
    const query = { select: vi.fn().mockReturnThis(), eq: vi.fn().mockReturnThis(), order: vi.fn().mockReturnThis(),
      then: (resolve: any) => resolve({data: null, error: {message: 'offline'}}),
    };
    const service = new AdminCatalogService({client: {from: () => query}} as any, {} as any);
    await expect(service.productImages('product')).rejects.toThrow(ServiceUnavailableException);
  });
  it('accepts text content updates and deliberate clearing without rewriting price or stock', () => {
    const service = new AdminCatalogService({} as any, {} as any);
    expect(service.validate(catalogResources.products, {description: '  Len mềm  ', detail: '  '}, false))
      .toEqual({description: 'Len mềm', detail: null});
  });
});
