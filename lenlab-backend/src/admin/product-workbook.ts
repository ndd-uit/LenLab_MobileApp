import ExcelJS from 'exceljs';
import { fromBuffer } from 'yauzl';
import { BadRequestException } from '@nestjs/common';

const columns = [
  ['Mã SP', 20],
  ['Tên sản phẩm', 35],
  ['Danh mục', 26],
  ['Giá gốc', 16],
  ['Giá khuyến mãi', 20],
  ['Tồn kho', 14],
  ['Màu sắc', 18],
  ['Kích thước', 18],
  ['Ảnh phân loại', 34],
  ['Ảnh sản phẩm', 48],
  ['Mô tả', 48],
  ['Chi tiết', 38],
  ['Tên nhóm 1', 18],
  ['Tên nhóm 2', 18],
  ['Tên phân loại', 25],
  ['SKU', 30],
  ['Trạng thái', 20],
  ['Phân loại được phép bán', 30],
] as const;
export type SheetRow = { line: number; cells: string[]; errors: string[] };
export type Category = { id: string; name: string; status: string };
export async function workbook(categories: Category[], products?: any[]) {
  const book = new ExcelJS.Workbook();
  const sheet = book.addWorksheet('Sản phẩm', {
    views: [{ state: 'frozen', xSplit: 2, ySplit: 1 }],
  });
  const guide = book.addWorksheet('Hướng dẫn');
  const list = book.addWorksheet('Danh mục');
  const example = book.addWorksheet('Ví dụ');
  function header(s: ExcelJS.Worksheet, labels: string[], widths: number[]) {
    s.columns = labels.map((header, i) => ({ header, width: widths[i] }));
    s.getRow(1).height = 28;
    s.getRow(1).eachCell((cell) => {
      cell.font = { bold: true, color: { argb: 'FFFFFFFF' } };
      cell.fill = {
        type: 'pattern',
        pattern: 'solid',
        fgColor: { argb: 'FF74452E' },
      };
      cell.alignment = { vertical: 'middle', horizontal: 'center' };
    });
  }
  for (const s of [sheet, example]) {
    header(
      s,
      columns.map((c) => c[0]),
      columns.map((c) => c[1]),
    );
    for (const i of [1, 7, 8, 16]) s.getColumn(i).numFmt = '@';
    for (const i of [4, 5, 6]) s.getColumn(i).numFmt = '#,##0';
  }
  header(guide, ['LENLAB', 'Cách điền bảng Sản phẩm'], [25, 104]);
  guide.addRows([
    [
      'Bắt đầu',
      'Chỉ nhập sheet Sản phẩm, tối đa 500 dòng. Xem sheet Ví dụ. Giữ nguyên hàng tiêu đề.',
    ],
    [
      'Mỗi sản phẩm',
      'Mã SP mới, tên, danh mục đang hoạt động. Dùng lại mã SP cho từng phân loại, tối đa 100 dòng/mã.',
    ],
    [
      'Dòng tiếp theo',
      'Lặp mã SP, có thể bỏ trống tên, danh mục và thông tin chung nếu đã điền ở dòng đầu.',
    ],
    [
      'Giá và tồn kho',
      'Mỗi dòng cần giá gốc và tồn kho nguyên. Giá khuyến mãi nếu có phải dương và nhỏ hơn giá gốc.',
    ],
    [
      'Phân loại',
      'Điền màu, kích thước nếu có. Có thể đổi tên nhóm. Để trống cả hai cho sản phẩm đơn giản.',
    ],
    [
      'Ảnh sản phẩm',
      'Dán link HTTPS trực tiếp hoặc tên file JPG, PNG, WebP. Ngăn cách nhiều ảnh bằng |. Ảnh đầu làm bìa.',
    ],
    [
      'Ảnh phân loại',
      'Một link hoặc tên file mỗi dòng. Chọn thêm ảnh từ máy khi nhập. Không dán ảnh nổi vào Excel.',
    ],
    [
      'Kiểm tra',
      'Không dùng công thức. Sản phẩm trùng mã hoặc tên sẽ bị chặn. Nếu có lỗi, cả file chưa được nhập.',
    ],
    [
      'Chỉ để tra cứu',
      'SKU và trạng thái chỉ để đối chiếu. Cột cuối cho phép bán từng phân loại khi sản phẩm hiển thị.',
    ],
    [
      'Nhập ZIP',
      'Chọn nguyên file ZIP trong Admin hoặc giải nén và chọn Excel kèm ảnh trong thư mục Anh.',
    ],
    [
      'Tên sản phẩm',
      'Viết hoa đầu tên và tên riêng. Ví dụ: Áo khoác len vặn thừng.',
    ],
    [
      'Sau khi nhập',
      'SKU tự sinh. Sản phẩm luôn ẩn. Kiểm tra ảnh và giá rồi mới bật hiển thị trong Admin.',
    ],
  ]);
  header(list, ['Danh mục đang hoạt động'], [42]);
  const names = categories
    .filter((c) => c.status === 'active')
    .map((c) => c.name)
    .sort();
  list.addRows(names.map((n) => [n]));
  example.addRows([
    [
      'AO001',
      'Áo len cổ tròn',
      names.find((name) => name === 'Thời trang') ?? names[0] ?? 'Thời trang',
      350000,
      299000,
      15,
      'Trắng',
      'M',
      'trang.jpg',
      'bia.jpg | sau.jpg',
      'Áo len mềm',
      'Giặt tay',
    ],
    ['AO001', '', '', 350000, 299000, 10, 'Trắng', 'L', 'trang.jpg'],
    ['AO001', '', '', 350000, null, 20, 'Đen', 'M', 'den.jpg'],
    [
      'MU002',
      'Mũ len',
      names.find((name) => name === 'Thời trang') ?? names[0] ?? 'Thời trang',
      120000,
      null,
      12,
    ],
  ]);
  for (const p of products ?? []) {
    const images = [...p.product_images].sort(
      (a, b) =>
        Number(b.is_primary) - Number(a.is_primary) ||
        a.sort_order - b.sort_order,
    );
    const gallery = images.map((i) => i.url).join(' | ');
    for (const v of p.product_variants.length ? p.product_variants : [null]) {
      const price = v?.price ?? p.price;
      const old = v ? v.old_price : p.old_price;
      const row = [
        p.import_code || p.id,
        p.name,
        p.categories?.name ?? '',
        old ?? price,
        old ? price : null,
        v?.stock ?? 0,
        v?.color,
        v?.size,
        images.find((i) => i.id === v?.image_id)?.url,
        gallery,
        p.description,
        p.detail,
        p.option_label_1,
        p.option_label_2,
        v?.name,
        v?.sku,
        (
          {
            active: 'Đang hiển thị',
            hidden: 'Đang ẩn',
            deleted: 'Đã xóa',
          } as Record<string, string>
        )[p.status] ?? 'Chưa xác định',
        v ? (v.is_sellable ? 'Có' : 'Không') : '',
      ];
      if (
        row.some((value) => typeof value === 'string' && value.length > 32767)
      )
        throw new BadRequestException(
          'Ô dữ liệu vượt giới hạn Excel: ' + p.name,
        );
      sheet.addRow(row);
    }
  }
  if (names.length) {
    book.definedNames.add(
      "'Danh mục'!$A$2:$A$" + (names.length + 1),
      'DanhMucLenLab',
    );
    for (let i = 2; i <= 501; i++)
      sheet.getCell('C' + i).dataValidation = {
        type: 'list',
        allowBlank: true,
        formulae: ['DanhMucLenLab'],
      };
  }
  sheet.autoFilter = 'A1:R' + Math.max(1, sheet.actualRowCount);
  return Buffer.from(await book.xlsx.writeBuffer()).toString('base64');
}

