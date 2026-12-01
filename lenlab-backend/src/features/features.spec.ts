import {
  BadRequestException,
  ForbiddenException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { describe, expect, it, vi } from 'vitest';
import {
  AdminCatalogService,
  catalogResources,
} from '../admin/catalog.service.js';
import { MediaService } from './media.service.js';
import { DigitalLibraryService } from './digital.controller.js';
import { CredentialsService } from '../auth/credentials.service.js';
import { AddressesService } from '../addresses/addresses.service.js';

describe('feature ownership and validation', () => {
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
      phone: '0901234567',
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
  });
});
