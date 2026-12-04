import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  ServiceUnavailableException,
} from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import { IsIn, IsString, MaxLength } from 'class-validator';
import sharp from 'sharp';
import { SupabaseService } from '../supabase/supabase.service.js';

export class UploadDto {
  @IsIn(['avatar', 'review', 'custom', 'catalog', 'banner']) purpose!: string;
  @IsIn([
    'image/jpeg',
    'image/png',
    'image/webp',
  ])
  mime!: string;
  @IsString() @MaxLength(255) name!: string;
  @IsString() @MaxLength(70_000_000) data!: string;
}
@Injectable()
export class MediaService {
  constructor(private readonly db: SupabaseService) {}
  async upload(user: { id: string; role: string }, dto: UploadDto) {
    const productImage = dto.purpose === 'catalog';
    const banner = dto.purpose === 'banner';
    if (dto.purpose === 'digital' || ((productImage || banner) && user.role !== 'admin'))
      throw new ForbiddenException();
    if (!/^[A-Za-z0-9+/]+={0,2}$/.test(dto.data))
      throw new BadRequestException('Tệp không hợp lệ');
    const bytes = Buffer.from(dto.data, 'base64');
    const max = 5 * 1024 * 1024;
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
          : null;
    if (!mime || mime !== dto.mime)
      throw new BadRequestException('Định dạng tệp không hợp lệ');
    if (productImage || banner) {
      const optimized = await this.optimizeImage(bytes, productImage);
      if (optimized) return this.uploadOptimized(user.id, dto.purpose, optimized);
    }
    const bucket = dto.purpose === 'custom'
      ? 'lenlab-private'
      : 'lenlab-images';
    const extension: Record<string, string> = {
      'image/jpeg': 'jpg',
      'image/png': 'png',
      'image/webp': 'webp',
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

  private async optimizeImage(bytes: Buffer, productImage: boolean) {
    try {
      const image = sharp(bytes, { limitInputPixels: 40_000_000 });
      // Keep animated WebP uploads moving as before.
      const { pages } = await image.metadata();
      if (pages && pages > 1) return null;
      const main = await image
        .autoOrient()
        .resize({ width: 1600, height: 1600, fit: 'inside', withoutEnlargement: true })
        .webp({ quality: 84 })
        .toBuffer();
      const thumb = productImage
        ? await sharp(main)
            .resize({ width: 480, height: 480, fit: 'inside', withoutEnlargement: true })
            .webp({ quality: 78 })
            .toBuffer()
        : null;
      return { main, thumb };
    } catch {
      throw new BadRequestException('Không thể đọc ảnh hoặc ảnh có kích thước quá lớn');
    }
  }

  private async uploadOptimized(
    ownerId: string,
    purpose: string,
    { main, thumb }: { main: Buffer; thumb: Buffer | null },
  ) {
    const storage = this.db.client.storage.from('lenlab-images');
    const base = `${ownerId}/${purpose}/${randomUUID()}`;
    const path = thumb ? `${base}-detail.webp` : `${base}.webp`;
    const thumbPath = `${base}-thumb.webp`;
    const options = { contentType: 'image/webp', cacheControl: '31536000', upsert: false };
    if (thumb) {
      const { error } = await storage.upload(thumbPath, thumb, options);
      if (error) throw new ServiceUnavailableException('Không thể tải ảnh thu nhỏ lên');
    }
    const { error } = await storage.upload(path, main, options);
    if (error) {
      if (thumb) await storage.remove([thumbPath]);
      throw new ServiceUnavailableException('Không thể tải ảnh lên');
    }
    return { url: storage.getPublicUrl(path).data.publicUrl, path };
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
