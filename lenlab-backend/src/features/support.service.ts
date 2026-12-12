import {
  BadRequestException,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { SupabaseService } from '../supabase/supabase.service.js';
import { adminListPage, adminListSearch } from '../admin/admin-list-query.js';
@Injectable()
export class SupportService {
  constructor(private readonly db: SupabaseService) {}

  async inboxPage(page: string, search: string) {
    const { data, error } = await this.db.client.rpc('admin_list_support', {
      p_page: adminListPage(page),
      p_search: adminListSearch(search),
    });
    if (error || !data) {
      throw new ServiceUnavailableException('Không thể tải danh sách hội thoại');
    }
    return data;
  }
  async inbox(page: number) {
    const pageSize = 50;
    const first = (page - 1) * pageSize;
    if (!Number.isSafeInteger(first + pageSize) || first < 0) {
      throw new BadRequestException('Trang hội thoại không hợp lệ');
    }
    const relation =
      'id,full_name,email,last:chat_support_logs!chat_support_logs_user_id_fkey!inner(id,message,created_at)';
    const fetchPage = (withResolution: boolean) => {
      const query = this.db.client
        .from('users')
        .select(
          withResolution
            ? relation + ',latest_customer:chat_support_logs!chat_support_logs_user_id_fkey(admin_resolved_at)'
            : relation,
          { count: 'exact' },
        )
        .order('id')
        .order('created_at', { referencedTable: 'last', ascending: false })
        .order('id', { referencedTable: 'last', ascending: false })
        .limit(1, { referencedTable: 'last' })
        .range(first, first + pageSize - 1);
      return withResolution
        ? query
            .eq('latest_customer.sender_type', 'user')
            .order('created_at', {
              referencedTable: 'latest_customer',
              ascending: false,
            })
            .order('id', { referencedTable: 'latest_customer', ascending: false })
            .limit(1, { referencedTable: 'latest_customer' })
        : query;
    };
    let { data, count, error, status } = await fetchPage(true);
    if (error?.code === '42703') {
      ({ data, count, error, status } = await fetchPage(false));
    }
    if (status === 416) {
      const remaining = await this.db.client
        .from('users')
        .select(relation, { count: 'exact', head: true });
      if (!remaining.error) return { data: [], total: remaining.count ?? 0 };
    }
    if (error) throw new ServiceUnavailableException('Không thể tải danh sách hội thoại');
    return { data: data ?? [], total: count ?? 0 };
  }

  async unreadCount() {
    const { count, error } = await this.db.client.from('chat_support_logs')
      .select('id', { count: 'exact', head: true })
      .eq('sender_type', 'user').is('admin_read_at', null);
    if (error) throw new ServiceUnavailableException('Không thể tải số tin chưa đọc');
    return { count: count ?? 0 };
  }

  async customerUnreadCount(userId: string) {
    const { count, error } = await this.db.client.from('chat_support_logs')
      .select('id', { count: 'exact', head: true })
      .eq('user_id', userId).eq('sender_type', 'admin').is('customer_read_at', null);
    if (error) throw new ServiceUnavailableException('Không thể tải số phản hồi chưa đọc');
    return { count: count ?? 0 };
  }

  async customerMarkRead(userId: string, ids: unknown) {
    const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
    if (!Array.isArray(ids) || ids.length < 1 || ids.length > 100 ||
        ids.some((id) => typeof id !== 'string' || !uuid.test(id))) {
      throw new BadRequestException('Danh sách phản hồi không hợp lệ');
    }
    const { error } = await this.db.client.from('chat_support_logs')
      .update({ customer_read_at: new Date().toISOString() })
      .eq('user_id', userId).eq('sender_type', 'admin')
      .is('customer_read_at', null).in('id', ids);
    if (error) throw new ServiceUnavailableException('Không thể đánh dấu phản hồi đã đọc');
    return { success: true };
  }

  async markRead(userId: string, ids: unknown) {
    const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
    if (!Array.isArray(ids) || ids.length < 1 || ids.length > 100 ||
        ids.some((id) => typeof id !== 'string' || !uuid.test(id))) {
      throw new BadRequestException('Danh sách tin nhắn không hợp lệ');
    }
    const { error } = await this.db.client.from('chat_support_logs')
      .update({ admin_read_at: new Date().toISOString() })
      .eq('user_id', userId).eq('sender_type', 'user')
      .is('admin_read_at', null).in('id', ids);
    if (error) throw new ServiceUnavailableException('Không thể đánh dấu tin đã đọc');
    return { success: true };
  }

  async resolve(userId: string, messageId: string) {
    const { data, error } = await this.db.client.from('chat_support_logs')
      .update({ admin_resolved_at: new Date().toISOString() })
      .eq('user_id', userId).eq('sender_type', 'user').eq('id', messageId)
      .select('id').maybeSingle();
    if (error) throw new ServiceUnavailableException('Không thể đánh dấu hội thoại đã xử lý.');
    if (!data) throw new NotFoundException('Không tìm thấy tin nhắn trong hội thoại.');
    return { success: true };
  }

  async history(userId: string, admin = false) {
    const fields = 'id,user_id,admin_id,message,sender_type,created_at,customer_read_at';
    const selectHistory = (columns: string) => this.db.client
      .from('chat_support_logs')
      .select(columns)
      .eq('user_id', userId)
      .order('created_at', { ascending: false })
      .order('id', { ascending: false })
      .limit(500);
    let { data, error } = await selectHistory(
      admin ? fields + ',admin_read_at,admin_resolved_at' : fields,
    );
    if (admin && error?.code === '42703') {
      ({ data, error } = await selectHistory(fields + ',admin_read_at'));
    }
    if (admin && error?.code === '42703') {
      ({ data, error } = await selectHistory(fields));
    }
    if (error) throw new ServiceUnavailableException('Không thể tải hội thoại');
    return (data ?? []).reverse();
  }
  async send(
    userId: string,
    senderId: string,
    type: 'admin' | 'user',
    message: string,
  ) {
    const { data, error } = await this.db.client
      .from('chat_support_logs')
      .insert({
        user_id: userId,
        session_id: userId,
        admin_id: type === 'admin' ? senderId : null,
        sender_type: type,
        message: message.trim(),
      })
      .select('id,user_id,admin_id,message,sender_type,created_at')
      .single();
    if (error) throw new ServiceUnavailableException('Không gửi được tin nhắn');
    return data;
  }
}
