import { BadRequestException } from '@nestjs/common';
import { describe, expect, it, vi } from 'vitest';
import { CartService } from './cart.service.js';

describe('CartService variants', () => {
  it('rejects mismatched IDs, names and disabled variants',async()=>{
    const products={findOne:async()=>({status:'active',product_variants:[{id:'a',name:'Be',stock:4},{id:'b',name:'Kem',stock:3,is_sellable:false}]})};
    const service=new CartService({} as any,products as any,{enabled:false} as any,{} as any);
    for(const variantId of ['a','b','c'])
      await expect(service.addItem('u',{productId:'p',variantId,variant:'Kem',quantity:1})).rejects.toThrow(BadRequestException);
  });
  it('switches within the signed-in cart and surfaces merge failures',async()=>{
    const rpc=vi.fn().mockResolvedValue({error:{code:'P0001',message:'Quá tồn kho'}});
    const service=new CartService({client:{rpc}} as any,{} as any,{enabled:false} as any,{} as any);
    await expect(service.updateItem('u','line',{variantId:'target',quantity:3})).rejects.toThrow('Quá tồn kho');
    expect(rpc).toHaveBeenCalledWith('switch_cart_variant',{p_user:'u',p_line:'line',p_target:'target',p_qty:3});
  });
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
