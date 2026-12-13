import {
  BadRequestException,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { SupabaseService } from '../supabase/supabase.service.js';
import { PaymentMethod } from '../orders/dto/order.dto.js';
import { adminListFilter, adminListPage, adminListSearch } from './admin-list-query.js';

@Injectable()
export class AdminService {
  constructor(private readonly supabase: SupabaseService) {}

  // 1. Quản lý Đơn hàng (Orders)
  async getAllOrders(status?: string) {
    let qb = this.supabase.client
      .from('orders')
      .select('*, order_items(*, products(*))');
    if (status) {
      qb = qb.eq('status', status);
    }
    const { data: orders, error } = await qb.order('created_at', {
      ascending: false,
    });
    if (error) throw new ServiceUnavailableException('Không tải được đơn hàng');
    return orders || [];
  }

  async orderPage(page: string, search: string, status?: string, payment?: string) {
    const { data, error } = await this.supabase.client.rpc('admin_list_orders', {
      p_page: adminListPage(page),
      p_search: adminListSearch(search),
      p_status: adminListFilter(status, ['pending', 'processing', 'shipping', 'delivered', 'cancelled']),
      p_payment: adminListFilter(payment, ['cod', 'bankTransfer']),
    });
    if (error || !data) throw new ServiceUnavailableException('Không tải được đơn hàng');
    return data;
  }

  async getRecentOrders() {
    const { data, error } = await this.supabase.client
      .from('orders')
      .select('order_code,display_code,recipient_name,created_at,total_amount,payment_method,payment_status,status')
      .order('created_at', { ascending: false })
      .order('id', { ascending: false })
      .limit(5);
    if (error) throw new ServiceUnavailableException('Không tải được đơn hàng gần đây');
    return data ?? [];
  }

  async getOrderByCode(code: string) {
    const { data, error } = await this.supabase.client
      .from('orders')
      .select('*,users(email),order_items(*,products(name,product_images(url,is_primary),product_variants(id,name,sku)))')
      .eq(/^LEN-\d{6,}$/i.test(code) ? 'display_code' : 'order_code', /^LEN-\d{6,}$/i.test(code) ? code.toUpperCase() : code)
      .maybeSingle();
    if (error) throw new ServiceUnavailableException('Không tải được chi tiết đơn hàng');
    return data;
  }

  async getOrderHistory(code: string) {
    const { data: order, error } = await this.supabase.client
      .from('orders')
      .select('id,created_at,order_code')
      .eq(/^LEN-\d{6,}$/i.test(code) ? 'display_code' : 'order_code', /^LEN-\d{6,}$/i.test(code) ? code.toUpperCase() : code)
      .maybeSingle();
    if (error) throw new ServiceUnavailableException('Không tải được lịch sử đơn hàng');
    if (!order) throw new NotFoundException('Không tìm thấy đơn hàng');

    const [audit, payments] = await Promise.all([
      this.supabase.client.from('erp_audit')
        .select('created_at,details')
        .eq('entity_type', 'order').eq('entity_id', order.id)
        .eq('action', 'Cập nhật trạng thái đơn hàng')
        .order('created_at').order('id'),
      this.supabase.client.from('sepay_events')
        .select('received_at')
        .eq('order_code', order.order_code).eq('result', 'confirmed')
        .order('received_at').limit(1),
    ]);
    if (audit.error || payments.error) {
      throw new ServiceUnavailableException('Không tải được lịch sử đơn hàng');
    }
    return [
      { type: 'placed', at: order.created_at },
      ...payments.data.map((event) => ({ type: 'sepay_confirmed', at: event.received_at })),
      ...audit.data.map((event) => ({
        type: 'status_changed',
        at: event.created_at,
        to: event.details?.to,
      })),
    ].sort((a, b) => Date.parse(a.at) - Date.parse(b.at));
  }

  async updateOrderStatus(orderId: string, status: string) {
    if (!['processing', 'shipping', 'delivered'].includes(status)) {
      throw new BadRequestException(
        'Trạng thái không hợp lệ; hủy đơn phải sử dụng chức năng hủy đơn',
      );
    }
    const { data: order, error: readError } = await this.supabase.client
      .from('orders')
      .select('status, payment_method, payment_status')
      .eq('id', orderId)
      .maybeSingle();
    if (readError)
      throw new ServiceUnavailableException('Không kiểm tra được đơn hàng');
    if (!order) throw new NotFoundException();
    if (order.payment_method === PaymentMethod.BANK_TRANSFER && order.payment_status !== 'confirmed')
      throw new BadRequestException('Cần xác nhận chuyển khoản trước khi xử lý đơn');
    const transitions: Record<string, string[]> = {
      pending: ['processing'],
      confirmed: ['processing', 'shipping'],
      processing: ['shipping'],
      shipping: ['delivered'],
    };
    if (!transitions[order.status]?.includes(status))
      throw new BadRequestException(
        'Không thể chuyển trạng thái đơn theo thứ tự này',
      );
    const { data, error } = await this.supabase.client
      .from('orders')
      .update({ status, updated_at: new Date().toISOString() })
      .eq('id', orderId)
      .eq('status', order.status)
      .select()
      .maybeSingle();

    if (error)
      throw new ServiceUnavailableException('Không thể cập nhật đơn hàng');
    if (!data) throw new NotFoundException('Không tìm thấy đơn hàng');
    return data;
  }


  // 2. Quản lý Người dùng (Users)
  async getAllUsers() {
    const { data: users, error } = await this.supabase.client
      .from('users')
      .select('id, email, full_name, phone, role, status, created_at, orders(count)')
      .order('created_at', { ascending: false });

    if (error)
      throw new ServiceUnavailableException('Không tải được người dùng');
    return users ?? [];
  }

  async userPage(page: string, search: string, role?: string, status?: string) {
    const { data, error } = await this.supabase.client.rpc('admin_list_users', {
      p_page: adminListPage(page),
      p_search: adminListSearch(search),
      p_role: adminListFilter(role, ['admin', 'staff', 'customer']),
      p_status: adminListFilter(status, ['active', 'inactive']),
    });
    if (error || !data) throw new ServiceUnavailableException('Không tải được người dùng');
    return data;
  }

  async getUserSummary(id: string) {
    const { data, error } = await this.supabase.client
      .from('users')
      .select('id,email,full_name,phone,role,status,created_at,orders(count)')
      .eq('id', id)
      .maybeSingle();
    if (error) throw new ServiceUnavailableException('Không tải được người dùng');
    return data;
  }

  async toggleUserStatus(userId: string, status: 'active' | 'inactive') {
    if (!['active', 'inactive'].includes(status))
      throw new BadRequestException('Trạng thái không hợp lệ');
    const { data, error } = await this.supabase.client
      .from('users')
      .update({ status, updated_at: new Date().toISOString() })
      .eq('id', userId)
      .eq('role', 'customer')
      .select('id')
      .maybeSingle();

    if (error)
      throw new ServiceUnavailableException('Không thể cập nhật tài khoản');
    if (!data) throw new NotFoundException('Không tìm thấy tài khoản');

    return { success: true, userId, status };
  }

  // 3. Thống kê Dashboard nhanh
  async userOrders(userId: string) {
    const pageSize = 500;
    const orders = [];
    for (let offset = 0; ; offset += pageSize) {
      const { data, error } = await this.supabase.client
        .from('orders')
        .select('id,order_code,display_code,total_amount,status,created_at,payment_method,payment_status')
        .eq('user_id', userId)
        .order('created_at', { ascending: false })
        .order('id')
        .range(offset, offset + pageSize - 1);
      if (error)
        throw new ServiceUnavailableException('Không tải được lịch sử mua hàng');
      orders.push(...data);
      if (data.length < pageSize) return orders;
    }
  }
  async userChat(userId: string) {
    const { data, error } = await this.supabase.client
      .from('chat_messages')
      .select('id,content,sender_type,created_at')
      .eq('user_id', userId)
      .order('created_at')
      .limit(500);
    if (error)
      throw new ServiceUnavailableException('Không tải được hội thoại');
    return data ?? [];
  }
  async getDashboardStats() {
    const { data, error } = await this.supabase.client.rpc('lenlab_dashboard');
    if (error)
      throw new ServiceUnavailableException(
        'Không tải được thống kê. Kiểm tra migration 006.',
      );
    return data;
  }

  async getLowStockVariants() {
    const pageSize = 500;
    const rows = [];
    for (let offset = 0; ; offset += pageSize) {
      const { data, error } = await this.supabase.client
        .from('product_variants')
        .select('name,sku,stock,products(name)')
        .lt('stock', 5)
        .order('stock')
        .order('id')
        .range(offset, offset + pageSize - 1);
      if (error) throw new ServiceUnavailableException('Không tải được biến thể tồn kho thấp.');
      rows.push(...data);
      if (data.length < pageSize) return rows;
    }
  }

  async getDashboardRevenue(from: string, to: string) {
    const day = 86_400_000;
    const vietnamOffset = 7 * 3_600_000;
    const dateKey = (time: number) => new Date(time).toISOString().slice(0, 10);
    const parseDate = (value: string) => {
      const time = Date.parse(value);
      if (!/^\d{4}-\d{2}-\d{2}$/.test(value) ||
          !Number.isFinite(time) || dateKey(time) !== value) {
        throw new BadRequestException('Ngày phải có định dạng YYYY-MM-DD.');
      }
      return time;
    };
    const start = parseDate(from);
    const end = parseDate(to);
    if (end < start || end - start >= 366 * day) {
      throw new BadRequestException('Chọn khoảng thời gian từ 1 đến 366 ngày.');
    }
    const totals = new Map<string, number>();
    for (let time = start; time <= end; time += day) {
      totals.set(dateKey(time), 0);
    }

    const pageSize = 500;
    for (let offset = 0; ; offset += pageSize) {
      const { data, error } = await this.supabase.client
        .from('orders')
        .select('created_at,total_amount')
        .gte('created_at', new Date(start - vietnamOffset).toISOString())
        .lt('created_at', new Date(end + day - vietnamOffset).toISOString())
        .neq('status', 'cancelled')
        .or('payment_status.in.(paid,confirmed,vnpay_paid),and(payment_method.eq.cod,status.in.(delivered,completed))')
        .order('created_at')
        .order('id')
        .range(offset, offset + pageSize - 1);
      if (error) throw new ServiceUnavailableException('Không tải được doanh thu theo ngày.');
      for (const order of data) {
        const date = dateKey(Date.parse(order.created_at) + vietnamOffset);
        totals.set(date, totals.get(date)! + Number(order.total_amount));
      }
      if (data.length < pageSize) break;
    }
    return Array.from(totals, ([date, revenue]) => ({ date, revenue }));
  }
}
