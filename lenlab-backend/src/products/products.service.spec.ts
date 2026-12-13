import { describe, expect, it, vi } from 'vitest';
import { ProductsService } from './products.service.js';

describe('customer product variants', () => {
  it('does not transfer another option’s discount to the beige sweater', async () => {
    const rows = [
      {color:'Be',price:5000,old_price:null,stock:44},
      {color:'Trắng',price:5000,old_price:50000,stock:8},
      {color:'Đen',price:5000,old_price:50000,stock:48},
      {color:'Ẩn',price:100,is_sellable:false,stock:3},
    ];
    const qb:any={select:()=>qb,eq:()=>qb,in:()=>qb,or:()=>qb,maybeSingle:async()=>({data:{price:850000,product_variants:rows}})};
    const service = new ProductsService({client:{from:()=>qb}} as any,{enabled:false} as any,{} as any);
    expect(await service.findOne('p')).toMatchObject({price:5000,stock:100,old_price:null,product_variants:rows.slice(0,3)});
    rows[0]!.stock=0;
    expect(await service.findOne('p')).toMatchObject({price:5000,stock:56,old_price:50000});
  });
  it('sorts before pagination by available prices rather than stale parent prices',async()=>{
    const data=[{price:2000,product_variants:[{price:6000,stock:1}]},{price:850000,product_variants:[{price:5000,stock:1}]}];
    const qb:any={select:()=>qb,eq:()=>qb,in:()=>qb,or:()=>qb,gt:()=>qb,order:()=>qb,range:async()=>({data,count:2})};
    const service=new ProductsService({client:{from:()=>qb}} as any,{enabled:false} as any,{} as any);
    const result=await service.findAll({sortBy:'price',order:'asc',limit:1,page:1});
    expect(result.data.map((p:any)=>p.price)).toEqual([5000]);
  });
  it('includes saved color and size in the catalog projection used by customer detail', async () => {
    const variant = { name: 'Áo len cổ lọ', color: 'Trắng', size: 'L', stock: 8, price: 5000 };
    const select = vi.fn();
    const qb: any = {
      select, in: vi.fn().mockReturnThis(), gt: vi.fn().mockReturnThis(), eq: vi.fn().mockReturnThis(), or: vi.fn().mockReturnThis(),
      order: vi.fn().mockReturnThis(),
      range: vi.fn().mockResolvedValue({ data: [{ id: 'p', sales: [{quantity: 2},{quantity: 3}], product_variants: [variant] }], count: 1, error: null }),
    };
    select.mockReturnValue(qb);
    const service = new ProductsService({ client: { from: () => qb } } as any, { enabled: false } as any, {} as any);
    const result = await service.findAll({ page: 1, limit: 20 });
    expect(select.mock.calls[0][0]).toMatch(/product_variants\([^)]*color[^)]*size\)/);
    expect(select.mock.calls[0][0]).toContain('matching:product_variants!inner()');
    expect(qb.in).toHaveBeenCalledWith('sales.orders.status', ['delivered','completed']);
    expect(result.data[0].delivered_count).toBe(5);
    expect(result.data[0]).not.toHaveProperty('sales');
    expect(qb.gt).toHaveBeenCalledWith('matching.stock', 0);
    expect(qb.eq).toHaveBeenCalledWith('matching.is_sellable', true);
    expect(qb.gt.mock.invocationCallOrder[0]).toBeLessThan(qb.range.mock.invocationCallOrder[0]);
    expect(result.data[0].product_variants[0]).toEqual(variant);
  });
});
