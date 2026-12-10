import { describe, it, expect, vi } from 'vitest';
import { NotFoundException, ServiceUnavailableException } from '@nestjs/common';
import { FavoritesService } from './favorites.service.js';

function setup() {
  const query: any = {};
  for (const method of ['select', 'eq', 'or', 'order', 'delete']) query[method] = vi.fn(() => query);
  query.range = vi.fn().mockResolvedValue({ data: [{ product_id: 'p' }], error: null });
  query.maybeSingle = vi.fn().mockResolvedValue({ data: { id: 'p' }, error: null });
  query.upsert = vi.fn().mockResolvedValue({ error: null });
  query.then = (resolve: any) => Promise.resolve({ error: null }).then(resolve);
  const db = { client: { from: vi.fn(() => query) } };
  return { query, db, service: new FavoritesService(db as any, { enabled: false } as any, {} as any) };
}

describe('Customer favorites', () => {
  it('reads only the authenticated owner and returns product IDs without customer details', async () => {
    const { service, query } = setup();
    expect(await service.list('owner-A')).toEqual({ productIds: ['p'] });
    expect(query.eq).toHaveBeenCalledWith('user_id', 'owner-A');
    expect(query.select).toHaveBeenCalledWith('product_id');
  });
  it('saves idempotently with the owner and requires a published physical product', async () => {
    const { service, query } = setup();
    await service.save('A', 'p');
    expect(query.eq).toHaveBeenCalledWith('status', 'active');
    expect(query.or).toHaveBeenCalledWith('type.eq.physical,type.is.null');
    expect(query.upsert).toHaveBeenCalledWith({ user_id: 'A', product_id: 'p' },
      { onConflict: 'user_id,product_id', ignoreDuplicates: true });
  });
  it('does not save hidden or missing products or pretend a failed write succeeded', async () => {
    const { service, query } = setup();
    query.maybeSingle.mockResolvedValueOnce({ data: null, error: null });
    await expect(service.save('A', 'missing')).rejects.toThrow(NotFoundException);
    expect(query.upsert).not.toHaveBeenCalled();
    query.upsert.mockResolvedValueOnce({ error: {} });
    await expect(service.save('A', 'p')).rejects.toThrow(ServiceUnavailableException);
  });
  it('deletes only the owners exact product even if it is no longer available', async () => {
    const { service, query } = setup();
    expect(await service.remove('B', 'p')).toEqual({ productId: 'p', saved: false });
    expect(query.eq.mock.calls).toEqual([['user_id', 'B'], ['product_id', 'p']]);
    expect(query.maybeSingle).not.toHaveBeenCalled();
  });
  it('keeps demo accounts isolated and repeated save/remove are safe', async () => {
    const service = new FavoritesService({} as any, { enabled: true } as any,
      { getProduct: () => ({ published: true }) } as any);
    await service.save('A', 'p'); await service.save('A', 'p');
    expect(await service.list('A')).toEqual({ productIds: ['p'] });
    expect(await service.list('B')).toEqual({ productIds: [] });
    await service.remove('B', 'p');
    expect(await service.list('A')).toEqual({ productIds: ['p'] });
    await service.remove('A', 'p'); await service.remove('A', 'p');
    expect(await service.list('A')).toEqual({ productIds: [] });
  });
  it('does not hide a read failure as an empty list', async () => {
    const { service, query } = setup();
    query.range.mockResolvedValue({ error: {} });
    await expect(service.list('A')).rejects.toThrow(ServiceUnavailableException);
  });
});
