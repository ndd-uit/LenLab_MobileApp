import {
  BadRequestException,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { SupabaseService } from '../supabase/supabase.service.js';
import { PaymentMethod } from '../orders/dto/order.dto.js';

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

  async confirmBankTransfer(orderId: string) {
    // Đối soát chuyển khoản thực tế không dựa vào ảnh biên lai (PAY-04 & BR-02)
    const { data, error } = await this.supabase.client
      .from('orders')
      .update({
        payment_status: 'confirmed',
        status: 'processing',
        updated_at: new Date().toISOString(),
      })
      .eq('id', orderId)
      .eq('payment_method', PaymentMethod.BANK_TRANSFER)
      .eq('status', 'pending')
      .select()
      .maybeSingle();

    if (error)
      throw new ServiceUnavailableException('Không thể xác nhận thanh toán');
    if (!data)
      throw new NotFoundException('Không tìm thấy đơn chuyển khoản đang chờ');
    return data;
  }

  // 2. Quản lý Người dùng (Users)
  async getAllUsers() {
    const { data: users, error } = await this.supabase.client
      .from('users')
      .select('id, email, full_name, phone, role, status, created_at')
      .order('created_at', { ascending: false });

    if (error)
      throw new ServiceUnavailableException('Không tải được người dùng');
    return users ?? [];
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
    const { data, error } = await this.supabase.client
      .from('orders')
      .select('id,order_code,total_amount,status,created_at')
      .eq('user_id', userId)
      .order('created_at', { ascending: false });
    if (error)
      throw new ServiceUnavailableException('Không tải được lịch sử mua hàng');
    return data ?? [];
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
}
