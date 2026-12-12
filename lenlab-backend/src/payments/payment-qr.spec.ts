import { afterEach, describe, expect, it, vi } from 'vitest';
import { fetchPaymentQr } from './payment-qr.js';
import { PaymentsService } from './payments.service.js';

const png = new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10]);
afterEach(() => vi.unstubAllGlobals());

describe('payment QR download', () => {
  it('returns verified image bytes and limits upstream time and redirects', async () => {
    const upstream = vi.fn().mockResolvedValue(new Response(png));
    vi.stubGlobal('fetch', upstream);
    await expect(fetchPaymentQr('https://vietqr.app/img')).resolves.toEqual({
      data: Buffer.from(png).toString('base64'), mime: 'image/png',
    });
    expect(upstream).toHaveBeenCalledWith('https://vietqr.app/img', expect.objectContaining({
      redirect: 'error', signal: expect.any(AbortSignal),
    }));
  });

  it.each([
    () => new Response('<html>upstream error</html>'),
    () => new Response(png, { status: 503 }),
    () => new Response(png, { headers: { 'content-length': '6000000' } }),
    () => new Response(new Uint8Array(5 * 1024 * 1024 + 1)),
  ])('rejects error pages, failures and oversized responses', async makeResponse => {
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(makeResponse()));
    await expect(fetchPaymentQr('https://vietqr.app/img')).rejects.toThrow('Không tải được ảnh QR');
  });

  it.each([
    null,
    { status: 'cancelled', payment_status: 'pending', payment_method: 'bankTransfer' },
    { status: 'pending', payment_status: 'confirmed', payment_method: 'bankTransfer' },
    { status: 'pending', payment_status: 'pending', payment_method: 'cod' },
    { status: 'pending', payment_status: 'pending', payment_method: 'bankTransfer', payment_expires_at: '2020-01-01T00:00:00Z' },
  ])('never downloads for a missing, foreign or ineligible order', async order => {
    const eq = vi.fn().mockReturnThis();
    const table = { select: vi.fn().mockReturnThis(), eq, maybeSingle: vi.fn().mockResolvedValue({ data: order, error: null }) };
    eq.mockReturnValue(table);
    const fetch = vi.fn();
    vi.stubGlobal('fetch', fetch);
    const service = new PaymentsService({ client: { from: () => table } } as any, {} as any, { enabled: false } as any, {} as any, {} as any);
    await expect(service.downloadBankTransferQr('WOOL-private', 'owner')).rejects.toThrow();
    expect(eq).toHaveBeenCalledWith('user_id', 'owner');
    expect(fetch).not.toHaveBeenCalled();
  });
});
