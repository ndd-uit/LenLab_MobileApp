import { describe, expect, it, vi } from 'vitest';
import { AdminService } from './admin.service.js';
import type { SupabaseService } from '../supabase/supabase.service.js';

describe('dashboard revenue', () => {
  const query = {
    select: vi.fn().mockReturnThis(),
    gte: vi.fn().mockReturnThis(),
    lt: vi.fn().mockReturnThis(),
    neq: vi.fn().mockReturnThis(),
    or: vi.fn().mockReturnThis(),
    order: vi.fn().mockReturnThis(),
    range: vi.fn().mockResolvedValue({
      data: [
        { created_at: '2026-12-01T17:00:00Z', total_amount: '120000' },
        { created_at: '2026-12-02T16:59:59Z', total_amount: 30000 },
      ],
      error: null,
    }),
  };
  const source = { client: { from: vi.fn().mockReturnValue(query) } };
  const service = new AdminService(source as unknown as SupabaseService);

  it('uses Vietnamese day boundaries and includes days without revenue', async () => {
    await expect(service.getDashboardRevenue('2026-12-02', '2026-12-03'))
      .resolves.toEqual([
        { date: '2026-12-02', revenue: 150000 },
        { date: '2026-12-03', revenue: 0 },
      ]);
    expect(query.gte).toHaveBeenCalledWith('created_at', '2026-12-01T17:00:00.000Z');
    expect(query.lt).toHaveBeenCalledWith('created_at', '2026-12-03T17:00:00.000Z');
    expect(query.neq).toHaveBeenCalledWith('status', 'cancelled');
    expect(query.or).toHaveBeenCalledWith(
      'payment_status.in.(paid,confirmed,vnpay_paid),and(payment_method.eq.cod,status.in.(delivered,completed))',
    );
  });

  it('rejects impossible and oversized ranges', async () => {
    await expect(service.getDashboardRevenue('2026-02-30', '2026-03-02')).rejects.toThrow();
    await expect(service.getDashboardRevenue('2024-01-01', '2026-01-01')).rejects.toThrow();
  });
});
