import 'package:flutter/material.dart';

import '../../../app/admin_scope.dart';
import '../data/admin_products_source.dart';
import '../data/api_admin_products_source.dart';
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
  final List<ProductCategory> categories;
  try {
    categories = source is ApiAdminProductsSource
        ? await source.loadCategories()
        : ProductCategory.values;
  } catch (e) {
    if (context.mounted && session.generation == generation) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
    return;
  }
  if (!context.mounted ||
      ModalRoute.of(context)?.isCurrent != true ||
      !session.signedIn ||
      session.generation != generation)
    return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProductEditor(
      source: source as AdminProductsCommands,
      product: product,
      categories: categories,
      canSave: () =>
          session.signedIn && !session.busy && session.generation == generation,
    ),
  );
}

class _ProductEditor extends StatefulWidget {
  const _ProductEditor({
    required this.source,
    required this.canSave,
    required this.categories,
    this.product,
  });
  final AdminProductsCommands source;
  final AdminProduct? product;
  final List<ProductCategory> categories;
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
  late final cover = TextEditingController(text: widget.product?.imageUrl);
  late ProductCategory? category =
      widget.categories.contains(widget.product?.category)
      ? widget.product!.category
      : widget.product == null
      ? widget.categories.firstOrNull
      : null;
  late bool visible = widget.product?.visible ?? false;
  late final revision = widget.source.revision;
  String? error;
  bool busy = false;
  bool get fromApi => widget.source is ApiAdminProductsSource;
  bool get canEditStock => !fromApi || widget.product == null;
  @override
  void dispose() {
    for (final c in [sku, name, variant, price, stock, cover]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> chooseCover() async {
    if (busy || !widget.canSave()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final path = await (widget.source as ApiAdminProductsSource).api
          .pickAndUpload(digital: false);
      if (mounted && widget.canSave() && path != null) cover.text = path;
    } catch (e) {
      if (mounted && widget.canSave()) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(
    String key,
    String label,
    TextEditingController c, {
    bool number = false,
    bool optional = false,
    bool readOnly = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      key: ValueKey('product-$key'),
      controller: c,
      enabled: !busy,
      readOnly: readOnly || (key == 'sku' && widget.product != null),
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
  Future<void> save() async {
    if (!mounted || busy) return;
    if (!widget.canSave()) {
      setState(
        () => error = 'Phiên quản trị đã thay đổi. Đóng form và đăng nhập lại.',
      );
      return;
    }
    if (!form.currentState!.validate()) return;
    final selected = category;
    if (selected == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final count = int.parse(stock.text);
      await widget.source.save(
        AdminProduct(
          sku: sku.text.trim(),
          name: name.text.trim(),
          variant: variant.text.trim(),
          price: int.parse(price.text),
          stock: count,
          category: selected,
          visible: visible,
          stockTone: widget.product?.stock == count
              ? widget.product!.stockTone
              : count == 0
              ? ProductStockTone.empty
              : ProductStockTone.available,
          thumbnail: widget.product?.thumbnail ?? ProductThumbnail.pending,
          id: widget.product?.id,
          canEditStock: canEditStock,
          imageUrl: cover.text.trim().isEmpty ? null : cover.text.trim(),
          coverChanged:
              fromApi && cover.text.trim() != (widget.product?.imageUrl ?? ''),
        ),
        originalSku: widget.product?.sku,
        original: widget.product,
        expectedRevision: revision,
      );
      if (mounted &&
          widget.canSave() &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted && widget.canSave()) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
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
              field(
                'sku',
                fromApi && widget.product == null
                    ? 'SKU (để trống để tự sinh)'
                    : 'SKU *',
                sku,
                optional: fromApi,
              ),
              field('name', 'Tên sản phẩm *', name),
              if (!fromApi || widget.product != null)
                field(
                  'variant',
                  'Thông tin biến thể',
                  variant,
                  optional: true,
                  readOnly: fromApi,
                ),
              field('price', 'Giá (VND) *', price, number: true),
              field(
                'stock',
                canEditStock ? 'Tồn kho *' : 'Tồn kho (theo biến thể)',
                stock,
                number: true,
                readOnly: !canEditStock,
              ),
              if (!canEditStock)
                const Text('Chỉnh số tồn trong mục Biến thể và tồn kho.'),
              DropdownButtonFormField<ProductCategory>(
                isExpanded: true,
                initialValue: category,
                decoration: const InputDecoration(
                  labelText: 'Danh mục',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final v in widget.categories)
                    DropdownMenuItem(value: v, child: Text(v.label)),
                ],
                onChanged: busy ? null : (v) => setState(() => category = v),
                validator: (v) => v == null ? 'Chọn danh mục để lưu.' : null,
              ),
              SwitchListTile(
                title: const Text('Hiển thị sản phẩm'),
                value: visible,
                onChanged: busy ? null : (v) => setState(() => visible = v),
              ),
              if (fromApi) ...[
                TextFormField(
                  controller: cover,
                  enabled: !busy,
                  decoration: const InputDecoration(
                    labelText: 'Liên kết HTTPS của ảnh chính',
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty || text == widget.product?.imageUrl) {
                      return null;
                    }
                    return (widget.source as ApiAdminProductsSource).api
                            .acceptsImageUrl(text)
                        ? null
                        : 'Nhập liên kết ảnh HTTPS.';
                  },
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: busy ? null : chooseCover,
                    icon: const Icon(Icons.upload),
                    label: const Text('Chọn ảnh'),
                  ),
                ),
              ],
              if (error != null)
                Text(error!, style: const TextStyle(color: Colors.red)),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        key: const ValueKey('product-save'),
        onPressed: busy ? null : save,
        style: FilledButton.styleFrom(
          backgroundColor: productAccent,
          foregroundColor: productInk,
        ),
        child: Text(busy ? 'Đang lưu…' : 'Lưu sản phẩm'),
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
  final hides = source is ApiAdminProductsSource;
  final session = AdminScope.of(context),
      generation = AdminScope.of(context).generation;
  final revision = commands.revision;
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(hides ? 'Ẩn sản phẩm?' : 'Xóa sản phẩm?'),
      content: Text(
        hides
            ? 'Ẩn ${product.name} khỏi danh mục khách hàng.'
            : 'Xóa ${product.name} khỏi dữ liệu Admin mock. Không sửa đơn hàng đã snapshot.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(hides ? 'Ẩn sản phẩm' : 'Xóa sản phẩm'),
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
    await commands.delete(
      product.id ?? product.sku,
      expectedRevision: revision,
    );
  } catch (e) {
    if (context.mounted && session.generation == generation) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}
