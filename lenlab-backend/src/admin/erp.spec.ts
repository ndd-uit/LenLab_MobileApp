import { describe, it, expect, vi } from 'vitest';
import { BadRequestException } from '@nestjs/common';
import { ErpService, periodBounds, summarizeSales } from './erp.service.js';
import { AdminCatalogService, catalogResources } from './catalog.service.js';
describe('ERP business rules', () => {
  it('preserves variant identity referenced by historical orders',async()=>{
    const variantQuery:any={select:vi.fn().mockReturnThis(),eq:vi.fn().mockReturnThis(),maybeSingle:vi.fn().mockResolvedValue({data:{id:'v',product_id:'p',name:'Standard'},error:null})};
    const usageQuery:any={select:vi.fn().mockReturnThis(),eq:vi.fn().mockReturnThis(),limit:vi.fn().mockResolvedValue({data:[{id:'ordered-item'}],error:null})};
    const from=vi.fn((table:string)=>table==='product_variants'?variantQuery:usageQuery);
    const service=new AdminCatalogService({client:{from}} as any,{} as any);
    await expect(service.remove('variants','v')).rejects.toThrow(BadRequestException);
  });
  it('does not permit deleting, hiding or rewriting customer feedback', async () => {
    const service = new AdminCatalogService({} as any, {} as any);
    for (const field of [
      'rating',
      'comment',
      'photos',
      'is_visible',
      'verified_purchase',
    ])
      expect(() =>
        service.validate(catalogResources.reviews, { [field]: false }, false),
      ).toThrow(BadRequestException);
    await expect(service.remove('reviews', 'review-id')).rejects.toThrow(
      BadRequestException,
    );
    expect(
      service.validate(
        catalogResources.reviews,
        { admin_reply: 'Cảm ơn khách hàng' },
        false,
      ),
    ).toEqual({ admin_reply: 'Cảm ơn khách hàng' });
  });
  it('does not count cancelled/unpaid orders as recognized revenue', () => {
    const order = {
      created_at: '2026-12-01T01:00:00Z',
      total_amount: 100000,
      status: 'pending',
      payment_method: 'bankTransfer',
      payment_status: 'pending',
    };
    const report = summarizeSales(
      [
        order,
        { ...order, status: 'cancelled', payment_status: 'confirmed' },
        { ...order, payment_status: 'confirmed' },
        {
          ...order,
          status: 'delivered',
          payment_method: 'cod',
          payment_status: 'cod',
        },
      ],
      '2026-12-01',
      '2026-12-02',
    );
    expect(report.recognizedRevenue).toBe(200000);
    expect(report.sales).toBe(300000);
    expect(report.orderCount).toBe(4);
    expect(report.cancelled).toBe(1);
    expect(report.daily[0].value).toBe(200000);
    expect(report.daily[1].value).toBe(0);
  });
  it('uses Vietnam day boundaries and rejects invalid/wide ranges', () => {
    expect(periodBounds('2026-12-01', '2026-12-01')).toMatchObject({
      low: '2026-11-30T17:00:00.000Z',
      high: '2026-12-01T17:00:00.000Z',
    });
    for (const p of [
      ['2026-02-30', '2026-03-01'],
      ['2026-13-01', '2026-12-01'],
      ['2024-01-01', '2026-12-01'],
      ['2026-12-02', '2026-12-01'],
    ])
      expect(() => periodBounds(p[0], p[1])).toThrow(BadRequestException);
  });
  it('selects an explicit safe customer profile, never password or identities', async () => {
    const query: any = {
      select: vi.fn().mockReturnThis(),
      eq: vi.fn().mockReturnThis(),
      order: vi.fn().mockReturnThis(),
      range: vi.fn().mockResolvedValue({ data: [], count: 0 }),
    };
    const service = new ErpService({ client: { from: () => query } } as any);
    await service.customers();
    const selected = query.select.mock.calls[0][0];
    expect(selected).not.toContain('*');
    expect(selected).not.toMatch(/password|google_id|token/);
  });
  it('routes stock changes through atomic RPC with expected current balance', async () => {
    const rpc = vi.fn().mockResolvedValue({ data: { stock: 12 }, error: null });
    const service = new ErpService({ client: { rpc } } as any);
    await service.adjust(
      'v1',
      { delta: 2, expectedStock: 10, reason: 'Nhập hàng' },
      'a1',
    );
    expect(rpc).toHaveBeenCalledWith('erp_adjust_stock', {
      p_variant: 'v1',
      p_delta: 2,
      p_expected: 10,
      p_reason: 'Nhập hàng',
      p_admin: 'a1',
    });
  });
});
