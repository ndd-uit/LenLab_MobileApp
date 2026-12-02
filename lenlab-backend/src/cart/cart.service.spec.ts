import { BadRequestException } from '@nestjs/common';
import { describe, expect, it, vi } from 'vitest';
import { CartService } from './cart.service.js';

describe('CartService variants', () => {
  it('rejects a variant not belonging to the product', async () => {
    const products = { findOne: vi.fn().mockResolvedValue({ status: 'active', product_variants: [{ name: 'Tiêu chuẩn', stock: 2 }] }) };
    const service = new CartService({} as any, products as any, { enabled: false } as any, {} as any);
    await expect(service.addItem('user', { productId: 'p', variant: 'Khác', quantity: 1 })).rejects.toThrow(BadRequestException);
  });

  it('rejects a quantity larger than the variant stock', async () => {
    const query: any = { select: () => query, eq: () => query, maybeSingle: async () => ({ data: null, error: null }) };
    const service = new CartService({ client: { from: () => query } } as any,
      { findOne: async () => ({ status: 'active', product_variants: [{ name: 'Tiêu chuẩn', stock: 2 }] }) } as any,
      { enabled: false } as any, {} as any);
    await expect(service.addItem('user', { productId: 'p', variant: 'Tiêu chuẩn', quantity: 3 })).rejects.toThrow(BadRequestException);
  });
});
