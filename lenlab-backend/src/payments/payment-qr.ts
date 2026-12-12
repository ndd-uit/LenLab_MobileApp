import { ServiceUnavailableException } from '@nestjs/common';

// The caller supplies only a server-generated VietQR URL, never a client URL.
export async function fetchPaymentQr(url: string) {
  const maxBytes = 5 * 1024 * 1024;
  try {
    const response = await fetch(url, {
      signal: AbortSignal.timeout(20_000),
      redirect: 'error',
    });
    if (!response.ok || !response.body || Number(response.headers.get('content-length')) > maxBytes) {
      await response.body?.cancel();
      throw new Error('Invalid QR response');
    }
    const reader = response.body.getReader();
    const chunks: Uint8Array[] = [];
    let length = 0;
    try {
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        length += value.byteLength;
        if (length > maxBytes) throw new Error('QR image too large');
        chunks.push(value);
      }
    } finally {
      await reader.cancel();
      reader.releaseLock();
    }
    const bytes = Buffer.concat(chunks);
    const png = bytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]));
    const jpeg = bytes.length >= 3 && bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255;
    if (!png && !jpeg) throw new Error('Not a QR image');
    return { data: bytes.toString('base64'), mime: png ? 'image/png' : 'image/jpeg' };
  } catch {
    throw new ServiceUnavailableException('Không tải được ảnh QR. Vui lòng thử lại.');
  }
}
