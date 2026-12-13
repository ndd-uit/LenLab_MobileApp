import { BadRequestException } from '@nestjs/common';
import { readFile } from 'node:fs/promises';
import JSZip from 'jszip';
import { fromBuffer } from 'yauzl';
import type { SupabaseService } from '../supabase/supabase.service.js';
import { workbook, type Category } from './product-workbook.js';

const mb = 1024 * 1024;
const invalid = (reason: string) => new BadRequestException(reason);
type Picture = {
  id: string;
  url: string;
  is_primary: boolean;
  sort_order: number;
};
type CatalogItem = {
  name: string;
  product_images: Picture[];
  product_variants: unknown[];
};
type Photo = { name: string; data: string };
export function excelImages(products: CatalogItem[]) {
  return products.map((p) => ({
    ...p,
    product_images: p.product_images.map((i) => {
      if (/^https:\/\//i.test(i.url)) return i;
      // Local test URLs cannot be opened on a different computer.
      return { ...i, url: i.url.split(/[?#]/)[0].split('/').pop() || '' };
    }),
  }));
}

export async function archiveProducts(
  categories: Category[],
  products: CatalogItem[],
  db: SupabaseService,
) {
  const zip = new JSZip(),
    files = new Map<string, string>();
  let total = 0;
  if (!products.length) throw invalid('Kho chưa có sản phẩm để xuất.');
  if (
    products.reduce((n, p) => n + Math.max(1, p.product_variants.length), 0) >
    500
  )
    throw invalid('Tối đa 500 dòng cho một ZIP. Vui lòng xuất Excel riêng.');
  const portable = [];
  for (const p of products) {
    const images = [];
    for (const image of p.product_images) {
      const url = image.url;
      let name = files.get(url);
      if (!name) {
        let bytes: Buffer;
        try {
          bytes = /^[a-f0-9]{5}\.png$/i.test(url)
            ? await readFile(
                new URL('../../assets/catalog/' + url, import.meta.url),
              )
            : await db.catalogImageBytes(url);
        } catch {
          throw invalid(
            'Không lấy được ảnh của “' +
              p.name +
              '”. Hãy tải lại ảnh vào kho LENLAB rồi xuất ZIP.',
          );
        }
        total += bytes.length;
        if (bytes.length > 5 * mb || total > 20 * mb)
          throw invalid('Giới hạn ZIP là 5 MB mỗi ảnh và tổng 20 MB ảnh.');
        const type = bytes
          .subarray(0, 8)
          .equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))
          ? 'png'
          : bytes.subarray(0, 3).equals(Buffer.from([255, 216, 255]))
            ? 'jpg'
            : bytes.toString('ascii', 0, 4) === 'RIFF' &&
                bytes.toString('ascii', 8, 12) === 'WEBP'
              ? 'webp'
              : null;
        if (!type)
          throw invalid(
            'Định dạng ảnh của “' + p.name + '” không được hỗ trợ.',
          );
        name = 'anh-' + String(files.size + 1).padStart(4, '0') + '.' + type;
        files.set(url, name);
        zip.file('Anh/' + name, bytes);
      }
      images.push({ ...image, url: name });
    }
    portable.push({ ...p, product_images: images });
  }
  const sheet = Buffer.from(await workbook(categories, portable), 'base64');
  if (sheet.length > 2 * mb) throw invalid('Bảng Excel vượt quá 2 MB.');
  zip.file('LENLAB-san-pham.xlsx', sheet);
  const data = await zip.generateAsync({
    type: 'nodebuffer',
    compression: 'STORE',
  });
  if (data.length > 22 * mb || files.size > 1000)
    throw invalid('ZIP vượt giới hạn 22 MB hoặc 1.000 ảnh.');
  return { file: data.toString('base64') };
}

// Read in memory, one entry at a time. Never extract user paths to disk.
export function unpackProducts(encoded: string) {
  if (
    typeof encoded !== 'string' ||
    encoded.length > Math.ceil((22 * mb) / 3) * 4
  )
    throw invalid('ZIP tối đa 22 MB.');
  return new Promise<{ file: string; photos: Photo[] }>((resolve, reject) => {
    fromBuffer(
      Buffer.from(encoded, 'base64'),
      { lazyEntries: true, strictFileNames: true },
      (error, zip) => {
        if (error || !zip) return reject(invalid('Không đọc được ZIP.'));
        let file = '',
          total = 0;
        const photos: Photo[] = [],
          seen = new Set<string>();
        function stop(msg = 'ZIP không hợp lệ hoặc bị hỏng.') {
          zip.close();
          reject(invalid(msg));
        }
        zip
          .on('error', () => stop())
          .on('end', () => {
            if (!file) return reject(invalid('ZIP thiếu file .xlsx.'));
            resolve({ file, photos });
          })
          .on('entry', (entry) => {
            const path = entry.fileName;
            if (
              zip.entryCount > 1010 ||
              entry.isEncrypted() ||
              path.includes('\\')
            )
              return stop();
            if (path.endsWith('/')) return zip.readEntry();
            const name = path.split('/').at(-1)!.normalize('NFC');
            const sheet = /\.xlsx$/i.test(name);
            if (!sheet && !/\.(?:jpg|jpeg|png|webp)$/i.test(name))
              return stop(
                'ZIP chỉ chứa một file Excel và các ảnh JPG, PNG hoặc WebP.',
              );
            if ((sheet && file) || seen.has(name))
              return stop('ZIP có nhiều bảng Excel hoặc trùng tên ảnh.');
            seen.add(name);
            if (!sheet) total += entry.uncompressedSize;
            if (
              entry.uncompressedSize > (sheet ? 2 : 5) * mb ||
              total > 20 * mb
            )
              return stop('Excel tối đa 2 MB, mỗi ảnh 5 MB và tổng ảnh 20 MB.');
            zip.openReadStream(entry, (err, stream) => {
              if (err || !stream) return stop();
              let size = 0;
              const chunks: Buffer[] = [];
              stream
                .on('error', () => stop())
                .on('data', (chunk: Buffer) => {
                  size += chunk.length;
                  if (size > entry.uncompressedSize) {
                    stream.destroy();
                    stop();
                    return;
                  }
                  chunks.push(chunk);
                })
                .on('end', () => {
                  if (size !== entry.uncompressedSize) return stop();
                  const data = Buffer.concat(chunks).toString('base64');
                  if (sheet) file = data;
                  else photos.push({ name, data });
                  zip.readEntry();
                });
            });
          });
        zip.readEntry();
      },
    );
  });
}
