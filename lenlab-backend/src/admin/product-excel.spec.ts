import { describe, expect, it, vi } from 'vitest';
import {
  archiveProducts,
  unpackProducts,
  excelImages,
} from './product-archive.js';
import JSZip from 'jszip';
import ExcelJS from 'exceljs';
import { ProductExcelController } from './product-excel.controller.js';
import { workbook, parseWorkbook } from './product-workbook.js';
import { validateImport } from './product-import.js';
const categories = [{ name: 'Thời trang', id: 'cat', status: 'active' }];
const actor = { id: 'staff', role: 'admin' };
const old = { id: 'old', name: 'Áo cũ', import_code: 'LEN1', slug: 'ao-cu' };
const shirt = [
  'AO01',
  'Áo len',
  'Thời trang',
  50000,
  5000,
  3,
  'Đỏ',
  'M',
  'do.jpg',
  'https://shop.test/a.jpg | do.jpg',
  'Mềm',
  'Đan tay',
];
async function file(rows: unknown[][]) {
  const b = new ExcelJS.Workbook();
  const bytes = Buffer.from(await workbook(categories), 'base64');
  await b.xlsx.load(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
  const s = b.worksheets[0];
  rows.forEach((r, i) => {
    s.getRow(i + 2).values = r as any[];
  });
  return Buffer.from(await b.xlsx.writeBuffer()).toString('base64');
}
function setup() {
  const rpc = vi.fn().mockResolvedValue({ data: 1 });
  const upload = vi.fn().mockResolvedValue({
    url: 'https://shop.test/upload.webp',
    path: 'new-detail.webp',
  });
  const remove = vi.fn();
  const from = (t: string) => ({
    select() {
      return this;
    },
    order() {
      return this;
    },
    range() {
      return { data: t === 'categories' ? categories : [old] };
    },
  });
  const controller = new ProductExcelController(
    { client: { from, rpc, storage: { from: () => ({ remove }) } } } as any,
    { upload } as any,
  );
  return { controller, upload, rpc, remove };
}
describe('product Excel', () => {
  it('never imports example rows from a blank template or a damaged workbook', async () => {
    await expect(parseWorkbook(await workbook(categories))).rejects.toThrow(
      'chưa có dữ liệu',
    );
    await expect(parseWorkbook('YWJj')).rejects.toThrow('Không đọc');
  });
  it('previews without writes and groups variant prices, images and descriptions on confirm', async () => {
    const { controller, upload, rpc } = setup();
    const input = {
      file: await file([
        shirt,
        ['AO01', '', '', 60000, null, 0, 'Đỏ', 'L', 'do.jpg'],
      ]),
      photos: [{ name: 'do.jpg', data: 'abcd' }],
    };
    const preview = await controller.preview(input);
    expect(preview.count).toBe(1);
    expect(preview.rows.map((r) => r.errors)).toEqual([[], []]);
    expect(upload).not.toHaveBeenCalled();
    expect(rpc).not.toHaveBeenCalled();
    await expect(
      controller.importNew({ ...input, digest: 'wrong' }, actor),
    ).rejects.toThrow();
    expect(upload).not.toHaveBeenCalled();
    await controller.importNew({ ...input, digest: preview.digest }, actor);
    expect(upload).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc.mock.calls[0][1].p_products[0]).toMatchObject({
      description: 'Mềm',
      detail: 'Đan tay',
      images: ['https://shop.test/a.jpg', 'https://shop.test/upload.webp'],
      variants: [
        {
          price: 5000,
          old_price: 50000,
          name: 'Đỏ · M',
          image: 'https://shop.test/upload.webp',
        },
        { price: 60000, old_price: null, stock: 0, name: 'Đỏ · L' },
      ],
    });
  });
  it('rejects errors by Excel line including formulas, duplicates and missing images', async () => {
    const { controller, upload, rpc } = setup();
    const input = {
      file: await file([
        shirt,
        ['AO01', '', '', 500, 500, -2, 'đỏ', 'M'],
        [],
        ['len1', 'Áo cũ', 'Sai', { formula: '1+1', result: 2 }, null, 0],
      ]),
    };
    const { rows, digest } = await controller.preview(input);
    expect(rows.map((r) => r.line)).toEqual([2, 3, 5]);
    expect(rows[0].errors.join()).toContain('Thiếu tệp');
    expect(rows[1].errors.join()).toMatch(/Giá khuyến mãi.*Tồn kho.*Trùng/);
    expect(rows[2].errors.join()).toMatch(
      /công thức.*Mã SP.*Tên sản phẩm.*danh mục/,
    );
    await expect(
      controller.importNew({ ...input, digest }, actor),
    ).rejects.toThrow();
    expect(upload).not.toHaveBeenCalled();
    expect(rpc).not.toHaveBeenCalled();
  });
  it('removes only the new uploads after confirmed SQL rollback', async () => {
    const { controller, rpc, remove } = setup();
    rpc.mockResolvedValue({ error: { code: '23505' } });
    const input = {
      file: await file([shirt]),
      photos: [{ name: 'do.jpg', data: 'abcd' }],
    };
    const { digest } = await controller.preview(input);
    await expect(
      controller.importNew({ ...input, digest }, actor),
    ).rejects.toThrow('Trùng');
    expect(remove).toHaveBeenCalledWith(['new-detail.webp', 'new-thumb.webp']);
  });
  it('exports prices, original SKU, status, image and Vietnamese text as values', async () => {
    const data = await workbook(categories, [
      {
        ...old,
        categories: categories[0],
        status: 'hidden',
        description: '=1+1',
        product_images: [{ id: 'i', url: 'https://img.test/1' }],
        product_variants: [
          {
            id: 'v',
            name: 'Đỏ',
            price: 5000,
            old_price: 50000,
            stock: 3,
            color: 'Đỏ',
            sku: 'LEN-001',
            image_id: 'i',
            is_sellable: true,
          },
        ],
      },
    ]);
    const [r] = await parseWorkbook(data);
    expect(r.errors).toEqual([]);
    expect(r.cells.slice(0, 11)).toEqual([
      'LEN1',
      'Áo cũ',
      'Thời trang',
      '50000',
      '5000',
      '3',
      'Đỏ',
      '',
      'https://img.test/1',
      'https://img.test/1',
      '=1+1',
    ]);
    expect(r.cells.slice(15)).toEqual(['LEN-001', 'Đang ẩn', 'Có']);
    expect(
      validateImport([r], categories, [old], new Set()).preview[0].errors
        .length,
    ).toBeGreaterThan(0);
  });
});
describe('catalog archives', () => {
  it('keeps public URLs, replaces local links with filenames, includes legacy images and deduplicates shared pictures', async () => {
    const image = {
      id: 'a',
      url: 'http://127.0.0.1:3193/images/a.png',
      sort_order: 0,
      is_primary: true,
    };
    const photo = { ...image, id: 'b', url: '0c261.png', is_primary: false };
    const local = {
      name: 'Mũ len',
      id: 'MU',
      status: 'active',
      categories: categories[0],
      product_images: [photo, image],
      product_variants: [
        {
          name: 'Đỏ',
          sku: 'OLD-001',
          price: 200,
          stock: 2,
          is_sellable: false,
          image_id: 'a',
          color: 'Đỏ',
        },
      ],
    };
    const db = {
      catalogImageBytes: vi
        .fn()
        .mockResolvedValue(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10])),
    };
    expect(excelImages([local])[0].product_images[1].url).toEqual('a.png');
    const { file } = await archiveProducts(
      categories,
      [local, { ...local, id: 'MU2', name: 'Mũ len mỏng' }],
      db as any,
    );
    expect(db.catalogImageBytes).toHaveBeenCalledTimes(1);
    const unpacked = await unpackProducts(file);
    expect(unpacked.photos).toHaveLength(2);
    const [line] = await parseWorkbook(unpacked.file);
    expect(line.cells[8]).toEqual(line.cells[9].split(' | ')[0]);
    expect(line.cells.slice(16)).toEqual(['Đang hiển thị', 'Không']);
    const { controller, rpc } = setup();
    const input = { file, archive: true };
    const preview = await controller.preview(input);
    expect(preview.rows.flatMap((r) => r.errors)).toEqual([]);
    await controller.importNew({ ...input, digest: preview.digest }, actor);
    const v = rpc.mock.calls[0][1].p_products[0].variants[0];
    expect(v.is_sellable).toBe(false);
    expect(v.sku).toBeUndefined();
  });
  it('rejects missing workbooks, duplicate images and oversized files', async () => {
    for (const zip of [
      new JSZip().file('Anh/file.png', 'data'),
      new JSZip().file('a.png', 'x').file('Anh/a.png', 'y'),
      new JSZip().file('x.xlsx', Buffer.alloc(2097153)),
    ]) {
      await expect(
        unpackProducts(
          await zip.generateAsync({ type: 'base64', compression: 'DEFLATE' }),
        ),
      ).rejects.toThrow();
    }
  });
});
