import 'package:flutter/material.dart';

import '../../../shared/widgets/admin_form_error.dart';
import '../data/api_admin_products_source.dart';
import 'variant_matrix.dart';
import 'widgets/product_styles.dart';
import 'widgets/product_editor_ui.dart';

/// Price and inventory commands use the existing variant API and stock guards.
class ProductVariantsPanel extends StatefulWidget {
  const ProductVariantsPanel({
    super.key,
    required this.source,
    required this.productId,
    required this.canEdit,
    required this.onChanged,
    required this.onBusy,
    this.firstLabel = 'Màu sắc',
    this.secondLabel = 'Kích thước',
    this.onEditing,
  });
  final ApiAdminProductsSource source;
  final String firstLabel, secondLabel;
  final String productId;
  final bool Function() canEdit;
  final VoidCallback onChanged;
  final ValueChanged<bool> onBusy;
  final ValueChanged<bool>? onEditing;
  @override
  State<ProductVariantsPanel> createState() => _ProductVariantsPanelState();
}

class _ProductVariantsPanelState extends State<ProductVariantsPanel> {
  late Future<List<AdminProductVariant>> request = load();
  final form = GlobalKey<FormState>();
  final editorHeading = GlobalKey();
  final fields = {
    for (final key in [
      'name',
      'sku',
      'price',
      'salePrice',
      'stock',
      'color',
      'size',
    ])
      key: TextEditingController(),
  };
  AdminProductVariant? original;
  late String first = widget.firstLabel, second = widget.secondLabel;
  bool matrix = false;
  bool sellable = true;
  String? imageId;
  late final images = widget.source.loadImages(widget.productId);
  bool editing = false, busy = false;
  String? error;
  Future<List<AdminProductVariant>> load() =>
      widget.source.loadVariants(widget.productId);
  bool get current =>
      mounted && widget.canEdit() && ModalRoute.of(context)?.isCurrent == true;
  @override
  void dispose() {
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void showMatrix(bool value) {
    widget.onEditing?.call(value);
    setState(() {
      matrix = value;
      error = null;
      if (!value) request = load();
    });
  }

  void start([AdminProductVariant? variant]) {
    if (!current || busy) return;
    setState(() {
      original = variant;
      sellable = variant?.sellable ?? true;
      imageId = variant?.imageId;
      editing = true;
      error = null;
      fields['name']!.text = variant?.name ?? '';
      fields['sku']!.text = variant?.sku ?? '';
      fields['price']!.text =
          (variant?.oldPrice ?? variant?.price)?.toString() ?? '';
      fields['salePrice']!.text = variant?.oldPrice == null
          ? ''
          : variant!.price.toString();
      fields['stock']!.text = variant?.stock.toString() ?? '0';
      fields['color']!.text = variant?.color ?? '';
      fields['size']!.text = variant?.size ?? '';
    });
    widget.onEditing?.call(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!current || !editing) return;
      final target = editorHeading.currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: 0,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> save() async {
    if (!current || busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    widget.onBusy(true);
    try {
      await widget.source.saveVariant(
        widget.productId,
        name: fields['name']!.text.trim(),
        sku: fields['sku']!.text.trim(),
        price: int.parse(
          fields['salePrice']!.text.trim().isEmpty
              ? fields['price']!.text
              : fields['salePrice']!.text,
        ),
        oldPrice: fields['salePrice']!.text.trim().isEmpty
            ? null
            : int.parse(fields['price']!.text),
        stock: int.parse(fields['stock']!.text),
        color: fields['color']!.text.trim().isEmpty
            ? null
            : fields['color']!.text.trim(),
        size: fields['size']!.text.trim().isEmpty
            ? null
            : fields['size']!.text.trim(),
        original: original,
        sellable: sellable,
        imageId: imageId,
      );
      if (!current) return;
      widget.onChanged();
      widget.onEditing?.call(false);
      setState(() {
        editing = false;
        request = load();
      });
    } catch (e) {
      if (current) setState(() => error = adminFormError(e));
    } finally {
      if (mounted) {
        setState(() => busy = false);
        widget.onBusy(false);
      }
    }
  }

  Future<void> remove(AdminProductVariant variant) async {
    if (!current || busy) return;
    final revision = widget.source.revision;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        titlePadding: adminDialogTitlePadding,
        contentPadding: adminDialogContentPadding,
        actionsPadding: adminDialogActionsPadding,
        title: const Text('Xóa phân loại?'),
        content: Text(
          'Xóa “${variant.name}”? Phân loại có giỏ hàng hoặc đơn hàng liên quan phải được giữ lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (yes != true || !current) return;
    setState(() {
      busy = true;
      error = null;
    });
    widget.onBusy(true);
    try {
      await widget.source.deleteVariant(variant, expectedRevision: revision);
      if (!current) return;
      widget.onChanged();
      widget.onEditing?.call(false);
      setState(() {
        editing = false;
        request = load();
      });
    } catch (e) {
      if (current) setState(() => error = adminFormError(e));
    } finally {
      if (mounted) {
        setState(() => busy = false);
        widget.onBusy(false);
      }
    }
  }

  Widget field(
    String key,
    String label, {
    bool number = false,
    bool optional = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      key: ValueKey('classification-$key'),
      controller: fields[key],
      enabled: !busy,
      readOnly: original != null && (key == 'sku' || key == 'name'),
      keyboardType: number ? TextInputType.number : TextInputType.text,
      decoration: ProductEditorUi.input(
        label,
        suffix: (key == 'price' || key == 'salePrice') ? '₫' : null,
      ),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (optional && text.isEmpty) return null;
        if (text.isEmpty) return 'Trường bắt buộc';
        if (number) {
          final amount = int.tryParse(text);
          final min = key == 'price' ? 1 : 0;
          final max = key == 'price' ? 9999999999 : 2147483647;
          if (!RegExp(r'^\d+$').hasMatch(text) ||
              amount == null ||
              amount < min ||
              amount > max) {
            return key == 'price'
                ? 'Nhập giá bán hợp lệ lớn hơn 0.'
                : 'Nhập số tồn kho nguyên không âm hợp lệ.';
          }
        }
        if (key == 'salePrice' &&
            int.parse(text) >= (int.tryParse(fields['price']!.text) ?? 0))
          return 'Giá khuyến mãi phải nhỏ hơn giá gốc';
        return null;
      },
    ),
  );
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('Quản lý phân loại', style: ProductEditorUi.heading),
      const SizedBox(height: 4),
      const Text(
        'Cập nhật giá và số lượng còn bán của từng phân loại.',
        style: ProductEditorUi.caption,
      ),
      const SizedBox(height: 16),
      FutureBuilder<List<AdminProductVariant>>(
        future: request,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done)
            return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError)
            return OutlinedButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                      request = load();
                    }),
              child: const Text('Không tải được phân loại. Thử lại'),
            );
          final rows = snapshot.data ?? [];
          if (matrix)
            return VariantMatrix(
              source: widget.source,
              id: widget.productId,
              rows: rows,
              first: first,
              second: second,
              onLabels: (a, b) {
                first = a;
                second = b;
                widget.onChanged();
              },
              onBusy: widget.onBusy,
              close: () => showMatrix(false),
              saved: () {
                widget.onChanged();
                showMatrix(false);
              },
            );
          final simple =
              rows.length == 1 &&
              rows.first.name == 'Tiêu chuẩn' &&
              rows.first.sellable &&
              rows.first.color == null &&
              rows.first.size == null;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final actions = Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.end,
                    children: [
                      IconButton(
                        tooltip: 'Tải lại phân loại',
                        onPressed: busy || editing
                            ? null
                            : () => setState(() {
                                error = null;
                                request = load();
                              }),
                        icon: const Icon(Icons.refresh, size: 20),
                      ),
                      OutlinedButton.icon(
                        onPressed: busy || editing
                            ? null
                            : () => showMatrix(true),
                        icon: const Icon(Icons.grid_view, size: 18),
                        label: const Text('Tạo hàng loạt'),
                      ),
                      OutlinedButton.icon(
                        onPressed: busy || editing ? null : () => start(),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Thêm phân loại'),
                      ),
                    ],
                  );
                  if (constraints.maxWidth < 460) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${rows.length} phân loại',
                          style: ProductEditorUi.caption,
                        ),
                        const SizedBox(height: 8),
                        actions,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${rows.length} phân loại',
                          style: ProductEditorUi.caption,
                        ),
                      ),
                      actions,
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              if (simple)
                ProductEditorUi.card(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Giá bán: ${productMoney(rows.first.price)}'),
                    subtitle: Text(
                      'Tồn kho: ${rows.first.stock}\nSKU: ${rows.first.sku}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Sửa giá và tồn kho',
                      onPressed: busy ? null : () => start(rows.first),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                  ),
                )
              else
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: ProductEditorUi.border),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minWidth: constraints.maxWidth,
                          ),
                          child: DataTable(
                            horizontalMargin: 16,
                            columnSpacing: 24,
                            headingRowColor: const WidgetStatePropertyAll(
                              ProductEditorUi.surface,
                            ),
                            headingTextStyle: ProductEditorUi.caption.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            dataTextStyle: ProductEditorUi.heading.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w400,
                            ),
                            dividerThickness: 0.6,
                            dataRowMinHeight: 64,
                            dataRowMaxHeight: 80,
                            columns: const [
                              DataColumn(label: Text('Phân loại')),
                              DataColumn(label: Text('SKU')),
                              DataColumn(label: Text('Giá bán'), numeric: true),
                              DataColumn(label: Text('Tồn kho'), numeric: true),
                              DataColumn(label: Text('Thao tác')),
                            ],
                            rows: [
                              for (final row in rows)
                                DataRow(
                                  cells: [
                                    DataCell(
                                      Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            [
                                              if (!row.sellable) 'Tạm ngừng',
                                              row.name,
                                              if (row.color != null ||
                                                  row.size != null)
                                                [row.color, row.size]
                                                    .whereType<String>()
                                                    .join(' · '),
                                            ].toSet().join(' — '),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          if (editing && original?.id == row.id)
                                            const Text(
                                              'Đang chỉnh sửa',
                                              style: ProductEditorUi.caption,
                                            ),
                                        ],
                                      ),
                                    ),
                                    DataCell(
                                      SizedBox(
                                        width: 150,
                                        child: Text(
                                          row.sku,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: ProductEditorUi.caption,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            productMoney(row.price),
                                            style: ProductEditorUi.heading
                                                .copyWith(fontSize: 13),
                                          ),
                                          if (row.oldPrice != null &&
                                              row.oldPrice! > row.price)
                                            Text(
                                              productMoney(row.oldPrice!),
                                              style: ProductEditorUi.caption
                                                  .copyWith(
                                                    decoration: TextDecoration
                                                        .lineThrough,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    DataCell(Text('${row.stock}')),
                                    DataCell(
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip:
                                                'Sửa phân loại ${row.name}',
                                            onPressed: busy
                                                ? null
                                                : () => start(row),
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                            ),
                                          ),
                                          if (row.name != 'Tiêu chuẩn' &&
                                              rows.length > 1)
                                            IconButton(
                                              tooltip:
                                                  'Xóa phân loại ${row.name}',
                                              onPressed: busy
                                                  ? null
                                                  : () => remove(row),
                                              icon: const Icon(
                                                Icons.delete_outline,
                                                color: Color(0xFFB42318),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      if (editing) ...[
        const SizedBox(height: 20),
        ProductEditorUi.card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                key: editorHeading,
                original == null
                    ? 'Thêm phân loại'
                    : 'Chỉnh sửa giá và tồn kho',
                style: ProductEditorUi.heading,
              ),
              if (original != null) ...[
                const SizedBox(height: 6),
                Text(
                  original!.name,
                  style: ProductEditorUi.heading.copyWith(fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text('SKU: ${original!.sku}', style: ProductEditorUi.caption),
              ],
              const SizedBox(height: 16),
              Form(
                key: form,
                child: Column(
                  children: [
                    if (original == null) ...[
                      field('name', 'Tên phân loại'),
                      field('sku', 'SKU (để trống để tự sinh)', optional: true),
                    ],
                    ProductEditorUi.pair(
                      field('price', 'Giá gốc (VND)', number: true),
                      field(
                        'salePrice',
                        'Giá khuyến mãi (VND)',
                        number: true,
                        optional: true,
                      ),
                    ),
                    ProductEditorUi.pair(
                      field('stock', 'Tồn kho', number: true),
                      const SizedBox.shrink(),
                    ),
                    ...[
                      ProductEditorUi.pair(
                        field(
                          'color',
                          '$first (không bắt buộc)',
                          optional: true,
                        ),
                        field(
                          'size',
                          '$second (không bắt buộc)',
                          optional: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Cho phép khách chọn mua'),
                value: sellable,
                onChanged: busy ? null : (v) => setState(() => sellable = v!),
              ),
              FutureBuilder<List<AdminProductImage>>(
                future: images,
                builder: (_, s) => Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Ảnh mặc định'),
                      selected: imageId == null,
                      onSelected: busy
                          ? null
                          : (_) => setState(() => imageId = null),
                    ),
                    for (final img in s.data ?? <AdminProductImage>[])
                      ChoiceChip(
                        label: Image.network(
                          img.url,
                          width: 46,
                          height: 46,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.broken_image_outlined),
                        ),
                        selected: imageId == img.id,
                        onSelected: busy
                            ? null
                            : (_) => setState(() => imageId = img.id),
                      ),
                  ],
                ),
              ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 12,
                children: [
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () {
                            widget.onEditing?.call(false);
                            setState(() {
                              editing = false;
                              error = null;
                            });
                          },
                    child: const Text('Hủy chỉnh sửa'),
                  ),
                  FilledButton(
                    key: const ValueKey('classification-save'),
                    style: ProductEditorUi.primary,
                    onPressed: busy ? null : save,
                    child: Text(busy ? 'Đang lưu…' : 'Lưu giá và tồn kho'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
      if (error != null)
        Semantics(
          liveRegion: true,
          child: Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
    ],
  );
}
