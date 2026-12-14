import { prepareFaqWrite, readFaqCatalog } from '../features/faq-catalog.js';
import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import { isUUID } from 'class-validator';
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
      icon: choice('Biểu tượng', [
        'default', 'materials', 'decor', 'fashion', 'combo', 'toys',
        'yarn', 'thread', 'needles', 'crochet', 'scissors', 'ruler',
        'buttons', 'sewing', 'handmade', 'bags', 'gifts', 'flowers',
        'hearts', 'keychains', 'clothes', 'baby', 'blankets', 'accessories',
      ]),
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
      sku: text('SKU'),
      price: number('Giá biến thể', true),
      old_price: number('Giá gốc'),
      stock: number('Tồn kho', true),
      color: text('Màu sắc'),
      size: text('Kích thước'),
      image_id: ref('Ảnh phân loại','images'),
      is_sellable: {label:'Đang bán', type:'boolean'},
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
  faq: {
    label: 'Câu hỏi thường gặp',
    noDelete: true,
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
    label: 'Banner trang chủ',
    table: 'banners',
    fields: {
      title: text('Tiêu đề', true),
      image: { label: 'Ảnh', type: 'image', required: true },
      link: choice('Trang đích', ['/products', '/vouchers', '/custom-orders', '/chat']),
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
    if (name === 'faq') {
      const { rows } = await readFaqCatalog(this.db);
      return { data: rows.slice((page - 1) * 50, page * 50), total: rows.length, page };
    }
    const select =
      name === 'products'
        ? '*,categories(name),product_variants(*),product_images(*)'
        : name === 'reviews'
          ? '*,users(full_name,email),products(name),orders(id,user_id,status,order_code,order_items(product_id))'
          : ['variants', 'images'].includes(name)
            ? '*,products(name)'
            : '*';
    let query = this.db.client
      .from(resource.table)
      .select(select, { count: 'exact' });
    if (name === 'products') {
      query = query.or('type.eq.physical,type.is.null');
    }
    const { data, error, count } = await query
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
  async updateLabels(id: string, body: any) {
    const labels = [body?.option_label_1, body?.option_label_2];
    if (labels.some(x => typeof x !== 'string' || !x.trim() || x.trim().length > 32)
      || labels[0].trim().toLowerCase() === labels[1].trim().toLowerCase())
      throw new BadRequestException('Cần hai tên nhóm khác nhau, tối đa 32 ký tự');
    const {error} = await this.db.client.from('products').update({
      option_label_1: labels[0].trim(), option_label_2: labels[1].trim(),
    }).eq('id', id).select('id').single();
    if (error) throw new BadRequestException('Không lưu được tên nhóm');
    return {id};
  }

  async createVariants(id: string, rows: unknown) {
    if (!Array.isArray(rows) || !rows.length || rows.length > 100)
      throw new BadRequestException('Mỗi lần tạo từ 1 đến 100 phân loại');
    const values = rows.map(row => {
      const data = this.validate(catalogResources.variants!, {
        product_id:id, color:row?.color ?? null, size:row?.size ?? null,
        name:[row?.color, row?.size].filter(x=>typeof x==='string' && x.trim()).map(x=>x.trim()).join(' · '),
        price:row?.price, stock:row?.stock, old_price:row?.old_price ?? null, image_id:row?.image_id ?? null,
      }, true);
      if (!data.price || (data.old_price != null && Number(data.old_price)<=Number(data.price)))
        throw new BadRequestException('Kiểm tra giá bán và giá gốc');
      return data;
    });
    // One INSERT. A conflict rolls back the entire set, including generated SKUs.
    const {data,error} = await this.db.client.from('product_variants').insert(values).select('id');
    if (error) throw new BadRequestException(error.code==='23505'
      ? 'Phân loại đã tồn tại. Hãy tải lại danh sách.'
      : 'Không tạo được nhóm phân loại');
    return {rows:data};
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
      if (field.type === 'image' &&
          !(value as string).startsWith('https://') &&
          !this.db.isLocalPublicImageUrl(value as string))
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
  ) {
    const resource = this.definition(name);
    if (!id && resource.noCreate)
      throw new BadRequestException('Không thể tạo bản ghi này');
    let expectedVersion: number | undefined;
    let expectedStock: number | undefined;
    if (name === 'variants' && id && input && typeof input === 'object' &&
        !Array.isArray(input) && 'expected_stock' in input) {
      const { expected_stock, ...fields } = input;
      if (typeof expected_stock !== 'number' ||
          !Number.isSafeInteger(expected_stock) || expected_stock < 0 ||
          expected_stock > 2147483647 || !('stock' in fields)) {
        throw new BadRequestException('Số tồn kho gốc không hợp lệ');
      }
      expectedStock = expected_stock;
      input = fields;
    }
    if (name === 'vouchers' && id && input && typeof input === 'object' &&
        !Array.isArray(input) && 'expected_version' in input) {
      const { expected_version, ...fields } = input;
      if (typeof expected_version !== 'number' ||
          !Number.isSafeInteger(expected_version) || expected_version < 1) {
        throw new BadRequestException('Phiên bản voucher không hợp lệ');
      }
      expectedVersion = expected_version;
      input = fields;
    }
    let data = this.validate(resource, input, !id);
    const faqId = name === 'faq' ? id : undefined;
    if (name === 'faq') {
      ({ id, data } = await prepareFaqWrite(this.db, id, data));
    }
    if (name === 'variants' && id && data.sku === null) {
      throw new BadRequestException('Không thể để trống SKU của biến thể đã lưu.');
    }
    let voucherVersion: number | undefined;
    if (
      name === 'variants' &&
      id &&
      (data.name !== undefined || data.product_id !== undefined)
    ) {
      const variant = await this.variantIdentity(id);
      if (data.product_id !== undefined && data.product_id !== variant.product_id)
        throw new BadRequestException('Không thể chuyển biến thể sang sản phẩm khác.');
      if (data.name !== undefined && data.name !== variant.name)
        await this.ensureUnusedVariant(variant);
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
        voucherVersion = Number(previous.version);
        if (expectedVersion !== undefined && expectedVersion !== voucherVersion) {
          throw new ConflictException('Voucher đã thay đổi. Hãy tải lại danh sách.');
        }
        data.version = voucherVersion + 1;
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
        // Every customer may redeem a newly created voucher only once.
        data.per_customer_limit = 1;
        data.publication ??= 'public';
        data.campaign_kind ??=
          final.discount_type === 'percent' ? 'percentage' : 'fixed';
      }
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
    if (!id && name === 'categories' && !data.slug)
      data.slug = randomUUID();
    let query = id
      ? this.db.client.from(resource.table).update(data).eq('id', id)
      : this.db.client.from(resource.table).insert(data);
    if (voucherVersion !== undefined) query = query.eq('version', voucherVersion);
    if (expectedStock !== undefined) query = query.eq('stock', expectedStock);
    const { data: saved, error } = await query.select('*').maybeSingle();
    if (error?.code === '23505')
      throw new BadRequestException('Mã hoặc tên đã được sử dụng');
    if (error)
      throw new BadRequestException(
        'Không lưu được dữ liệu. Kiểm tra liên kết và các trường bắt buộc.',
      );
    if (!saved) {
      if (expectedStock !== undefined) {
        throw new ConflictException('Tồn kho đã thay đổi. Hãy tải lại trước khi lưu.');
      }
      if (voucherVersion !== undefined) {
        throw new ConflictException('Voucher đã thay đổi. Hãy tải lại danh sách.');
      }
      throw new NotFoundException();
    }
    return faqId ? { ...saved, id: faqId } : saved;
  }

  async productVariants(productId: string) {
    const { data, error } = await this.db.client
      .from('product_variants')
      .select('id, name, sku, price, old_price, stock, image_id, is_sellable, color, size')
      .eq('product_id', productId)
      .order('name')
      .order('id');
    if (error) throw new ServiceUnavailableException('Không tải được biến thể');
    return data ?? [];
  }
  async reorderBanners(input: unknown) {
    const invalid = () => new BadRequestException('Danh sách thứ tự banner không hợp lệ.');
    if (!input || typeof input !== 'object' || Array.isArray(input)) throw invalid();
    const { ids, expected } = input as { ids?: unknown; expected?: unknown };
    if (!Array.isArray(ids) || ids.length < 1 || ids.length > 1000 ||
        ids.some((id) => typeof id !== 'string' || !isUUID(id)) ||
        new Set(ids.map((id: string) => id.toLowerCase())).size !== ids.length ||
        !Array.isArray(expected) || expected.length !== ids.length) throw invalid();
    const snapshot = expected.map((row) => {
      if (!row || typeof row !== 'object' || Array.isArray(row) ||
          typeof row.id !== 'string' || !isUUID(row.id) ||
          !Number.isInteger(row.sort_order) || row.sort_order < -2147483648 || row.sort_order > 2147483647) throw invalid();
      return { id: row.id.toLowerCase(), sort_order: row.sort_order };
    });
    const expectedIds = new Set(snapshot.map((row) => row.id));
    if (expectedIds.size !== ids.length || ids.some((id: string) => !expectedIds.has(id.toLowerCase()))) throw invalid();
    const { data, error } = await this.db.client.rpc('admin_reorder_banners', {
      p_ids: ids.map((id: string) => id.toLowerCase()), p_expected: snapshot,
    });
    if (data === 'changed') throw new ConflictException('Danh sách banner đã thay đổi. Hãy tải lại rồi sắp xếp.');
    if (error || data !== 'updated') throw new ServiceUnavailableException('Không lưu được thứ tự banner. Vui lòng thử lại.');
    return { success: true };
  }
  async productImages(productId: string) {
    const { data, error } = await this.db.client
      .from('product_images')
      .select('id,url,is_primary,sort_order')
      .eq('product_id', productId)
      .order('sort_order')
      .order('id');
    if (error) throw new ServiceUnavailableException('Không tải được ảnh sản phẩm');
    return data ?? [];
  }
  async setProductsVisibility(input: unknown, visible: boolean) {
    if (!Array.isArray(input) || input.length === 0 || input.length > 50 ||
        input.some((id) => typeof id !== 'string' || !isUUID(id))) {
      throw new BadRequestException('Chọn từ 1 đến 50 sản phẩm hợp lệ.');
    }
    const ids = [...new Set(input.map((id: string) => id.toLowerCase()))];
    const { data, error } = await this.db.client.from('products')
      .update({ status: visible ? 'active' : 'hidden' })
      .in('id', ids)
      .eq('status', visible ? 'hidden' : 'active')
      .select('id');
    if (error)
      throw new ServiceUnavailableException('Không thể đổi trạng thái sản phẩm. Hãy thử lại.');
    return visible
      ? { shownCount: data?.length ?? 0 }
      : { hiddenCount: data?.length ?? 0 };
  }

  async remove(name: string, id: string, expectedVersion?: string) {
    const resource = this.definition(name);
    if (resource.noDelete)
      throw new BadRequestException('Không thể xóa bản ghi này');
    if (name === 'vouchers') {
      const version = Number(expectedVersion);
      if (!expectedVersion || !/^\d+$/.test(expectedVersion) ||
          version < 1 || version > 2147483647) {
        throw new BadRequestException('Phiên bản voucher không hợp lệ.');
      }
      const { data, error } = await this.db.client.rpc('admin_delete_unused_voucher', {
        p_id: id,
        p_expected_version: version,
      });
      if (data === 'used' || error?.code === '23503') {
        throw new ConflictException('Voucher đã dùng trong đơn hàng. Hãy ngừng công bố thay vì xóa.');
      }
      if (data === 'changed') {
        throw new ConflictException('Voucher đã thay đổi. Hãy tải lại danh sách.');
      }
      if (data === 'missing') throw new NotFoundException('Voucher không tồn tại.');
      if (error || data !== 'deleted') {
        throw new ServiceUnavailableException('Không thể xóa voucher lúc này.');
      }
      return { success: true };
    }
    if (name === 'variants') {
      const { data, error } = await this.db.client.rpc('admin_delete_variant', {
        p_id: id,
      });
      if (error?.code === '23503') {
        throw new ConflictException(
          'Biến thể đang có trong giỏ hàng hoặc đơn hàng. Hãy chỉnh tồn kho nếu muốn ngừng bán.',
        );
      }
      if (error || !data)
        throw new ServiceUnavailableException('Không thể xóa biến thể lúc này.');
      if (data === 'missing')
        throw new NotFoundException('Biến thể không tồn tại.');
      if (data === 'default_variant')
        throw new ConflictException('Không thể xóa biến thể Tiêu chuẩn của sản phẩm.');
      if (data === 'last_variant')
        throw new ConflictException('Sản phẩm phải giữ ít nhất một biến thể.');
      if (data !== 'deleted')
        throw new ServiceUnavailableException('Không thể xác nhận kết quả xóa biến thể.');
      return { success: true };
    }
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