// Cap the archive before ExcelJS materializes workbook XML in memory.
function inspectZip(bytes: Buffer) {
  return new Promise<void>((resolve, reject) =>
    fromBuffer(bytes, { lazyEntries: true }, (error, zip) => {
      if (error || !zip) return reject(error);
      let total = 0;
      zip
        .on('error', reject)
        .on('end', resolve)
        .on('entry', (entry) => {
          total += entry.uncompressedSize;
          if (
            zip.entryCount > 200 ||
            total > 12 * 1024 * 1024 ||
            entry.isEncrypted() ||
            /^xl\/(media|richData|embeddings)\//i.test(entry.fileName)
          ) {
            zip.close();
            reject(
              new BadRequestException(
                'File quá lớn hoặc có ảnh nhúng. Hãy dùng link HTTPS hoặc tên tệp ảnh.',
              ),
            );
          } else zip.readEntry();
        });
      zip.readEntry();
    }),
  );
}
export async function parseWorkbook(data: unknown): Promise<SheetRow[]> {
  if (typeof data !== 'string' || !data.length || data.length > 2800000)
    throw new BadRequestException('Chọn tệp .xlsx tối đa 2 MB.');
  const bytes = Buffer.from(data, 'base64');
  const book = new ExcelJS.Workbook();
  try {
    await inspectZip(bytes);
    await book.xlsx.load(bytes as unknown as ExcelJS.Buffer);
  } catch (e) {
    if (e instanceof BadRequestException) throw e;
    throw new BadRequestException(
      'Không đọc được file Excel. Hãy dùng file mẫu .xlsx.',
    );
  }
  const sheet = book.getWorksheet('Sản phẩm');
  if (
    !sheet ||
    columns.some(([title], i) => {
      const header = sheet.getCell(1, i + 1).text.trim();
      return header !== title && !(i === 17 && header === 'Đang bán');
    })
  )
    throw new BadRequestException(
      'Sai sheet Sản phẩm hoặc tiêu đề cột. Hãy tải lại file mẫu.',
    );
  if (sheet.rowCount > 501)
    throw new BadRequestException('Mỗi lần nhập tối đa 500 dòng dữ liệu.');
  const rows: SheetRow[] = [];
  sheet.eachRow((row, line) => {
    if (line === 1) return;
    const errors: string[] = [];
    const cells = columns.map(([title], i) => {
      const cell = row.getCell(i + 1);
      if (cell.type === ExcelJS.ValueType.Hyperlink && (i === 8 || i === 9))
        return cell.hyperlink.trim();
      if (
        ![
          ExcelJS.ValueType.Null,
          ExcelJS.ValueType.Number,
          ExcelJS.ValueType.String,
          ExcelJS.ValueType.RichText,
        ].includes(cell.type)
      )
        errors.push(
          title + ': chỉ nhập giá trị, không dùng công thức hoặc ngày.',
        );
      return cell.text.trim().normalize('NFC');
    });
    if (
      row.actualCellCount > 0 &&
      row.cellCount > columns.length &&
      row.values &&
      Object.keys(row.values).some((k) => Number(k) > columns.length)
    )
      errors.push('Thừa cột ngoài mẫu.');
    if (cells.some(Boolean) || errors.length)
      rows.push({ line, cells, errors });
  });
  if (!rows.length)
    throw new BadRequestException('Sheet Sản phẩm chưa có dữ liệu.');
  return rows;
}
