import '../../../../shared/widgets/unavailable_bulk_checkbox.dart';
import '../../../../widgets/admin_catalog_image.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/admin_products_source.dart';
import 'product_styles.dart';

class ProductsTable extends StatefulWidget {
  const ProductsTable({
    super.key,
    required this.products,
    this.onEdit,
    this.onVariants,
    this.onDelete,
    this.selected = const {},
    this.onSelect,
    this.onSelectPage,
  });
  final List<AdminProduct> products;
  final ValueChanged<AdminProduct>? onEdit, onDelete;
  final ValueChanged<AdminProduct>? onVariants;
  final Set<String> selected;
  final void Function(AdminProduct, bool)? onSelect;
  final ValueChanged<bool>? onSelectPage;
  @override
  State<ProductsTable> createState() => _ProductsTableState();
}

class _ProductsTableState extends State<ProductsTable> {
  final _horizontal = ScrollController();
  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      return Scrollbar(
        controller: _horizontal,
        thumbVisibility: true,
        notificationPredicate: (notification) =>
            notification.metrics.axis == Axis.horizontal,
        child: SingleChildScrollView(
          controller: _horizontal,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: math.max(constraints.maxWidth, 960 * scale),
            child: Table(
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              columnWidths: const {
                0: FixedColumnWidth(64),
                1: FlexColumnWidth(2.3),
                2: FlexColumnWidth(1.15),
                3: FlexColumnWidth(1.15),
                4: FlexColumnWidth(1),
                5: FlexColumnWidth(1.5),
                6: FlexColumnWidth(1.1),
                7: FixedColumnWidth(104),
              },
              border: const TableBorder(
                horizontalInside: BorderSide(color: productBorder),
              ),
              children: [
                TableRow(
                  decoration: const BoxDecoration(color: Color(0xFFF9FAFB)),
                  children: [
                    _pageCheck(),
                    for (final label in [
                      'SẢN PHẨM',
                      'MÃ SKU',
                      'GIÁ BÁN',
                      'TỒN KHO',
                      'DANH MỤC',
                      'TRẠNG THÁI',
                      'HÀNH ĐỘNG',
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 20,
                        ),
                        child: Text(
                          label,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 16 / 12,
                            fontWeight: FontWeight.bold,
                            color: productMuted,
                          ),
                        ),
                      ),
                  ],
                ),
                for (final product in widget.products)
                  TableRow(
                    key: ValueKey('product-row-${product.key}'),
                    children: [
                      _rowCheck(product),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 20,
                        ),
                        child: Row(
                          children: [
                            _thumbnail(product),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    product.name,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      height: 20 / 14,
                                      fontWeight: FontWeight.w500,
                                      color: productInk,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    product.variant,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      height: 16 / 12,
                                      color: productMuted,
                                    ),
                                  ),
                                  if (widget.onEdit != null)
                                    TextButton(
                                      key: ValueKey(
                                        'product-edit-${product.key}',
                                      ),
                                      onPressed: () => widget.onEdit!(product),
                                      style: TextButton.styleFrom(
                                        foregroundColor: productInk,
                                        minimumSize: const Size(44, 44),
                                        padding: EdgeInsets.zero,
                                      ),
                                      child: const Text(
                                        'Sửa sản phẩm',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      _cell(
                        product.sku.replaceFirst(RegExp(r'-(?=[^-]+$)'), '-\n'),
                        semanticsLabel: product.sku,
                        color: const Color(0xFF4B5563),
                        horizontalPadding: 12,
                      ),
                      _cell(
                        productMoney(product.price),
                        weight: FontWeight.w500,
                      ),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: switch (product.stockTone) {
                              ProductStockTone.available => const Color(
                                0xFFDCFCE7,
                              ),
                              ProductStockTone.warning => const Color(
                                0xFFFEF9C3,
                              ),
                              ProductStockTone.empty => const Color(0xFFFEE2E2),
                            },
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '${product.stock}',
                            style: TextStyle(
                              fontSize: 12,
                              height: 16 / 12,
                              fontWeight: FontWeight.w500,
                              color: switch (product.stockTone) {
                                ProductStockTone.available => const Color(
                                  0xFF166534,
                                ),
                                ProductStockTone.warning => const Color(
                                  0xFF854D0E,
                                ),
                                ProductStockTone.empty => const Color(
                                  0xFF991B1B,
                                ),
                              },
                            ),
                          ),
                        ),
                      ),
                      _cell(
                        product.category.label,
                        color: const Color(0xFF4B5563),
                      ),
                      Tooltip(
                        message: widget.onEdit == null
                            ? 'Trạng thái hiển thị'
                            : 'Chọn Sửa sản phẩm để thay đổi trạng thái.',
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            product.visible ? 'Hiển thị' : 'Đang ẩn',
                            style: TextStyle(
                              fontSize: 12,
                              color: product.visible
                                  ? productInk
                                  : productMuted,
                            ),
                          ),
                        ),
                      ),
                      if (widget.onEdit != null ||
                          widget.onDelete != null ||
                          widget.onVariants != null)
                        PopupMenuButton<String>(
                          tooltip: 'Thao tác ${product.name}',
                          onSelected: (v) {
                            if (v == 'edit') {
                              widget.onEdit?.call(product);
                            } else if (v == 'variants') {
                              widget.onVariants?.call(product);
                            } else if (v == 'delete') {
                              widget.onDelete?.call(product);
                            }
                          },
                          itemBuilder: (_) => [
                            if (widget.onVariants != null && product.id != null)
                              const PopupMenuItem(
                                value: 'variants',
                                child: Text('Biến thể và tồn kho'),
                              ),
                            if (widget.onEdit != null)
                              const PopupMenuItem(
                                value: 'edit',
                                child: Text('Sửa sản phẩm'),
                              ),
                            if (widget.onDelete != null)
                              PopupMenuItem(
                                value: 'delete',
                                child: Text(
                                  product.id != null
                                      ? 'Ẩn sản phẩm'
                                      : 'Xóa sản phẩm',
                                ),
                              ),
                          ],
                          child: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 14),
                            child: Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Thao tác',
                                      style: TextStyle(
                                        color: productInk,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Icon(Icons.arrow_drop_down, size: 16),
                                ],
                              ),
                            ),
                          ),
                        )
                      else
                        const Tooltip(
                          message: 'Thêm/sửa/xóa chưa triển khai',
                          child: Center(
                            child: Text(
                              '—',
                              style: TextStyle(color: productMuted),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _pageCheck() {
    if (widget.onSelectPage == null) return const UnavailableBulkCheckbox();
    final eligible = widget.products.where(
      (p) => p.canChangeVisibility && p.id != null,
    );
    final selectedCount = eligible
        .where((p) => widget.selected.contains(p.id))
        .length;
    final allSelected = eligible.isNotEmpty && selectedCount == eligible.length;
    return Center(
      child: Checkbox(
        semanticLabel: 'Chọn tất cả sản phẩm khả dụng trên trang này',
        tristate: true,
        value: allSelected
            ? true
            : selectedCount == 0
            ? false
            : null,
        onChanged: eligible.isEmpty
            ? null
            : (_) => widget.onSelectPage!(!allSelected),
      ),
    );
  }

  Widget _rowCheck(AdminProduct product) {
    if (widget.onSelect == null) return const UnavailableBulkCheckbox();
    return Center(
      child: Checkbox(
        semanticLabel: 'Chọn ${product.name}',
        value: widget.selected.contains(product.id),
        onChanged: product.canChangeVisibility && product.id != null
            ? (value) => widget.onSelect!(product, value ?? false)
            : null,
      ),
    );
  }

  Widget _cell(
    String text, {
    Color color = productInk,
    FontWeight weight = FontWeight.w400,
    double horizontalPadding = 20,
    String? semanticsLabel,
  }) => Padding(
    padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 20),
    child: Text(
      text,
      semanticsLabel: semanticsLabel,
      style: TextStyle(
        fontSize: 14,
        height: 20 / 14,
        color: color,
        fontWeight: weight,
      ),
    ),
  );

  Widget _thumbnail(AdminProduct product) => Container(
    width: 48,
    height: 48,
    decoration: BoxDecoration(
      color: productBorder,
      border: Border.all(color: productBorder),
      borderRadius: BorderRadius.circular(8),
    ),
    clipBehavior: Clip.antiAlias,
    child: product.imageUrl != null
        ? AdminCatalogImage(product.imageUrl!, errorIconSize: 18)
        : Center(
            child: switch (product.thumbnail) {
              ProductThumbnail.image => productAsset('imgContainer14', 18, 18),
              ProductThumbnail.camera => productAsset(
                'imgContainer17',
                23.016,
                21,
              ),
              ProductThumbnail.pending => const Text(
                'CHỜ ẢNH',
                style: TextStyle(fontSize: 9, color: Color(0xFF523A30)),
              ),
            },
          ),
  );
}
