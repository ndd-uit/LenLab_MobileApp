import {
  Controller,
  Get,
  Param,
  Post,
  Res,
  UseGuards,
  ForbiddenException,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import type { Response } from 'express';
import { createHash, randomBytes } from 'node:crypto';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { SupabaseService } from '../supabase/supabase.service.js';

@Injectable()
export class DigitalLibraryService {
  constructor(private readonly db: SupabaseService) {}
  async ownedProducts(userId: string) {
    const { data, error } = await this.db.client
      .from('order_items')
      .select('product_id,orders!inner(user_id,payment_status,status)')
      .eq('orders.user_id', userId)
      .in('orders.payment_status', ['paid', 'confirmed', 'vnpay_paid'])
      .neq('orders.status', 'cancelled');
    if (error)
      throw new ServiceUnavailableException(
        'Không thể kiểm tra quyền truy cập',
      );
    return [...new Set((data ?? []).map((row) => row.product_id))];
  }
  async library(userId: string) {
    const ids = await this.ownedProducts(userId);
    if (!ids.length) return [];
    const { data, error } = await this.db.client
      .from('digital_product_files')
      .select('id,product_id,file_name,file_type,products(name)')
      .in('product_id', ids);
    if (error) throw new ServiceUnavailableException('Không thể tải thư viện');
    return data ?? [];
  }
  async grant(userId: string, id: string) {
    const owned = await this.library(userId);
    if (!owned.some((file) => file.id === id))
      throw new ForbiddenException('Bạn chưa có quyền truy cập tài liệu này');
    const token = randomBytes(32).toString('hex');
    const { error } = await this.db.client
      .from('download_grants')
      .insert({
        user_id: userId,
        file_id: id,
        token_hash: createHash('sha256').update(token).digest('hex'),
        expires_at: new Date(Date.now() + 120000).toISOString(),
      });
    if (error)
      throw new ServiceUnavailableException('Không thể tạo liên kết tải');
    return { downloadPath: `/library/download/${token}`, expiresIn: 120 };
  }
  async download(token: string) {
    if (!/^[a-f0-9]{64}$/.test(token))
      throw new NotFoundException('Liên kết không hợp lệ');
    const { data: grant, error } = await this.db.client
      .from('download_grants')
      .update({ used_at: new Date().toISOString() })
      .eq('token_hash', createHash('sha256').update(token).digest('hex'))
      .is('used_at', null)
      .gt('expires_at', new Date().toISOString())
      .select('file_id,user_id')
      .maybeSingle();
    if (error)
      throw new ServiceUnavailableException('Không thể kiểm tra liên kết');
    if (!grant)
      throw new ForbiddenException(
        'Liên kết đã dùng hoặc hết hạn. Hãy tạo liên kết mới trong ứng dụng.',
      );
    const owned = await this.library(grant.user_id);
    if (!owned.some((file) => file.id === grant.file_id))
      throw new ForbiddenException();
    const { data: file, error: fileError } = await this.db.client
      .from('digital_product_files')
      .select('storage_path,file_name')
      .eq('id', grant.file_id)
      .single();
    if (fileError || !file?.storage_path)
      throw new NotFoundException('Tệp chưa được quản trị viên tải lên');
    const { data, error: storageError } = await this.db.client.storage
      .from('lenlab-private')
      .download(file.storage_path);
    if (storageError || !data)
      throw new ServiceUnavailableException('Không tải được tệp');
    return {
      bytes: Buffer.from(await data.arrayBuffer()),
      mime: data.type,
      name: file.file_name ?? 'lenlab-file',
    };
  }
}
@Controller('library')
export class DigitalLibraryController {
  constructor(private readonly library: DigitalLibraryService) {}
  @UseGuards(JwtAuthGuard)
  @Get()
  list(@CurrentUser('id') id: string) {
    return this.library.library(id);
  }
  @UseGuards(JwtAuthGuard)
  @Post(':id/access')
  access(@CurrentUser('id') userId: string, @Param('id') id: string) {
    return this.library.grant(userId, id);
  }
  @Get('download/:token')
  async download(@Param('token') token: string, @Res() res: Response) {
    const file = await this.library.download(token);
    res
      .set({
        'Content-Type': file.mime,
        'Content-Disposition': `attachment; filename*=UTF-8''${encodeURIComponent(file.name)}`,
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff',
      })
      .send(file.bytes);
  }
}
