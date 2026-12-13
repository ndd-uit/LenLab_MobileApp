import { BadRequestException } from '@nestjs/common';
import { describe, expect, it, vi } from 'vitest';
import { OrdersService } from './orders.service.js';
import { PaymentMethod } from './dto/order.dto.js';

const dto = { recipientName: 'Test', phone: '0000000000', address: 'Test', paymentMethod: PaymentMethod.COD };

describe('checkout', () => {
  it('checks out just one requested variant without using cart or voucher',async()=>{
    const rpc=vi.fn().mockResolvedValue({data:{id:'o'},error:null});
    const service=new OrdersService({client:{rpc}} as any,{} as any,{} as any,{enabled:false} as any,{} as any);
    const input={...dto,requestId:'once',direct:{id:'v',quantity:1,unitPrice:66000},expectedDiscount:0};
    await service.createOrder('u',input);
    expect(rpc).toHaveBeenCalledWith('checkout_direct_order',expect.objectContaining({p_user:'u',p_variant:'v',p_quantity:1,p_price:66000}));
    expect(rpc.mock.calls[0][1]).not.toHaveProperty('p_items');
    await expect(service.createOrder('u',{...input,items:[input.direct]})).rejects.toThrow(BadRequestException);
    expect(rpc).toHaveBeenCalledOnce();
    await service.createOrder('u',{...input,requestId:'next',voucherCode:'LEN50',expectedDiscount:50000});
    expect(rpc).toHaveBeenLastCalledWith('checkout_direct_order',expect.objectContaining({
      p_voucher:'LEN50',p_expected_discount:50000,p_variant:'v',p_quantity:1
    }));
    await expect(service.createOrder('u',{...input,expectedDiscount:50000})).rejects.toThrow(BadRequestException);
  });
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
