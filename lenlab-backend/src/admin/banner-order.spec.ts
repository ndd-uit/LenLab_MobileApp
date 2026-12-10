import { describe, it, expect, vi } from 'vitest';
import { BadRequestException, ConflictException, ServiceUnavailableException } from '@nestjs/common';
import { AdminCatalogService } from './catalog.service.js';

const a='00000000-0000-4000-8000-000000000001';
const b='00000000-0000-4000-8000-000000000002';
const input={ids:[b,a],expected:[{id:a,sort_order:0},{id:b,sort_order:1}]};
describe('banner reorder',()=>{
  it('saves ids and the original snapshot in a single RPC',async()=>{
    const rpc=vi.fn().mockResolvedValue({data:'updated',error:null});
    const from=vi.fn();
    const service=new AdminCatalogService({client:{rpc,from}} as any,{} as any);
    await expect(service.reorderBanners(input)).resolves.toEqual({success:true});
    expect(rpc).toHaveBeenCalledExactlyOnceWith('admin_reorder_banners',{p_ids:input.ids,p_expected:input.expected});
    expect(from).not.toHaveBeenCalled();
  });
  it('rejects duplicates, invalid ids, incomplete snapshots and invalid positions',async()=>{
    const rpc=vi.fn();
    const service=new AdminCatalogService({client:{rpc}} as any,{} as any);
    for(const invalid of [null,[],{}, {...input,ids:[a,a]}, {...input,ids:['bad',a]},
      {...input,expected:[{id:a,sort_order:0}]},
      {...input,expected:[{id:a,sort_order:0},{id:a,sort_order:1}]},
      {...input,expected:[{id:a,sort_order:0},{id:b,sort_order:1.5}]},
      {...input,expected:[{id:a,sort_order:0},{id:b,sort_order:2147483648}]},
    ]) await expect(service.reorderBanners(invalid)).rejects.toThrow(BadRequestException);
    expect(rpc).not.toHaveBeenCalled();
  });
  it('reports concurrent edits and storage failure instead of pretending the order saved',async()=>{
    const rpc=vi.fn().mockResolvedValueOnce({data:'changed',error:null})
      .mockResolvedValueOnce({data:null,error:{message:'offline'}})
      .mockResolvedValueOnce({data:null,error:null});
    const service=new AdminCatalogService({client:{rpc}} as any,{} as any);
    await expect(service.reorderBanners(input)).rejects.toThrow(ConflictException);
    await expect(service.reorderBanners(input)).rejects.toThrow(ServiceUnavailableException);
    await expect(service.reorderBanners(input)).rejects.toThrow(ServiceUnavailableException);
  });
});
