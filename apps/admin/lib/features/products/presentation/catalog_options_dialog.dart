import '../../../shared/widgets/admin_list_styles.dart';

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../app/admin_scope.dart';
import '../../../widgets/admin_delete_confirmation.dart';
import '../data/admin_products_source.dart';
import '../data/api_admin_products_source.dart';

Future<void> manageCatalogOptions(
  BuildContext context,
  ApiAdminProductsSource source, {
  AdminProduct? product,
}) async {
  if (product != null && product.id == null) return;
  final session = AdminScope.of(context);
  final generation = session.generation;
  bool canEdit() => session.signedIn && session.generation == generation;
  if (!canEdit()) return;
  await showDialog<void>(
    context: context,
    builder: (_) => _CatalogOptionsDialog(
      source: source,
      product: product,
      canEdit: canEdit,
    ),
  );
}

class _CatalogOptionsDialog extends StatefulWidget {
  const _CatalogOptionsDialog({
    required this.source,
    required this.product,
    required this.canEdit,
  });

  final ApiAdminProductsSource source;
  final AdminProduct? product;
  final bool Function() canEdit;

  @override
  State<_CatalogOptionsDialog> createState() => _CatalogOptionsDialogState();
}

class _CatalogOptionsDialogState extends State<_CatalogOptionsDialog> {
  late Future<List<Object>> _request = _load();
  bool get _managingCategories => widget.product == null;

  Future<List<Object>> _load() => _managingCategories
      ? widget.source.loadCategories()
      : widget.source.loadVariants(widget.product!.id!);

  Future<void> _deleteCategory(ProductCategory category) async {
    if (!widget.canEdit() || ModalRoute.of(context)?.isCurrent != true) return;
    final revision = widget.source.revision;
    final deleted = await confirmAdminDelete(
      context,
      title: 'Xóa danh mục?',
      description:
          'Chỉ có thể xóa “${category.label}” khi danh mục này '
          'không có sản phẩm hoặc danh mục con.',
      isCurrentSession: () => mounted && widget.canEdit(),
      delete: () =>
          widget.source.deleteCategory(category, expectedRevision: revision),
    );
    if (deleted && mounted && widget.canEdit()) {
      setState(() {
        _request = _load();
      });
    }
  }

  Future<void> _deleteVariant(AdminProductVariant variant) async {
    if (!widget.canEdit() || ModalRoute.of(context)?.isCurrent != true) return;
    final revision = widget.source.revision;
    final deleted = await confirmAdminDelete(
      context,
      title: 'Xóa biến thể?',
      description:
          'Xóa “${variant.name}” (${variant.sku}) khỏi sản phẩm. '
          'Biến thể trong giỏ hàng hoặc đơn hàng phải được giữ lại.',
      isCurrentSession: () => mounted && widget.canEdit(),
      delete: () =>
          widget.source.deleteVariant(variant, expectedRevision: revision),
    );
    if (deleted && mounted && widget.canEdit()) {
      setState(() {
        _request = _load();
      });
    }
  }

