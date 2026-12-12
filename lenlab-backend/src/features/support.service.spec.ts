import { describe, expect, it, vi } from 'vitest';
import { SupportService } from './support.service.js';
import { SupabaseService } from '../supabase/supabase.service.js';

function setup() {
  const query: any = {};
  for (const method of ['select', 'update', 'eq', 'is', 'in']) query[method] = vi.fn(() => query);
  query.then = (resolve: (v: unknown) => unknown) => Promise.resolve({ count: 3, error: null }).then(resolve);
  const from = vi.fn(() => query);
  return { query, from, service: new SupportService({ client: { from } } as unknown as SupabaseService) };
}

describe('customer support notifications', () => {
  it('counts only staff replies belonging to the authenticated customer', async () => {
    const { service, query } = setup();
    expect(await service.customerUnreadCount('owner-a')).toEqual({ count: 3 });
    expect(query.eq).toHaveBeenCalledWith('user_id', 'owner-a');
    expect(query.eq).toHaveBeenCalledWith('sender_type', 'admin');
    expect(query.is).toHaveBeenCalledWith('customer_read_at', null);
  });
  it('marks explicit IDs, scoped to owner and sender, without touching admin unread state', async () => {
    const { service, query } = setup();
    const ids = ['00000000-0000-4000-8000-000000000001'];
    await service.customerMarkRead('owner-a', ids);
    expect(query.eq).toHaveBeenCalledWith('user_id', 'owner-a');
    expect(query.eq).toHaveBeenCalledWith('sender_type', 'admin');
    expect(query.in).toHaveBeenCalledWith('id', ids);
    expect(Object.keys(query.update.mock.calls[0][0])).toEqual(['customer_read_at']);
  });
  it.each([[], ['not-a-uuid'], Array(101).fill('00000000-0000-4000-8000-000000000001')])('rejects invalid/broad read requests', async (ids) => {
    const { service, from } = setup();
    await expect(service.customerMarkRead('owner-a', ids)).rejects.toThrow('Danh sách phản hồi không hợp lệ');
    expect(from).not.toHaveBeenCalled();
  });
});
