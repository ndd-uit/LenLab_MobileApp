import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  ServiceUnavailableException,
} from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import { IsIn, IsString, MaxLength } from 'class-validator';
import { SupabaseService } from '../supabase/supabase.service.js';

export class UploadDto {
  @IsIn(['avatar', 'review', 'custom', 'catalog', 'digital']) purpose!: string;
  @IsIn([
    'image/jpeg',
    'image/png',
    'image/webp',
    'application/pdf',
    'video/mp4',
  ])
  mime!: string;
  @IsString() @MaxLength(255) name!: string;
  @IsString() @MaxLength(70_000_000) data!: string;
}
@Injectable()
export class MediaService {
  constructor(private readonly db: SupabaseService) {}
  async upload(user: { id: string; role: string }, dto: UploadDto) {
    if (['digital', 'catalog'].includes(dto.purpose) && user.role !== 'admin')
      throw new ForbiddenException();
    if (!/^[A-Za-z0-9+/]+={0,2}$/.test(dto.data))
      throw new BadRequestException('Tệp không hợp lệ');
    const bytes = Buffer.from(dto.data, 'base64');
    const max = dto.purpose === 'digital' ? 50 * 1024 * 1024 : 5 * 1024 * 1024;
    if (!bytes.length || bytes.length > max)
      throw new BadRequestException('Tệp vượt dung lượng cho phép');
    const png = bytes
      .subarray(0, 8)
      .equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]));
    const jpg = bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255;
    const webp =
      bytes.toString('ascii', 0, 4) === 'RIFF' &&
      bytes.toString('ascii', 8, 12) === 'WEBP';
    const mime = png
      ? 'image/png'
      : jpg
        ? 'image/jpeg'
        : webp
          ? 'image/webp'
          : bytes.toString('ascii', 0, 5) === '%PDF-'
            ? 'application/pdf'
            : bytes.toString('ascii', 4, 8) === 'ftyp'
              ? 'video/mp4'
              : null;
    if (
      mime !== dto.mime ||
      (dto.purpose !== 'digital' && !mime?.startsWith('image/'))
    )
      throw new BadRequestException('Định dạng tệp không hợp lệ');
    const bucket = ['custom', 'digital'].includes(dto.purpose)
      ? 'lenlab-private'
      : 'lenlab-images';
    const extension: Record<string, string> = {
      'image/jpeg': 'jpg',
      'image/png': 'png',
      'image/webp': 'webp',
      'application/pdf': 'pdf',
      'video/mp4': 'mp4',
    };
    const path = `${user.id}/${dto.purpose}/${randomUUID()}.${extension[dto.mime]}`;
    const { error } = await this.db.client.storage
      .from(bucket)
      .upload(path, bytes, { contentType: dto.mime, upsert: false });
    if (error)
      throw new ServiceUnavailableException(
        'Không thể tải tệp lên. Kiểm tra bucket Storage và migration 006.',
      );
    return {
      url:
        bucket === 'lenlab-private'
          ? path
          : this.db.client.storage.from(bucket).getPublicUrl(path).data
              .publicUrl,
      path,
    };
  }
  async customImage(path: string | null) {
    if (!path) return null;
    if (path === 'default-sample.png') return null;
    // Custom attachments are private paths; legacy remote images are retained.
    if (path.startsWith('https://')) return path;
    const { data, error } = await this.db.client.storage
      .from('lenlab-private')
      .createSignedUrl(path, 600);
    if (error) throw new ServiceUnavailableException('Không thể tải ảnh mẫu');
    return data.signedUrl;
  }
}
