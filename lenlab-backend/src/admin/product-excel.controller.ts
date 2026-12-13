import {
  BadRequestException,
  Body,
  ConflictException,
  Controller,
  Get,
  Post,
  ServiceUnavailableException,
  UseGuards,
} from '@nestjs/common';
import { createHash } from 'node:crypto';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { Roles } from '../common/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { RolesGuard } from '../common/guards/roles.guard.js';
import { SupabaseService } from '../supabase/supabase.service.js';
import { MediaService } from '../features/media.service.js';
import { parseWorkbook, workbook } from './product-workbook.js';
import { validateImport } from './product-import.js';

import {
  archiveProducts,
  excelImages,
  unpackProducts,
} from './product-archive.js';
type Input = {
  archive?: boolean;
  file: string;
  photos?: { name: string; data?: string }[];
  digest?: string;
};

@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('admin')
@Controller('admin/manage/excel')
export class ProductExcelController {
  constructor(
    private readonly db: SupabaseService,
    private readonly media: MediaService,
  ) {}
  private async all(table: string, fields: string, physical = false) {
    const rows: any[] = [];
    for (;;) {
      let q = this.db.client.from(table).select(fields).order('id');
      if (physical) q = q.or('type.eq.physical,type.is.null');
      const { data, error } = await q.range(rows.length, rows.length + 199);
      if (error || !data)
        throw new ServiceUnavailableException(
          'Không tải được dữ liệu sản phẩm. Kiểm tra migration nhập Excel.',
        );
      rows.push(...data);
      if (data.length < 200) return rows;
    }
  }
  @Get('template') async template() {
    return {
      file: await workbook(await this.all('categories', 'id,name,status')),
    };
  }
  @Get('export-zip') async exportZip() {
    return archiveProducts(
      await this.all('categories', 'id,name,status'),
      await this.all(
        'products',
        '*,categories(name),product_variants(*),product_images(*)',
        true,
      ),
      this.db,
    );
  }
  @Get('export') async exportAll() {
    const products = await this.all(
      'products',
      '*,categories(name),product_variants(*),product_images(*)',
      true,
    );
    return {
      file: await workbook(
        await this.all('categories', 'id,name,status'),
        excelImages(products),
      ),
    };
  }
  private async check(input: Input) {
    const payload =
      input?.archive === true ? await unpackProducts(input.file) : input;
    const rows = await parseWorkbook(payload?.file);
    const photos = payload.photos ?? [];
    if (
      !Array.isArray(photos) ||
      photos.some((f) => typeof f?.name !== 'string' || f.name.length > 255) ||
      new Set(photos.map((f) => f.name)).size !== photos.length
    )
      throw new BadRequestException('Tên file ảnh không hợp lệ hoặc bị trùng.');
    const [categories, existing] = await Promise.all([
      this.all('categories', 'id,name,status'),
      this.all('products', 'id,name,slug,import_code'),
    ]);
    const result = validateImport(
      rows,
      categories,
      existing,
      new Set(photos.map((f) => f.name)),
    );
    const digest = createHash('sha256')
      .update(input.file)
      .update(JSON.stringify(result.products))
      .digest('hex');
    return { ...result, digest, photos };
  }
  @Post('preview') async preview(@Body() input: Input) {
    const { preview, products, digest, needed } = await this.check(input);
    return {
      rows: preview,
      count: products.length,
      withoutImages: products.filter((p) => !p.images.length).length,
      digest,
      needed,
    };
  }
  @Post('import') async importNew(
    @Body() input: Input,
    @CurrentUser() admin: { id: string; role: string },
  ) {
    const { preview, products, digest, needed, photos } =
      await this.check(input);
    if (digest !== input.digest || preview.some((r) => r.errors.length))
      throw new ConflictException(
        'Dữ liệu không hợp lệ hoặc đã thay đổi. Hãy xem trước lại.',
      );
    const urls = new Map<string, string>();
    const paths: string[] = [];
    let sent = false;
    try {
      for (const name of needed) {
        const data = photos.find((f) => f.name === name)?.data;
        if (typeof data !== 'string')
          throw new BadRequestException('Thiếu tệp ' + name);
        const mime = /\.png$/i.test(name)
          ? 'image/png'
          : /\.webp$/i.test(name)
            ? 'image/webp'
            : 'image/jpeg';
        const photo = await this.media.upload(admin, {
          purpose: 'catalog',
          name,
          mime,
          data,
        });
        paths.push(photo.path);
        if (photo.path.endsWith('-detail.webp'))
          paths.push(photo.path.replace(/-detail\.webp$/, '-thumb.webp'));
        urls.set(name, photo.url);
      }
      for (const p of products) {
        p.images = p.images.map((x) => urls.get(x) ?? x);
        for (const v of p.variants) v.image = urls.get(v.image) ?? v.image;
      }
      sent = true;
      const result = await this.db.client.rpc('admin_import_products', {
        p_products: products,
      });
      if (result.error) {
        // On a lost network response the commit may have succeeded. Never remove its media.
        if (/^[0-9A-Z]{5}$/.test(result.error.code)) sent = false;
        if (result.error.code === '23505')
          throw new ConflictException(
            'Trùng sản phẩm hoặc phân loại. Hãy xem trước lại.',
          );
        throw new ServiceUnavailableException(
          'Chưa xác nhận được kết quả nhập. Tải lại danh sách trước khi thử lại.',
        );
      }
      return { count: result.data, variants: preview.length };
    } catch (error) {
      if (!sent && paths.length)
        await this.db.client.storage.from('lenlab-images').remove(paths);
      throw error;
    }
  }
}
