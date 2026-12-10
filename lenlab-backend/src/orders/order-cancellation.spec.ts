import { BadRequestException, ServiceUnavailableException } from '@nestjs/common';
import { describe, it, expect, vi } from 'vitest';
import { OrdersService } from './orders.service.js';

describe('customer cancellation', () => {
  it('uses the authenticated owner and one atomic RPC, never a direct order update', async () => {
    const rpc = vi.fn().mockResolvedValue({ data: { id: 'order', user_id: 'owner', status: 'cancelled' }, error: null });
    const service = new OrdersService({ client: { rpc } } as any, {} as any, {} as any, { enabled: false } as any, {} as any);
    await expect(service.cancelOrder('owner', 'order')).resolves.toMatchObject({ status: 'cancelled' });
    expect(rpc).toHaveBeenCalledExactlyOnceWith('cancel_customer_order', { p_user: 'owner', p_order: 'order' });
  });
  it('surfaces a state/payment/owner rejection without falling back to an update', async () => {
    const rpc = vi.fn().mockResolvedValue({ data: null, error: { code: 'P0001', message: 'Không thể hủy' } });
    const service = new OrdersService({ client: { rpc } } as any, {} as any, {} as any, { enabled: false } as any, {} as any);
    await expect(service.cancelOrder('owner', 'order')).rejects.toThrow(BadRequestException);
    expect(rpc).toHaveBeenCalledOnce();
  });
  it('does not claim success on infrastructure failures', async () => {
    const rpc = vi.fn().mockResolvedValue({ data: null, error: { code: 'PGRST202' } });
    const service = new OrdersService({ client: { rpc } } as any, {} as any, {} as any, { enabled: false } as any, {} as any);
    await expect(service.cancelOrder('owner', 'order')).rejects.toThrow(ServiceUnavailableException);
  });
});
