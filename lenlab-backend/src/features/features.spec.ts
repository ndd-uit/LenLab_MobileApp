import {
  BadRequestException,
  ForbiddenException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { describe, expect, it, vi } from 'vitest';
import sharp from 'sharp';
import {
  AdminCatalogService,
  catalogResources,
} from '../admin/catalog.service.js';
import { MediaService } from './media.service.js';
import { DigitalLibraryService } from './digital.controller.js';
import { CredentialsService } from '../auth/credentials.service.js';
import { AddressesService } from '../addresses/addresses.service.js';
import { ConfigService } from '@nestjs/config';
import { SupabaseService } from '../supabase/supabase.service.js';
import { ContentService } from './content.service.js';

describe('feature ownership and validation', () => {
  it('stores appropriately sized WebP files for catalog photos and banners', async () => {
    const upload = vi.fn().mockResolvedValue({ error: null });
    const getPublicUrl = (path: string) => ({ data: { publicUrl: `https://example.test/${path}` } });
    const from = vi.fn().mockReturnValue({ upload, getPublicUrl });
    const service = new MediaService({ client: { storage: { from } } } as any);
    const photo = await sharp({
      create: { width: 1200, height: 2400, channels: 4, background: '#b08c65a0' },
    }).png().toBuffer();
    const payload = { mime: 'image/png', name: 'photo.png', data: photo.toString('base64') };
    const admin = { id: 'owner', role: 'admin' };

    const product = await service.upload(admin, { ...payload, purpose: 'catalog' });
    expect(product.path).toMatch(/^owner\/catalog\/.+-detail\.webp$/);
    expect(product.url).toBe(getPublicUrl(product.path).data.publicUrl);
    expect(upload.mock.calls[0][0]).toBe(product.path.replace('-detail', '-thumb'));
    expect(await sharp(upload.mock.calls[0][1]).metadata()).toMatchObject({
      format: 'webp', width: 240, height: 480, hasAlpha: true,
    });
    expect(await sharp(upload.mock.calls[1][1]).metadata()).toMatchObject({
      format: 'webp', width: 800, height: 1600,
    });
    expect(upload.mock.calls[0][1].length).toBeLessThan(photo.length);
    expect(upload.mock.calls[1][2]).toMatchObject({
      contentType: 'image/webp', cacheControl: '31536000', upsert: false,
    });

    upload.mockClear();
    const banner = await service.upload(admin, { ...payload, purpose: 'banner' });
    expect(banner.path).toMatch(/^owner\/banner\/.+\.webp$/);
    expect(upload).toHaveBeenCalledTimes(1);
    expect(from).toHaveBeenCalledWith('lenlab-images');
    await expect(service.upload({ id: 'customer', role: 'customer' }, {
      ...payload, purpose: 'banner',
    })).rejects.toThrow(ForbiddenException);
  });

  it('validates banner destinations and accepts uploads from the configured local Storage', () => {
    const db = new SupabaseService(new ConfigService({ SUPABASE_URL: 'http://127.0.0.1:54321' }));
    const catalog = new AdminCatalogService(db, {} as any);
    const image = 'http://127.0.0.1:54321/storage/v1/object/public/lenlab-images/banner.png';
    const banner = { title: 'Banner', image, link: '/products', is_active: true, sort_order: 0 };
    expect(catalog.validate(catalogResources.banners, banner, true)).toEqual(banner);
    expect(() => catalog.validate(catalogResources.banners, { ...banner, link: '/blogs' }, true))
      .toThrow(BadRequestException);
    expect(() => catalog.validate(catalogResources.banners, { ...banner, image: image.replace('54321', '12345') }, true))
      .toThrow(BadRequestException);
  });

  it('publishes only active banners in a stable order', async () => {
    const rows = [{ id: 'banner', title: 'Banner', image: 'https://example.test/banner.png' }];
    const request = {
      select: vi.fn().mockReturnThis(),
      eq: vi.fn().mockReturnThis(),
      order: vi.fn(),
    };
    request.order.mockReturnValueOnce(request).mockResolvedValueOnce({ data: rows, error: null });
    const from = vi.fn().mockReturnValue(request);
    const content = new ContentService({ client: { from } } as any);
    await expect(content.banners()).resolves.toEqual(rows);
    expect(from).toHaveBeenCalledWith('banners');
    expect(request.eq).toHaveBeenCalledWith('is_active', true);
    expect(request.order.mock.calls).toEqual([['sort_order'], ['id']]);
  });
  it('does not permit arbitrary columns or invalid voucher values', () => {
    const service = new AdminCatalogService({} as any, {} as any);
    expect(() =>
      service.validate(
        catalogResources.products,
        { payment_status: 'paid' },
        false,
      ),
    ).toThrow(BadRequestException);
    expect(() =>
      service.validate(catalogResources.variants, { stock: -1 }, false),
    ).toThrow(BadRequestException);
    expect(() =>
      service.validate(catalogResources.categories, { name: 123 }, true),
    ).toThrow(BadRequestException);
    expect(() =>
      service.validate(
        catalogResources.vouchers,
        { discount_type: 'unknown' },
        false,
      ),
    ).toThrow(BadRequestException);
  });
  it('rejects customer digital uploads and forged image content', async () => {
    const service = new MediaService({} as any);
    await expect(
      service.upload(
        { id: 'u1', role: 'customer' },
        {
          purpose: 'digital',
          mime: 'application/pdf',
          name: 'a.pdf',
          data: Buffer.from('%PDF-test').toString('base64'),
        },
      ),
    ).rejects.toThrow(ForbiddenException);
    await expect(
      service.upload(
        { id: 'u1', role: 'customer' },
        {
          purpose: 'avatar',
          mime: 'image/png',
          name: 'a.png',
          data: Buffer.from('<script>bad</script>').toString('base64'),
        },
      ),
    ).rejects.toThrow(BadRequestException);
  });
  it('does not grant a file outside the purchased library', async () => {
    const service = new DigitalLibraryService({} as any);
    vi.spyOn(service, 'library').mockResolvedValue([]);
    await expect(service.grant('other-user', 'file-1')).rejects.toThrow(
      ForbiddenException,
    );
  });
  it('consumes a download grant atomically before reading storage', async () => {
    const query: any = {
      update: vi.fn().mockReturnThis(),
      eq: vi.fn().mockReturnThis(),
      is: vi.fn().mockReturnThis(),
      gt: vi.fn().mockReturnThis(),
      select: vi.fn().mockReturnThis(),
      maybeSingle: vi.fn().mockResolvedValue({ data: null, error: null }),
    };
    const service = new DigitalLibraryService({
      client: { from: () => query },
    } as any);
    await expect(service.download('a'.repeat(64))).rejects.toThrow(
      ForbiddenException,
    );
    expect(query.is).toHaveBeenCalledWith('used_at', null);
    expect(query.update).toHaveBeenCalledOnce();
  });
  it('does not pretend to send password recovery email when unconfigured', async () => {
    const service = new CredentialsService(
      {} as any,
      { get: () => undefined } as any,
    );
    await expect(service.forgot('test@example.com')).rejects.toThrow(
      ServiceUnavailableException,
    );
  });
  it('saves an address with ownership and default change in one transaction', async () => {
    const rpc = vi.fn().mockResolvedValue({ data: { id: 'a1' }, error: null });
    const service = new AddressesService(
      { client: { rpc } } as any,
      { enabled: false } as any,
      {} as any,
    );
    const dto = {
      name: 'Test',
      phone: '0000000000',
      city: 'City',
      district: 'District',
      ward: 'Ward',
      street: 'Street',
      isDefault: true,
    };
    expect(await service.update('u1', 'a1', dto)).toEqual({ id: 'a1' });
    expect(rpc).toHaveBeenCalledWith('save_customer_address', {
      p_user: 'u1',
      p_id: 'a1',
      p_data: dto,
    });
    const { district: _legacyDistrict, ...twoTier } = dto;
    expect(await service.create('u1', twoTier)).toEqual({ id: 'a1' });
    expect(rpc).toHaveBeenLastCalledWith('save_customer_address', {
      p_user: 'u1',
      p_id: null,
      p_data: { ...twoTier, district: '' },
    });
  });
});