  Future<void> _edit([Object? item]) async {
    if (!widget.canEdit() || ModalRoute.of(context)?.isCurrent != true) return;
    final category = item is ProductCategory ? item : null;
    final variant = item is AdminProductVariant ? item : null;
    final name = category?.label ?? variant?.name;
    var selectedIcon = categoryIconLabels.containsKey(category?.icon)
        ? category!.icon
        : 'default';
    final form = GlobalKey<FormState>();
    final values = <String, String>{};
    var busy = false;
    String? error;
    final refresh = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => StatefulBuilder(
        builder: (context, update) {
          Widget field(
            String key,
            String label, {
            String? initial,
            bool requiredValue = true,
            int? minimum,
            int? maximum,
            bool readOnly = false,
          }) => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: TextFormField(
              key: ValueKey('catalog-$key'),
              initialValue: initial,
              readOnly: readOnly,
              enabled: !busy,
              maxLength: minimum != null
                  ? 10
                  : key == 'sku'
                  ? 100
                  : 255,
              decoration: InputDecoration(
                labelText: label,
                counterText: '',
                border: const OutlineInputBorder(),
              ),
              keyboardType: minimum == null
                  ? TextInputType.text
                  : TextInputType.number,
              onSaved: (value) => values[key] = value!.trim(),
              validator: (value) {
                if (readOnly) return null;
                final text = value?.trim() ?? '';
                if (text.isEmpty && requiredValue) return 'Trường bắt buộc';
                if (minimum == null) return null;
                final number = int.tryParse(text);
                return RegExp(r'^\d+$').hasMatch(text) &&
                        number != null &&
                        number >= minimum &&
                        number <= maximum!
                    ? null
                    : 'Nhập số nguyên từ $minimum đến $maximum';
              },
            ),
          );

          Future<void> save() async {
            if (busy || !widget.canEdit() || !form.currentState!.validate())
              return;
            form.currentState!.save();
            update(() {
              busy = true;
              error = null;
            });
            try {
              if (_managingCategories) {
                await widget.source.saveCategory(
                  values['name']!,
                  original: category,
                  icon: selectedIcon,
                );
              } else {
                await widget.source.saveVariant(
                  widget.product!.id!,
                  name: values['name']!,
                  sku: values['sku']!,
                  price: int.parse(values['price']!),
                  stock: int.parse(values['stock']!),
                  color: values['color']!.isEmpty ? null : values['color'],
                  size: values['size']!.isEmpty ? null : values['size'],
                  original: variant,
                );
              }
              if (context.mounted && widget.canEdit())
                Navigator.pop(context, true);
            } catch (e) {
              if (context.mounted && widget.canEdit()) {
                update(
                  () => error = e.toString().replaceFirst('Exception: ', ''),
                );
              }
            } finally {
              if (context.mounted) update(() => busy = false);
            }
          }

          return PopScope(
            canPop: !busy,
            child: AlertDialog(
              titlePadding: adminDialogTitlePadding,
              contentPadding: adminDialogContentPadding,
              actionsPadding: adminDialogActionsPadding,
              title: Text(
                _managingCategories
                    ? category == null
                          ? 'Thêm danh mục'
                          : 'Sửa danh mục'
                    : variant == null
                    ? 'Thêm biến thể'
                    : 'Chỉnh biến thể',
              ),
              content: SizedBox(
                width: 450,
                child: SingleChildScrollView(
                  child: Form(
                    key: form,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        field(
                          'name',
                          _managingCategories ? 'Tên danh mục' : 'Tên biến thể',
                          initial: name,
                          readOnly: variant != null,
                        ),
                        if (_managingCategories)
                          styledDropdownFormField<String>(
                            admin: true,
                            initialValue: selectedIcon,
                            decoration: const InputDecoration(
                              labelText: 'Biểu tượng',
                            ),
                            items: [
                              for (final entry in categoryIconLabels.entries)
                                DropdownMenuItem(
                                  value: entry.key,
                                  child: Row(
                                    children: [
                                      CategoryIcon(value: entry.key),
                                      const SizedBox(width: 12),
                                      Expanded(child: Text(entry.value)),
                                    ],
                                  ),
                                ),
                            ],
                            onChanged: busy
                                ? null
                                : (value) {
                                    if (value != null)
                                      update(() => selectedIcon = value);
                                  },
                          ),
                        if (!_managingCategories) ...[
                          field(
                            'sku',
                            variant == null
                                ? 'SKU (để trống để tự sinh)'
                                : 'SKU',
                            initial: variant?.sku,
                            requiredValue: false,
                            readOnly: variant != null,
                          ),
                          field(
                            'price',
                            'Giá biến thể (VND)',
                            minimum: 1,
                            maximum: 9999999999,
                            initial: variant?.price.toString(),
                          ),
                          field(
                            'stock',
                            'Tồn kho',
                            minimum: 0,
                            maximum: 2147483647,
                            initial: variant?.stock.toString(),
                          ),
                          field(
                            'color',
                            'Màu sắc',
                            initial: variant?.color,
                            requiredValue: false,
                          ),
                          field(
                            'size',
                            'Kích thước',
                            initial: variant?.size,
                            requiredValue: false,
                          ),
                        ],
                        if (error != null)
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              error!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(context, true),
                  child: const Text('Đóng'),
                ),
                FilledButton(
                  onPressed: busy ? null : save,
                  child: Text(busy ? 'Đang lưu…' : 'Lưu'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (mounted && widget.canEdit() && refresh == true) {
      setState(() {
        _request = _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    titlePadding: adminDialogTitlePadding,
    contentPadding: adminDialogContentPadding,
    actionsPadding: adminDialogActionsPadding,
    title: Text(
      _managingCategories ? 'Quản lý danh mục' : 'Biến thể và tồn kho',
    ),
    content: SizedBox(
      width: 520,
      child: FutureBuilder<List<Object>>(
        future: _request,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              heightFactor: 2,
              child: CircularProgressIndicator(),
            );
          }
          if (snapshot.hasError) {
            return OutlinedButton(
              onPressed: () => setState(() {
                _request = _load();
              }),
              child: const Text('Không tải được dữ liệu. Thử lại'),
            );
          }
          final items = snapshot.requireData;
          if (items.isEmpty) return const Text('Chưa có dữ liệu.');
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!_managingCategories)
                  ListTile(title: Text(widget.product!.name)),
                for (final item in items)
                  switch (item) {
                    final ProductCategory category => ListTile(
                      title: Text(category.label),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Sửa danh mục ${category.label}',
                            onPressed: () => _edit(category),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          IconButton(
                            tooltip: 'Xóa danh mục ${category.label}',
                            onPressed: () => _deleteCategory(category),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ],
                      ),
                      onTap: () => _edit(category),
                    ),
                    final AdminProductVariant variant => ListTile(
                      title: Text(variant.name),
                      subtitle: Text(
                        '${variant.sku} · ${money(variant.price)} · Tồn ${variant.stock}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Sửa biến thể ${variant.name}',
                            onPressed: () => _edit(variant),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          if (variant.name != 'Tiêu chuẩn' && items.length > 1)
                            IconButton(
                              tooltip: 'Xóa biến thể ${variant.name}',
                              onPressed: () => _deleteVariant(variant),
                              icon: const Icon(Icons.delete_outline),
                            ),
                        ],
                      ),
                      onTap: () => _edit(variant),
                    ),
                    _ => const SizedBox.shrink(),
                  },
              ],
            ),
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Đóng'),
      ),
      FilledButton(
        onPressed: () => _edit(),
        child: Text(_managingCategories ? 'Thêm danh mục' : 'Thêm biến thể'),
      ),
    ],
  );
}
