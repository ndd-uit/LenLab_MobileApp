import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { SupabaseService } from '../supabase/supabase.service.js';

export function periodBounds(from?: string, to?: string) {
  const end =
    to ??
    new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' });
  const start =
    from ??
    new Date(Date.now() - 29 * 86400000).toLocaleDateString('en-CA', {
      timeZone: 'Asia/Ho_Chi_Minh',
    });
  if (
    ![start, end].every(
      (x) =>
        /^\d{4}-\d{2}-\d{2}$/.test(x) &&
        Number.isFinite(Date.parse(x)) &&
        new Date(x).toISOString().slice(0, 10) === x,
    )
  )
    throw new BadRequestException('Ngày không hợp lệ');
  const low = new Date(`${start}T00:00:00+07:00`),
    high = new Date(`${end}T00:00:00+07:00`);
  high.setUTCDate(high.getUTCDate() + 1);
  if (
    high.getTime() <= low.getTime() ||
    high.getTime() - low.getTime() > 366 * 86400000
  )
    throw new BadRequestException('Chọn khoảng thời gian tối đa 366 ngày');
  return {
    from: start,
    to: end,
    low: low.toISOString(),
    high: high.toISOString(),
  };
}
export function summarizeSales(orders: any[], from: string, to: string) {
  const days: Record<string, { date: string; value: number; orders: number }> =
    {};
  for (
    let d = new Date(`${from}T00:00:00Z`);
    d.toISOString().slice(0, 10) <= to;
    d.setUTCDate(d.getUTCDate() + 1)
  ) {
    const date = d.toISOString().slice(0, 10);
    days[date] = { date, value: 0, orders: 0 };
  }
  let sales = 0,
    recognizedRevenue = 0,
    cancelled = 0,
    pending = 0;
  const statuses: Record<string, number> = {};
  for (const order of orders) {
    statuses[order.status] = (statuses[order.status] ?? 0) + 1;
    if (order.status === 'cancelled') {
      cancelled++;
      continue;
    }
    sales += Number(order.total_amount);
    if (
      ['pending', 'confirmed', 'processing', 'shipping'].includes(order.status)
    )
      pending++;
    // This is revenue by order-creation cohort, not a bank settlement report.
    const recognized =
      ['paid', 'confirmed', 'vnpay_paid'].includes(order.payment_status) ||
      (order.payment_method === 'cod' &&
        ['delivered', 'completed'].includes(order.status));
    if (recognized) {
      recognizedRevenue += Number(order.total_amount);
      const day = new Date(order.created_at).toLocaleDateString('en-CA', {
        timeZone: 'Asia/Ho_Chi_Minh',
      });
      if (days[day]) {
        days[day].value += Number(order.total_amount);
        days[day].orders++;
      }
    }
  }
  return {
    sales,
    recognizedRevenue,
    orderCount: orders.length,
    cancelled,
    pending,
    averageOrder:
      orders.length - cancelled ? sales / (orders.length - cancelled) : 0,
    statuses,
    daily: Object.values(days),
  };
}
@Injectable()
export class ErpService {
  constructor(private readonly db: SupabaseService) {}
  private check(error: any) {
    if (error)
      throw new ServiceUnavailableException(
        'Không đọc được dữ liệu ERP. Kiểm tra kết nối và migration 007.',
      );
  }
  pagination(page?: string) {
    const n = Number(page ?? 1);
    if (!Number.isInteger(n) || n < 1 || n > 100000)
      throw new BadRequestException('Trang không hợp lệ');
    return { page: n, lo: (n - 1) * 50, hi: n * 50 - 1 };
  }
  async revenue(from?: string, to?: string) {
    const p = periodBounds(from, to),
      all: any[] = [];
    for (let offset = 0; ; offset += 1000) {
      const { data, error } = await this.db.client
        .from('orders')
        .select(
          'id,order_code,total_amount,subtotal,discount,shipping_fee,status,payment_status,payment_method,created_at',
        )
        .gte('created_at', p.low)
        .lt('created_at', p.high)
        .order('created_at')
        .order('id')
        .range(offset, offset + 999);
      this.check(error);
      all.push(...(data ?? []));
      if ((data?.length ?? 0) < 1000) break;
    }
    return { ...p, ...summarizeSales(all, p.from, p.to) };
  }
  async orders(page?: string, status?: string, q?: string) {
    const p = this.pagination(page);
    let query = this.db.client
      .from('orders')
      .select(
        '*,users(full_name,email),order_items(*,products(name,product_images(url,is_primary)))',
        { count: 'exact' },
      )
      .order('created_at', { ascending: false })
      .order('id')
      .range(p.lo, p.hi);
    if (status && status !== 'all') query = query.eq('status', status);
    if (q?.trim()) query = query.ilike('order_code', `%${this.search(q)}%`);
    const { data, error, count } = await query;
    this.check(error);
    return { data: data ?? [], total: count ?? 0, page: p.page };
  }
  async order(id: string) {
    const { data, error } = await this.db.client
      .from('orders')
      .select(
        '*,users(full_name,email),order_items(*,products(name,product_images(url,is_primary)))',
      )
      .eq('id', id)
      .maybeSingle();
    this.check(error);
    if (!data) throw new NotFoundException();
    return data;
  }
  async updateOrderRecipient(
    id: string,
    body: { recipientName: string; phone: string; expectedUpdatedAt: string | null },
  ) {
    const update = this.db.client
      .from('orders')
      .update({
        recipient_name: body.recipientName,
        phone: body.phone,
        updated_at: new Date().toISOString(),
      })
      .eq('id', id)
      .eq('status', 'pending');
    const guarded = body.expectedUpdatedAt === null
      ? update.is('updated_at', null)
      : update.eq('updated_at', body.expectedUpdatedAt);
    const { data, error } = await guarded
      .select('id,recipient_name,phone,updated_at')
      .maybeSingle();
    this.check(error);
    if (!data) {
      throw new ConflictException('Đơn đã thay đổi hoặc không còn Chờ duyệt. Hãy tải lại chi tiết đơn.');
    }
    return data;
  }
  private search(q: string) {
    return q
      .slice(0, 100)
      .replace(/[,%.()"\\]/g, ' ')
      .trim();
  }
  async customers(page?: string, q?: string) {
    const p = this.pagination(page);
    let query = this.db.client
      .from('users')
      .select(
        'id,email,full_name,phone,avatar,birthday:birth_date,gender,role,status,created_at',
        { count: 'exact' },
      )
      .eq('role', 'customer')
      .order('created_at', { ascending: false })
      .order('id')
      .range(p.lo, p.hi);
    if (q?.trim()) {
      const term = this.search(q);
      query = query.or(
        `full_name.ilike.%${term}%,email.ilike.%${term}%,phone.ilike.%${term}%`,
      );
    }
    const { data, error, count } = await query;
    this.check(error);
    return { data: data ?? [], total: count ?? 0, page: p.page };
  }
  async customer(id: string) {
    const { data, error } = await this.db.client
      .from('users')
      .select(
        'id,email,full_name,phone,avatar,birthday:birth_date,gender,role,status,created_at',
      )
      .eq('id', id)
      .eq('role', 'customer')
      .maybeSingle();
    this.check(error);
    if (!data) throw new NotFoundException();
    const addresses = await this.db.client
      .from('addresses')
      .select(
        'id,recipient_name,phone,province,district,ward,address_detail,is_default',
      )
      .eq('user_id', id);
    this.check(addresses.error);
    return { ...data, addresses: addresses.data ?? [] };
  }
  async inventory(page?: string, q?: string, low?: string) {
    const p = this.pagination(page);
    let query = this.db.client
      .from('product_variants')
      .select(
        '*,products!inner(name,status,category_id,product_images(url,is_primary))',
        { count: 'exact' },
      )
      .order('stock')
      .order('id')
      .range(p.lo, p.hi);
    if (q?.trim()) query = query.ilike('sku', `%${this.search(q)}%`);
    if (low === 'true') query = query.lt('stock', 5);
    const { data, error, count } = await query;
    this.check(error);
    return { data: data ?? [], total: count ?? 0, page: p.page };
  }
  async movements(page?: string, variant?: string) {
    const p = this.pagination(page);
    let query = this.db.client
      .from('erp_stock_movements')
      .select('*,users(full_name)', { count: 'exact' })
      .order('created_at', { ascending: false })
      .order('id')
      .range(p.lo, p.hi);
    if (variant) query = query.eq('variant_id', variant);
    const { data, error, count } = await query;
    this.check(error);
    return { data: data ?? [], total: count ?? 0, page: p.page };
  }
  async adjust(
    id: string,
    body: { delta: number; expectedStock: number; reason: string },
    admin: string,
  ) {
    const { data, error } = await this.db.client.rpc('erp_adjust_stock', {
      p_variant: id,
      p_delta: body.delta,
      p_expected: body.expectedStock,
      p_reason: body.reason,
      p_admin: admin,
    });
    if (error?.code === 'P0001') throw new BadRequestException(error.message);
    this.check(error);
    return data;
  }
  async notes(type: string, id: string) {
    const { data, error } = await this.db.client
      .from('erp_notes')
      .select('*,author:users!erp_notes_admin_id_fkey(full_name)')
      .eq('entity_type', type)
      .eq('entity_id', id)
      .order('created_at', { ascending: false });
    this.check(error);
    return data ?? [];
  }
  async addNote(
    type: string,
    id: string,
    body: { body: string; flagged: boolean },
    admin: string,
  ) {
    const table = { review: 'reviews', customer: 'users', order: 'orders' }[
      type
    ];
    if (!table) throw new BadRequestException();
    const target = await this.db.client
      .from(table)
      .select('id')
      .eq('id', id)
      .maybeSingle();
    this.check(target.error);
    if (!target.data) throw new NotFoundException();
    const { data, error } = await this.db.client
      .from('erp_notes')
      .insert({
        entity_type: type,
        entity_id: id,
        body: body.body,
        flagged: body.flagged,
        admin_id: admin,
      })
      .select('*')
      .single();
    this.check(error);
    return data;
  }
  async resolveNote(id: string, admin: string) {
    const { data, error } = await this.db.client
      .from('erp_notes')
      .update({
        status: 'resolved',
        resolved_by: admin,
        resolved_at: new Date().toISOString(),
      })
      .eq('id', id)
      .eq('status', 'open')
      .select('*')
      .maybeSingle();
    this.check(error);
    if (data) return data;
    const existing = await this.db.client
      .from('erp_notes')
      .select('*')
      .eq('id', id)
      .eq('status', 'resolved')
      .maybeSingle();
    this.check(existing.error);
    if (!existing.data) throw new NotFoundException();
    return existing.data;
  }
  async advanceOrder(
    id: string,
    status: string,
    expected: string,
    admin: string,
  ) {
    const { data, error } = await this.db.client.rpc('erp_advance_order', {
      p_id: id,
      p_status: status,
      p_expected: expected,
      p_admin: admin,
    });
    if (error?.code === 'P0001') throw new BadRequestException(error.message);
    this.check(error);
    return data;
  }
  async cases(page?: string) {
    const p = this.pagination(page);
    const { data, error, count } = await this.db.client
      .from('erp_notes')
      .select('*,author:users!erp_notes_admin_id_fkey(full_name)', {
        count: 'exact',
      })
      .eq('flagged', true)
      .eq('status', 'open')
      .order('created_at', { ascending: false })
      .order('id')
      .range(p.lo, p.hi);
    this.check(error);
    return { data: data ?? [], total: count ?? 0, page: p.page };
  }
  async audits(page?: string) {
    const p = this.pagination(page);
    const { data, error, count } = await this.db.client
      .from('erp_audit')
      .select('*,users(full_name)', { count: 'exact' })
      .order('created_at', { ascending: false })
      .order('id')
      .range(p.lo, p.hi);
    this.check(error);
    return { data: data ?? [], total: count ?? 0, page: p.page };
  }
  async media(bucket: string, prefix: string, page?: string) {
    const p = this.pagination(page);
    if (
      !['lenlab-images', 'lenlab-private'].includes(bucket) ||
      prefix.includes('..') ||
      prefix.startsWith('/')
    )
      throw new BadRequestException('Thư mục không hợp lệ');
    const { data, error } = await this.db.client.storage
      .from(bucket)
      .list(prefix, {
        limit: 51,
        offset: p.lo,
        sortBy: { column: 'name', order: 'asc' },
      });
    this.check(error);
    return Promise.all(
      (data ?? []).map(async (item) => {
        const path = [prefix, item.name].filter(Boolean).join('/');
        const url = !item.id
          ? null
          : bucket === 'lenlab-images'
            ? this.db.client.storage.from(bucket).getPublicUrl(path).data
                .publicUrl
            : (
                await this.db.client.storage
                  .from(bucket)
                  .createSignedUrl(path, 300)
              ).data?.signedUrl;
        return { ...item, path, url };
      }),
    );
  }
}
