import 'package:flutter/material.dart';

import '../../../app/admin_scope.dart';
import '../data/admin_products_source.dart';
import 'widgets/product_styles.dart';

Future<void> editAdminProduct(
  BuildContext context,
  AdminProductsSource source, {
  AdminProduct? product,
}) async {
  if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) return;
  if (source is! AdminProductsCommands) return;
  final session = AdminScope.of(context),
      generation = AdminScope.of(context).generation;
  if (!session.signedIn || session.busy) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProductEditor(
      source: source as AdminProductsCommands,
      product: product,
      canSave: () =>
          session.signedIn && !session.busy && session.generation == generation,
    ),
  );
}

class _ProductEditor extends StatefulWidget {
  const _ProductEditor({
    required this.source,
    required this.canSave,
    this.product,
  });
  final AdminProductsCommands source;
  final AdminProduct? product;
  final bool Function() canSave;
  @override
  State<_ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<_ProductEditor> {
  final form = GlobalKey<FormState>();
  late final sku = TextEditingController(text: widget.product?.sku);
  late final name = TextEditingController(text: widget.product?.name);
  late final variant = TextEditingController(text: widget.product?.variant);
  late final price = TextEditingController(
    text: widget.product?.price.toString(),
  );
  late final stock = TextEditingController(
    text: widget.product?.stock.toString(),
  );
  late ProductCategory category =
      widget.product?.category ?? ProductCategory.toys;
  late bool visible = widget.product?.visible ?? false;
  late final revision = widget.source.revision;
  String? error;
  @override
  void dispose() {
    for (final c in [sku, name, variant, price, stock]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget field(
    String key,
    String label,
    TextEditingController c, {
    bool number = false,
    bool optional = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      key: ValueKey('product-$key'),
      controller: c,
      readOnly: key == 'sku' && widget.product != null,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      keyboardType: number ? TextInputType.number : TextInputType.text,
      validator: (v) {
        if (optional) return null;
        if (v == null || v.trim().isEmpty) return 'Trường bắt buộc';
        if (number &&
            (!RegExp(r'^\d+$').hasMatch(v) ||
                int.tryParse(v) == null ||
                (key == 'price' && int.parse(v) <= 0))) {
          return 'Nhập số nguyên ${key == 'price' ? 'dương' : 'không âm'}';
        }
        return null;
      },
    ),
  );
  void save() {
    if (!mounted) return;
    if (!widget.canSave()) {
      setState(
        () => error = 'Phiên quản trị đã thay đổi. Đóng form và đăng nhập lại.',
      );
      return;
    }
    if (!form.currentState!.validate()) return;
    try {
      final count = int.parse(stock.text);
      widget.source.save(
        AdminProduct(
          sku: sku.text.trim(),
          name: name.text.trim(),
          variant: variant.text.trim(),
          price: int.parse(price.text),
          stock: count,
          category: category,
          visible: visible,
          stockTone: widget.product?.stock == count
              ? widget.product!.stockTone
              : count == 0
              ? ProductStockTone.empty
              : ProductStockTone.available,
          thumbnail: widget.product?.thumbnail ?? ProductThumbnail.pending,
        ),
        originalSku: widget.product?.sku,
        expectedRevision: revision,
      );
      Navigator.pop(context);
    } catch (e) {
      setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.product == null ? 'Thêm sản phẩm' : 'Chỉnh sửa sản phẩm',
    ),
    content: SizedBox(
      width: 500,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              field('sku', 'SKU *', sku),
              field('name', 'Tên sản phẩm *', name),
              field('variant', 'Thông tin biến thể', variant, optional: true),
              field('price', 'Giá (VND) *', price, number: true),
              field('stock', 'Tồn kho *', stock, number: true),
              DropdownButtonFormField<ProductCategory>(
                isExpanded: true,
                initialValue: category,
                decoration: const InputDecoration(
                  labelText: 'Danh mục',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final v in ProductCategory.values)
                    DropdownMenuItem(value: v, child: Text(v.label)),
                ],
                onChanged: (v) => setState(() => category = v!),
              ),
              SwitchListTile(
                title: const Text('Hiển thị sản phẩm'),
                value: visible,
                onChanged: (v) => setState(() => visible = v),
              ),
              if (error != null)
                Text(error!, style: const TextStyle(color: Colors.red)),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        key: const ValueKey('product-save'),
        onPressed: save,
        style: FilledButton.styleFrom(
          backgroundColor: productAccent,
          foregroundColor: productInk,
        ),
        child: const Text('Lưu sản phẩm'),
      ),
    ],
  );
}

Future<void> deleteAdminProduct(
  BuildContext context,
  AdminProductsSource source,
  AdminProduct product,
) async {
  if (source is! AdminProductsCommands) return;
  final commands = source as AdminProductsCommands;
  final session = AdminScope.of(context),
      generation = AdminScope.of(context).generation;
  final revision = commands.revision;
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Xóa sản phẩm?'),
      content: Text(
        'Xóa ${product.name} khỏi dữ liệu Admin mock. Không sửa đơn hàng đã snapshot.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Xóa sản phẩm'),
        ),
      ],
    ),
  );
  if (yes != true ||
      !context.mounted ||
      !session.signedIn ||
      session.generation != generation) {
    return;
  }
  try {
    commands.delete(product.sku, expectedRevision: revision);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}
