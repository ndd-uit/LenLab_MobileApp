import '../../../shared/widgets/admin_list_styles.dart';

import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:flutter/material.dart';

import '../../../app/admin_scope.dart';
import '../../../shared/widgets/admin_form_error.dart';
import '../../../widgets/admin_catalog_image.dart';
import '../data/admin_products_source.dart';
import '../data/api_admin_products_source.dart';
import 'widgets/product_editor_ui.dart';
import 'product_variants_panel.dart';
import 'product_images_panel.dart';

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
    text: (widget.product?.oldPrice ?? widget.product?.price)?.toString(),
  );
  late final salePrice = TextEditingController(
    text: widget.product?.oldPrice == null
        ? ''
        : widget.product?.price.toString(),
  );
  late final stock = TextEditingController(
    text: widget.product?.stock.toString(),
  );
  late final cover = TextEditingController(text: widget.product?.imageUrl);
  late final description = TextEditingController(
    text: widget.product?.description,
  );
  late final detail = TextEditingController(text: widget.product?.detail);
  late String persistedCover = widget.product?.imageUrl ?? '';
  late ProductCategory? category =
      widget.categories.contains(widget.product?.category)
      ? widget.product!.category
      : widget.product == null
      ? widget.categories.firstOrNull
      : null;
  late bool visible = widget.product?.visible ?? false;
  late int revision = widget.source.revision;
  String? error;
  bool busy = false;
  bool variantBusy = false;
  bool variantEditing = false;
  int tab = 0;
  bool loadedVariants = false;
  bool loadedImages = false;
  bool get fromApi => widget.source is ApiAdminProductsSource;
  bool get hasClassifications => fromApi && widget.product?.id != null;
  bool get canEditStock => !fromApi || widget.product == null;
  @override
  void dispose() {
    for (final c in [
      sku,
      name,
      variant,
      price,
      salePrice,
      stock,
      cover,
      description,
      detail,
    ]) {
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
      if (mounted && widget.canSave())
        setState(() => error = adminFormError(e));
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
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      key: ValueKey('product-$key'),
      controller: c,
      enabled: !busy,
      readOnly: readOnly || (key == 'sku' && widget.product != null),
      decoration: ProductEditorUi.input(label),
      keyboardType: number ? TextInputType.number : TextInputType.text,
      validator: (v) {
        if (optional && (v == null || v.trim().isEmpty)) return null;
        if (v == null || v.trim().isEmpty) return 'Trường bắt buộc';
        if (number &&
            (!RegExp(r'^\d+$').hasMatch(v) ||
                int.tryParse(v) == null ||
                ((key == 'price' || key == 'salePrice') &&
                    int.parse(v) <= 0))) {
          return 'Nhập số nguyên ${key == 'price' ? 'dương' : 'không âm'}';
        }
        if (key == 'salePrice' &&
            int.parse(v) >= (int.tryParse(price.text) ?? 0))
          return 'Giá khuyến mãi phải nhỏ hơn giá gốc';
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
          price: int.parse(
            salePrice.text.trim().isEmpty ? price.text : salePrice.text,
          ),
          oldPrice: salePrice.text.trim().isEmpty
              ? null
              : int.parse(price.text),
          stock: count,
          category: selected,
          visible: visible,
          stockTone: productStockTone(count),
          description: description.text.trim(),
          detail: detail.text.trim(),
          thumbnail: widget.product?.thumbnail ?? ProductThumbnail.pending,
          id: widget.product?.id,
          canEditStock: canEditStock,
          imageUrl: cover.text.trim().isEmpty ? null : cover.text.trim(),
          coverChanged: fromApi && cover.text.trim() != persistedCover,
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
      if (mounted && widget.canSave())
        setState(() => error = adminFormError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy && !variantBusy,
    child: AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      titlePadding: adminDialogTitlePadding,
      contentPadding: adminDialogContentPadding,
      actionsPadding: adminDialogActionsPadding,
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ProductEditorUi.warm,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.inventory_2_outlined,
              color: ProductEditorUi.ink,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.product == null
                      ? 'Thêm sản phẩm'
                      : 'Chỉnh sửa sản phẩm',
                  style: ProductEditorUi.heading.copyWith(fontSize: 20),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Thông tin, hình ảnh và phân loại bán hàng.',
                  style: ProductEditorUi.caption,
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: fromApi ? 800 : 500,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasClassifications) ...[
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: ProductEditorUi.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final entry in [
                        (0, 'Thông tin chung', Icons.description_outlined),
                        (1, 'Giá & tồn kho', Icons.inventory_2_outlined),
                        (2, 'Hình ảnh', Icons.photo_library_outlined),
                      ])
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: tab == entry.$1
                                ? ProductEditorUi.ink
                                : ProductEditorUi.muted,
                            backgroundColor: tab == entry.$1
                                ? Colors.white
                                : Colors.transparent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          icon: Icon(entry.$3, size: 18),
                          label: Text(entry.$2),
                          onPressed: busy || variantBusy
                              ? null
                              : () => setState(() {
                                  tab = entry.$1;
                                  if (tab == 1) loadedVariants = true;
                                  if (tab == 2) loadedImages = true;
                                }),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],
              Offstage(
                offstage: tab != 0,
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final details = Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Thông tin sản phẩm',
                                style: ProductEditorUi.heading,
                              ),
                              const SizedBox(height: 20),
                              if (!hasClassifications)
                                field(
                                  'sku',
                                  fromApi && widget.product == null
                                      ? 'SKU (để trống để tự sinh)'
                                      : 'SKU *',
                                  sku,
                                  optional: fromApi,
                                ),
                              field('name', 'Tên sản phẩm *', name),
                              if (!fromApi)
                                field(
                                  'variant',
                                  'Thông tin biến thể',
                                  variant,
                                  optional: true,
                                  readOnly: fromApi,
                                ),
                              if (!hasClassifications)
                                field(
                                  'price',
                                  'Giá gốc (VND) *',
                                  price,
                                  number: true,
                                ),
                              if (!hasClassifications)
                                field(
                                  'salePrice',
                                  'Giá khuyến mãi (VND, không bắt buộc)',
                                  salePrice,
                                  number: true,
                                  optional: true,
                                ),
                              if (!hasClassifications)
                                field(
                                  'stock',
                                  canEditStock
                                      ? 'Tồn kho *'
                                      : 'Tồn kho (theo biến thể)',
                                  stock,
                                  number: true,
                                  readOnly: !canEditStock,
                                ),
                              styledDropdownFormField<ProductCategory>(
                                admin: true,
                                isExpanded: true,
                                initialValue: category,
                                decoration: ProductEditorUi.input('Danh mục'),
                                items: [
                                  for (final v in widget.categories)
                                    DropdownMenuItem(
                                      value: v,
                                      child: Text(v.label),
                                    ),
                                ],
                                onChanged: busy
                                    ? null
                                    : (v) => setState(() => category = v),
                                validator: (v) =>
                                    v == null ? 'Chọn danh mục để lưu.' : null,
                              ),
                              const SizedBox(height: 16),
                              Material(
                                color: ProductEditorUi.surface,
                                borderRadius: BorderRadius.circular(12),
                                child: SwitchListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  title: const Text(
                                    'Hiển thị sản phẩm',
                                    style: ProductEditorUi.heading,
                                  ),
                                  subtitle: const Text(
                                    'Cho phép khách xem và mua.',
                                    style: ProductEditorUi.caption,
                                  ),
                                  activeTrackColor: ProductEditorUi.ink,
                                  value: visible,
                                  onChanged: busy
                                      ? null
                                      : (v) => setState(() => visible = v),
                                ),
                              ),
                            ],
                          );
                          if (!fromApi) return details;
                          final image = ProductEditorUi.card(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'Ảnh sản phẩm',
                                  style: ProductEditorUi.heading,
                                ),
                                const SizedBox(height: 12),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    color: Colors.white,
                                    height: 220,
                                    child: cover.text.trim().isNotEmpty
                                        ? AdminCatalogImage(
                                            cover.text.trim(),
                                            fit: BoxFit.contain,
                                          )
                                        : const Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                Icons
                                                    .add_photo_alternate_outlined,
                                                size: 36,
                                                color: ProductEditorUi.muted,
                                              ),
                                              SizedBox(height: 10),
                                              Text(
                                                'Chưa có ảnh',
                                                style: ProductEditorUi.caption,
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: busy
                                      ? null
                                      : hasClassifications
                                      ? () => setState(() {
                                          tab = 2;
                                          loadedImages = true;
                                        })
                                      : chooseCover,
                                  icon: const Icon(
                                    Icons.upload_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    hasClassifications
                                        ? 'Quản lý ảnh'
                                        : cover.text.trim().isEmpty
                                        ? 'Chọn ảnh'
                                        : 'Đổi ảnh',
                                  ),
                                ),
                              ],
                            ),
                          );
                          if (constraints.maxWidth < 620 ||
                              MediaQuery.textScalerOf(context).scale(14) > 19) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                details,
                                const SizedBox(height: 20),
                                image,
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 3, child: details),
                              const SizedBox(width: 24),
                              Expanded(flex: 2, child: image),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Nội dung sản phẩm',
                        style: ProductEditorUi.heading,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const ValueKey('product-description'),
                        controller: description,
                        enabled: !busy,
                        minLines: 3,
                        maxLines: 6,
                        maxLength: 50000,
                        decoration: ProductEditorUi.input('Mô tả sản phẩm')
                            .copyWith(
                              counterText: '',
                              hintText: 'Giới thiệu ngắn về sản phẩm, chất liệu, điểm nổi bật…',
                            ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const ValueKey('product-detail'),
                        controller: detail,
                        enabled: !busy,
                        minLines: 4,
                        maxLines: 8,
                        maxLength: 50000,
                        decoration: ProductEditorUi.input('Thông tin chi tiết')
                            .copyWith(
                              counterText: '',
                              hintText: 'Kích thước, thành phần, hướng dẫn sử dụng và bảo quản…',
                            ),
                      ),
                      if (error != null)
                        Text(error!, style: const TextStyle(color: Colors.red)),
                    ],
                  ),
                ),
              ),
              if (hasClassifications && loadedVariants)
                Offstage(
                  offstage: tab != 1,
                  child: ProductVariantsPanel(
                    firstLabel: widget.product!.firstLabel,
                    secondLabel: widget.product!.secondLabel,
                    source: widget.source as ApiAdminProductsSource,
                    productId: widget.product!.id!,
                    canEdit: widget.canSave,
                    onChanged: () {
                      if (mounted)
                        setState(() => revision = widget.source.revision);
                    },
                    onBusy: (value) {
                      if (mounted) setState(() => variantBusy = value);
                    },
                    onEditing: (value) {
                      if (mounted) setState(() => variantEditing = value);
                    },
                  ),
                ),
              if (hasClassifications && loadedImages)
                Offstage(
                  offstage: tab != 2,
                  child: ProductImagesPanel(
                    source: widget.source as ApiAdminProductsSource,
                    productId: widget.product!.id!,
                    canEdit: widget.canSave,
                    onChanged: () {
                      if (mounted)
                        setState(() => revision = widget.source.revision);
                    },
                    onBusy: (value) {
                      if (mounted) setState(() => variantBusy = value);
                    },
                    onCoverChanged: (url) {
                      if (mounted)
                        setState(() {
                          persistedCover = url ?? '';
                          cover.text = persistedCover;
                        });
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (tab != 1 || !variantEditing)
          OutlinedButton(
            onPressed: busy || variantBusy
                ? null
                : () => Navigator.pop(context),
            child: Text(tab == 0 ? 'Hủy' : 'Đóng'),
          ),
        if (tab == 0)
          FilledButton(
            key: const ValueKey('product-save'),
            onPressed: busy ? null : save,
            style: ProductEditorUi.primary,
            child: Text(busy ? 'Đang lưu…' : 'Lưu sản phẩm'),
          ),
      ],
    ),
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
      titlePadding: adminDialogTitlePadding,
      contentPadding: adminDialogContentPadding,
      actionsPadding: adminDialogActionsPadding,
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
