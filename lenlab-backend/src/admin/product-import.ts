import type { Category, SheetRow } from './product-workbook.js';
type Existing = {
  id: string;
  name: string;
  slug?: string;
  import_code?: string;
};
type Variant = {
  name: string;
  price: number;
  old_price: number | null;
  stock: number;
  color: string;
  size: string;
  image: string;
  is_sellable: boolean;
};
type Product = {
  code: string;
  name: string;
  category_id: string;
  category: string;
  description: string;
  detail: string;
  label1: string;
  label2: string;
  images: string[];
  variants: Variant[];
};
const key = (s: string) =>
  s.normalize('NFC').trim().replace(/\s+/g, ' ').toLowerCase();
export function validateImport(
  rows: SheetRow[],
  categories: Category[],
  existing: Existing[],
  files: Set<string>,
) {
  const codes = new Set(
    existing.flatMap((p) =>
      [p.id, p.slug, p.import_code].filter(Boolean).map((x) => key(x!)),
    ),
  );
  const names = new Set(existing.map((p) => key(p.name)));
  const products = new Map<string, Product>();
  const needed = new Set<string>();
  const preview = rows.map(({ line, cells, errors }) => {
    const [
      code,
      name,
      category,
      base,
      promo,
      qty,
      color,
      size,
      image,
      photos,
      description,
      detail,
      label1,
      label2,
      customName,
      ,
      ,
      sellable,
    ] = cells;
    if (!/^[a-zA-Z0-9_-]{1,64}$/.test(code))
      errors.push('Mã SP cần 1–64 chữ không dấu, số, - hoặc _.');
    if (codes.has(key(code))) errors.push('Mã SP đã tồn tại.');
    if (sellable && !['có', 'không'].includes(key(sellable)))
      errors.push('Phân loại được phép bán phải là Có hoặc Không.');
    const matches = categories.filter(
      (c) => c.status === 'active' && key(c.name) === key(category),
    );
    let p = products.get(key(code));
    if (!p) {
      if (!name || name.length > 255)
        errors.push('Tên sản phẩm bắt buộc, tối đa 255 ký tự.');
      if (names.has(key(name)))
        errors.push('Tên sản phẩm đã tồn tại hoặc trùng mã khác.');
      names.add(key(name));
      if (matches.length !== 1)
        errors.push('Chọn đúng một danh mục đang hoạt động.');
      p = {
        code,
        name,
        category_id: matches[0]?.id ?? '',
        category: matches[0]?.name ?? category,
        description,
        detail,
        label1: label1 || 'Màu sắc',
        label2: label2 || 'Kích thước',
        images: [],
        variants: [],
      };
      if (
        p.label1.length > 32 ||
        p.label2.length > 32 ||
        key(p.label1) === key(p.label2)
      )
        errors.push('Tên hai nhóm phải khác nhau và tối đa 32 ký tự.');
      products.set(key(code), p);
    } else if (
      (name && key(name) !== key(p.name)) ||
      (category && key(category) !== key(p.category)) ||
      (description && description !== p.description) ||
      (detail && detail !== p.detail) ||
      (label1 && label1 !== p.label1) ||
      (label2 && label2 !== p.label2)
    )
      errors.push('Thông tin chung khác dòng đầu cùng mã SP.');
    const number = (s: string, max: number, min = 0) =>
      /^\d+$/.test(s) && Number(s) >= min && Number(s) <= max;
    if (!number(base, 9999999999, 1))
      errors.push('Giá gốc phải là số nguyên dương, tối đa 10 chữ số.');
    if (promo && !number(promo, Number(base) - 1, 1))
      errors.push('Giá khuyến mãi phải dương, nguyên và nhỏ hơn giá gốc.');
    if (!number(qty, 2147483647))
      errors.push('Tồn kho phải là số nguyên không âm.');
    const variantName =
      customName || [color, size].filter(Boolean).join(' · ') || 'Tiêu chuẩn';
    if (variantName.length > 255 || color.length > 100 || size.length > 100)
      errors.push('Tên phân loại, màu hoặc kích thước quá dài.');
    if (
      p.variants.some(
        (v) =>
          key(v.name) === key(variantName) ||
          (key(v.color) === key(color) && key(v.size) === key(size)),
      )
    )
      errors.push('Trùng tên hoặc tổ hợp màu và kích thước.');
    if (p.variants.some((v) => !!v.color !== !!color || !!v.size !== !!size))
      errors.push('Điền nhất quán các nhóm phân loại của cùng mã SP.');
    if (p.variants.length >= 100) errors.push('Tối đa 100 phân loại/mã.');
    for (const src of [
      ...photos.split(/[|\n]/).map((s) => s.trim()),
      image,
    ].filter(Boolean)) {
      if (/^[^/\\:|]+\.(jpe?g|png|webp)$/i.test(src)) {
        needed.add(src);
        if (!files.has(src)) errors.push('Thiếu tệp ảnh ' + src);
      } else {
        try {
          const u = new URL(src);
          if (
            u.protocol !== 'https:' ||
            u.username ||
            u.password ||
            src.length > 2000 ||
            /[\s|]/.test(src)
          )
            throw Error();
        } catch {
          errors.push('Ảnh cần link HTTPS hoặc tên file JPG, PNG, WebP.');
        }
      }
      if (!p.images.includes(src)) p.images.push(src);
    }
    if (p.images.length > 100) errors.push('Tối đa 100 ảnh/mã.');
    p.variants.push({
      name: variantName,
      color,
      size,
      stock: Number(qty),
      price: Number(promo || base),
      old_price: promo ? Number(base) : null,
      image,
      is_sellable: key(sellable) !== 'không',
    });
    return {
      line,
      code,
      name: p.name,
      category: p.category,
      variant: variantName,
      base,
      promo,
      qty,
      errors,
      images: p.images.length,
    };
  });
  for (const r of preview) r.images = products.get(key(r.code))!.images.length;
  return { products: [...products.values()], preview, needed: [...needed] };
}
