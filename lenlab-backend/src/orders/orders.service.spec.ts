import { BadRequestException } from '@nestjs/common';
import { describe, expect, it, vi } from 'vitest';
import { OrdersService } from './orders.service.js';
import { PaymentMethod } from './dto/order.dto.js';

const dto = { recipientName: 'Test', phone: '0000000000', address: 'Test', paymentMethod: PaymentMethod.COD };

describe('checkout', () => {
  it('delegates checkout to one database transaction', async () => {
    const rpc = vi.fn().mockResolvedValue({ data: { id: 'order-1' }, error: null });
    const service = new OrdersService({ client: { rpc } } as any, {} as any, {} as any,
      { enabled: false } as any, {} as any);
    const result = await service.createOrder('user-1', dto);
    expect(result.order.id).toBe('order-1');
    expect(rpc).toHaveBeenCalledOnce();
    expect(rpc.mock.calls[0][0]).toBe('checkout_order');
  });

  it('returns validation errors without inventing an order', async () => {
    const rpc = vi.fn().mockResolvedValue({ data: null, error: { code: 'P0001', message: 'Không đủ tồn kho' } });
    const service = new OrdersService({ client: { rpc } } as any, {} as any, {} as any,
      { enabled: false } as any, {} as any);
    await expect(service.createOrder('user-1', dto)).rejects.toThrow(BadRequestException);
  });
});
