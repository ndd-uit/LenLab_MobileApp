import {
  BadRequestException,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import { SupabaseService } from '../supabase/supabase.service.js';
import { MediaService } from '../features/media.service.js';

type Field = {
  label: string;
  type:
    | 'text'
    | 'long'
    | 'number'
    | 'boolean'
    | 'date'
    | 'list'
    | 'image'
    | 'file'
    | 'reference';
  required?: boolean;
  choices?: string[];
  reference?: string;
};
type Resource = {
  label: string;
  table: string;
  fields: Record<string, Field>;
  readOnly?: boolean;
  noCreate?: boolean;
  noDelete?: boolean;
};
const text = (label: string, required = false): Field => ({
  label,
  type: 'text',
  required,
});
const number = (label: string, required = false): Field => ({
  label,
  type: 'number',
  required,
});
const choice = (label: string, choices: string[], required = false): Field => ({
  ...text(label, required),
  choices,
});
const ref = (label: string, reference: string, required = false): Field => ({
  label,
  type: 'reference',
  reference,
  required,
});
export const catalogResources: Record<string, Resource> = {
  returns: {
    label: 'Yêu cầu đổi/trả',
    table: 'return_requests',
    noCreate: true,
    noDelete: true,
    fields: {
      status: choice(
        'Trạng thái',
        ['reviewing', 'accepted', 'rejected', 'completed'],
        true,
      ),
      admin_note: { label: 'Phản hồi cho khách', type: 'long' },
    },
  },
  products: {
    label: 'Sản phẩm',
    table: 'products',
    fields: {
      name: text('Tên sản phẩm', true),
      category_id: ref('Danh mục', 'categories', true),
      price: number('Giá bán', true),
      old_price: number('Giá cũ'),
      description: { label: 'Mô tả', type: 'long' },
      detail: { label: 'Thông tin chi tiết', type: 'long' },
      type: choice('Loại', ['physical', 'digital']),
      status: choice('Hiển thị', ['active', 'hidden']),
      stock: number('Tồn biến thể Tiêu chuẩn'),
      sku: text('SKU Tiêu chuẩn'),
      cover_url: { label: 'Ảnh chính', type: 'image' },
    },
  },
  categories: {
    label: 'Danh mục',
    table: 'categories',
    fields: {
      name: text('Tên danh mục', true),
      slug: text('Đường dẫn'),
      status: choice('Trạng thái', ['active', 'hidden']),
      parent_id: ref('Danh mục cha', 'categories'),
      image: { label: 'Ảnh', type: 'image' },
    },
  },
  variants: {
    label: 'Biến thể và kho',
    table: 'product_variants',
    fields: {
      product_id: ref('Sản phẩm', 'products', true),
      name: text('Tên biến thể', true),
      sku: text('SKU', true),
      price: number('Giá biến thể', true),
      stock: number('Tồn kho', true),
      color: text('Màu sắc'),
      size: text('Kích thước'),
    },
  },
  images: {
    label: 'Ảnh sản phẩm',
    table: 'product_images',
    fields: {
      product_id: ref('Sản phẩm', 'products', true),
      url: { label: 'Ảnh', type: 'image', required: true },
      is_primary: { label: 'Ảnh chính', type: 'boolean' },
      sort_order: number('Thứ tự'),
    },
  },
  vouchers: {
    label: 'Voucher',
    table: 'vouchers',
    fields: {
      code: text('Mã giảm giá', true),
      title: text('Tên chương trình'),
      description: { label: 'Mô tả', type: 'long' },
      discount_type: choice('Loại giảm', ['fixed', 'percent'], true),
      discount_value: number('Mức giảm', true),
      max_discount: number('Giảm tối đa'),
      min_order_amount: number('Đơn tối thiểu'),
      usage_limit: number('Tổng lượt dùng', true),
      start_date: { label: 'Bắt đầu', type: 'date', required: true },
      end_date: { label: 'Kết thúc', type: 'date', required: true },
      status: choice('Trạng thái', ['active', 'inactive']),
      publication: choice('Công bố', ['public', 'draft']),
      campaign_kind: choice('Loại chương trình', ['fixed', 'percentage']),
      is_new: { label: 'Nhãn mới', type: 'boolean' },
    },
  },
  reviews: {
    label: 'Đánh giá',
    table: 'reviews',
    noCreate: true,
    noDelete: true,
    fields: {
      admin_reply: { label: 'Phản hồi của shop', type: 'long' },
    },
  },
  blogs: {
    label: 'Bài viết',
    table: 'blogs',
    fields: {
      title: text('Tiêu đề', true),
      slug: text('Đường dẫn'),
      content: { label: 'Nội dung', type: 'long', required: true },
      thumbnail: { label: 'Ảnh bìa', type: 'image' },
      status: choice('Trạng thái', ['published', 'draft']),
    },
  },
  'blog-products': {
    label: 'Nguyên liệu trong bài',
    table: 'blog_products',
    fields: {
      blog_id: ref('Bài viết', 'blogs', true),
      product_id: ref('Sản phẩm', 'products', true),
    },
  },
  files: {
    label: 'Tài liệu sản phẩm số',
    table: 'digital_product_files',
    fields: {
      product_id: ref('Sản phẩm', 'products', true),
      file_name: text('Tên tài liệu', true),
      file_type: choice('Loại tệp', ['pdf', 'video'], true),
      storage_path: {
        label: 'Tệp PDF hoặc video',
        type: 'file',
        required: true,
      },
    },
  },
  faq: {
    label: 'Câu hỏi cho chatbot',
    table: 'faq_items',
    fields: {
      question: text('Câu hỏi', true),
      answer: { label: 'Câu trả lời', type: 'long', required: true },
      keywords: { label: 'Từ khóa, cách nhau bằng dấu phẩy', type: 'list' },
      category: choice('Nhóm', ['products', 'orders', 'payments', 'shipping']),
      is_active: { label: 'Kích hoạt', type: 'boolean' },
    },
  },
  banners: {
    label: 'Banner',
    table: 'banners',
    fields: {
      title: text('Tiêu đề', true),
      image: { label: 'Ảnh', type: 'image', required: true },
      link: text('Đích trong app, ví dụ /products'),
      is_active: { label: 'Hiển thị', type: 'boolean' },
      sort_order: number('Thứ tự'),
    },
  },
};
@Injectable()
export class AdminCatalogService {
  constructor(
    private readonly db: SupabaseService,
    private readonly media: MediaService,
  ) {}
  metadata() {
    return catalogResources;
  }
  definition(name: string) {
    const resource = catalogResources[name];
    if (!resource) throw new NotFoundException('Chức năng không tồn tại');
    return resource;
  }
  async list(name: string, page = 1) {
    const resource = this.definition(name);
    if (!Number.isInteger(page) || page < 1)
      throw new BadRequestException('Trang không hợp lệ');
    const select =
      name === 'products'
        ? '*,categories(name),product_variants(*),product_images(*)'
        : name === 'reviews'
          ? '*,users(full_name,email),products(name),orders(id,user_id,status,order_code,order_items(product_id))'
          : ['variants', 'images', 'files', 'blog-products'].includes(name)
            ? '*,products(name)'
            : '*';
    const { data, error, count } = await this.db.client
      .from(resource.table)
      .select(select, { count: 'exact' })
      .order('id')
      .range((page - 1) * 50, page * 50 - 1);
    if (error) throw new ServiceUnavailableException('Không tải được dữ liệu');
    const rows =
      name === 'reviews'
        ? (data ?? []).map((item: any) => ({
            ...item,
            verified_purchase:
              item.verified_purchase ||
              (item.orders?.user_id === item.user_id &&
                ['delivered', 'completed'].includes(item.orders?.status) &&
                item.orders?.order_items?.some(
                  (line: any) => line.product_id === item.product_id,
                )),
          }))
        : (data ?? []);
    return { data: rows, total: count ?? 0, page };
  }
  validate(resource: Resource, input: unknown, creating: boolean) {
    if (!input || typeof input !== 'object' || Array.isArray(input))
      throw new BadRequestException('Dữ liệu không hợp lệ');
    const result: Record<string, unknown> = {};
    for (const [key, rawValue] of Object.entries(input)) {
      const value = typeof rawValue === 'string' ? rawValue.trim() : rawValue;
      const field = resource.fields[key];
      if (!field) throw new BadRequestException(`Không được sửa trường ${key}`);
      if (value === null || value === '') {
        if (field.required)
          throw new BadRequestException(`Thiếu ${field.label}`);
        result[key] = null;
        continue;
      }
      if (
        field.type === 'number' &&
        (typeof value !== 'number' ||
          !Number.isFinite(value) ||
          !Number.isInteger(value) ||
          value < 0)
      )
        throw new BadRequestException(
          `${field.label} phải là số nguyên không âm`,
        );
      if (field.type === 'boolean' && typeof value !== 'boolean')
        throw new BadRequestException(`${field.label} không hợp lệ`);
      if (
        field.type === 'list' &&
        (!Array.isArray(value) ||
          value.length > 30 ||
          value.some((v) => typeof v !== 'string' || v.length > 100))
      )
        throw new BadRequestException(`${field.label} không hợp lệ`);
      if (
        !['number', 'boolean', 'list'].includes(field.type) &&
        (typeof value !== 'string' ||
          value.length > (field.type === 'long' ? 50000 : 2000))
      )
        throw new BadRequestException(`${field.label} không hợp lệ`);
      if (field.choices && !field.choices.includes(value as string))
        throw new BadRequestException(`${field.label} không hợp lệ`);
      if (
        field.type === 'date' &&
        !Number.isFinite(Date.parse(value as string))
      )
        throw new BadRequestException(`${field.label} không hợp lệ`);
      if (
        field.type === 'reference' &&
        !/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(value as string)
      )
        throw new BadRequestException(`${field.label} không hợp lệ`);
      if (field.type === 'image' && !(value as string).startsWith('https://'))
        throw new BadRequestException(`${field.label} phải là liên kết HTTPS`);
      result[key] = typeof value === 'string' ? value.trim() : value;
    }
    if (creating)
      for (const [key, field] of Object.entries(resource.fields))
        if (field.required && result[key] == null)
          throw new BadRequestException(`Thiếu ${field.label}`);
    if (!Object.keys(result).length)
      throw new BadRequestException('Chưa có dữ liệu cần lưu');
    return result;
  }
  async save(
    name: string,
    id: string | undefined,
    input: unknown,
    adminId: string,
  ) {
    const resource = this.definition(name);
    if (!id && resource.noCreate)
      throw new BadRequestException('Không thể tạo bản ghi này');
    const data = this.validate(resource, input, !id);
    if (
      name === 'variants' &&
      id &&
      (data.name !== undefined || data.product_id !== undefined)
    ) {
      const variant = await this.variantIdentity(id);
      if (
        (data.name !== undefined && data.name !== variant.name) ||
        (data.product_id !== undefined &&
          data.product_id !== variant.product_id)
      )
        await this.ensureUnusedVariant(variant);
    }
    if (name === 'returns' && data.status) {
      const { data: previous, error } = await this.db.client
        .from('return_requests')
        .select('status')
        .eq('id', id!)
        .single();
      if (error) throw new NotFoundException();
      const transitions: Record<string, string[]> = {
        requested: ['reviewing', 'accepted', 'rejected'],
        reviewing: ['accepted', 'rejected'],
        accepted: ['completed'],
      };
      if (!transitions[previous.status]?.includes(data.status as string))
        throw new BadRequestException(
          'Không thể chuyển trạng thái theo thứ tự này',
        );
      const { data: saved, error: updateError } = await this.db.client
        .from('return_requests')
        .update({ ...data, updated_at: new Date().toISOString() })
        .eq('id', id!)
        .eq('status', previous.status)
        .select('*')
        .maybeSingle();
      if (updateError || !saved)
        throw new BadRequestException('Yêu cầu đã thay đổi, hãy tải lại.');
      return saved;
    }
    if (name === 'vouchers') {
      let previous: Record<string, unknown> = {};
      if (id) {
        const row = await this.db.client
          .from('vouchers')
          .select('*')
          .eq('id', id)
          .single();
        if (row.error) throw new NotFoundException();
        previous = row.data;
      }
      const final = { ...previous, ...data };
      if (
        final.discount_type === 'percent' &&
        Number(final.discount_value) > 100
      )
        throw new BadRequestException('Phần trăm giảm không vượt quá 100');
      if (
        Date.parse(final.end_date as string) <=
        Date.parse(final.start_date as string)
      )
        throw new BadRequestException('Ngày kết thúc phải sau ngày bắt đầu');
      if (data.code) data.code = (data.code as string).toUpperCase();
      if (!id) {
        data.publication ??= 'public';
        data.campaign_kind ??=
          final.discount_type === 'percent' ? 'percentage' : 'fixed';
      }
    }
    if (name === 'files') {
      if (
        data.storage_path &&
        !(data.storage_path as string).startsWith(`${adminId}/digital/`)
      )
        throw new BadRequestException(
          'Tệp phải được tải lên từ tài khoản quản trị hiện tại',
        );
      if (!id) data.file_url = data.storage_path;
    }
    if (name === 'reviews' && data.admin_reply)
      data.admin_reply_at = new Date().toISOString();
    if (name === 'products') {
      const { data: product, error } = await this.db.client.rpc(
        'admin_save_product',
        { p_id: id ?? null, p_data: data },
      );
      if (error)
        throw new BadRequestException(
          'Không lưu được sản phẩm. Kiểm tra dữ liệu và migration 006.',
        );
      return product;
    }
    if (name === 'images') {
      const { data: image, error } = await this.db.client.rpc(
        'admin_save_product_image',
        { p_id: id ?? null, p_data: data },
      );
      if (error) throw new BadRequestException('Không lưu được ảnh sản phẩm');
      return image;
    }
    if (!id && ['categories', 'blogs'].includes(name) && !data.slug)
      data.slug = randomUUID();
    let query = id
      ? this.db.client.from(resource.table).update(data).eq('id', id)
      : this.db.client.from(resource.table).insert(data);
    const { data: saved, error } = await query.select('*').maybeSingle();
    if (error?.code === '23505')
      throw new BadRequestException('Mã hoặc tên đã được sử dụng');
    if (error)
      throw new BadRequestException(
        'Không lưu được dữ liệu. Kiểm tra liên kết và các trường bắt buộc.',
      );
    if (!saved) throw new NotFoundException();
    return saved;
  }
  async remove(name: string, id: string) {
    const resource = this.definition(name);
    if (resource.noDelete)
      throw new BadRequestException('Không thể xóa bản ghi này');
    if (name === 'variants')
      await this.ensureUnusedVariant(await this.variantIdentity(id));
    const query =
      name === 'products'
        ? this.db.client
            .from(resource.table)
            .update({ status: 'hidden' })
            .eq('id', id)
        : this.db.client.from(resource.table).delete().eq('id', id);
    const { data, error } = await query.select('id').maybeSingle();
    if (error)
      throw new BadRequestException(
        'Bản ghi đang được sử dụng hoặc không thể xóa.',
      );
    if (!data) throw new NotFoundException();
    return { success: true };
  }
  private async variantIdentity(id: string) {
    const { data, error } = await this.db.client
      .from('product_variants')
      .select('id,product_id,name')
      .eq('id', id)
      .maybeSingle();
    if (error)
      throw new ServiceUnavailableException('Không kiểm tra được biến thể');
    if (!data) throw new NotFoundException('Biến thể không tồn tại');
    return data;
  }
  private async ensureUnusedVariant(variant: {
    product_id: string;
    name: string;
  }) {
    for (const [table, column] of [
      ['order_items', 'variant'],
      ['cart_items', 'variant_id'],
    ]) {
      const { data, error } = await this.db.client
        .from(table!)
        .select('id')
        .eq('product_id', variant.product_id)
        .eq(column!, variant.name)
        .limit(1);
      if (error)
        throw new ServiceUnavailableException(
          'Không kiểm tra được liên kết biến thể',
        );
      if (data?.length)
        throw new BadRequestException(
          'Biến thể đã có trong giỏ hoặc đơn hàng. Giữ mã/tên biến thể và điều chỉnh tồn kho thay vì xóa hoặc đổi liên kết.',
        );
    }
  }
  async customs() {
    const { data, error } = await this.db.client
      .from('custom_product_requests')
      .select('*,users(full_name,email)')
      .order('created_at', { ascending: false })
      .limit(1000);
    if (error) throw new ServiceUnavailableException('Không tải được yêu cầu');
    return Promise.all(
      (data ?? []).map(async (row) => ({
        ...row,
        image: await this.media.customImage(row.image),
      })),
    );
  }
  async progress(id: string, state: string) {
    const previous =
      state === 'in_progress'
        ? 'accepted'
        : state === 'completed'
          ? 'in_progress'
          : null;
    if (!previous) throw new BadRequestException('Trạng thái không hợp lệ');
    const { data, error } = await this.db.client
      .from('custom_product_requests')
      .update({ state, updated_at: new Date().toISOString() })
      .eq('id', id)
      .eq('state', previous)
      .select('id,state')
      .maybeSingle();
    if (error)
      throw new ServiceUnavailableException('Không cập nhật được tiến độ');
    if (!data)
      throw new BadRequestException(
        'Yêu cầu đã thay đổi hoặc chưa đủ điều kiện chuyển trạng thái',
      );
    return data;
  }
}
