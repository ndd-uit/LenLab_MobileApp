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
    this.onDelete,
    this.selected = const {},
    this.onSelect,
    this.onSelectPage,
  });
  final List<AdminProduct> products;
  final ValueChanged<AdminProduct>? onEdit, onDelete;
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
              columnWidths: {
                0: const FixedColumnWidth(56),
                1: const FlexColumnWidth(3.1),
                2: const FlexColumnWidth(1.7),
                3: const FlexColumnWidth(1.1),
                4: const FlexColumnWidth(1.5),
                5: const FlexColumnWidth(1.4),
                6: FixedColumnWidth(120 * scale),
              },
              border: const TableBorder(
                horizontalInside: BorderSide(color: productBorder),
              ),
              children: [
                TableRow(
                  decoration: const BoxDecoration(color: Color(0xFFF9FAFB)),
                  children: [
                    _pageCheck(),
                    for (final (index, label) in [
                      'SẢN PHẨM',
                      'GIÁ BÁN',
                      'TỒN KHO',
                      'DANH MỤC',
                      'TRẠNG THÁI',
                      'THAO TÁC',
                    ].indexed)
                      adminTableHeading(
                        label,
                        centered: index == 2 || index == 5,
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
                          horizontal: 16,
                          vertical: 12,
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
                                    key: ValueKey('product-row-${product.key}'),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      height: 20 / 14,
                                      fontWeight: FontWeight.w500,
                                      color: productInk,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    product.id == null
                                        ? product.variant
                                        : product.variantCount > 1
                                        ? '${product.variantCount} phân loại'
                                        : 'Sản phẩm đơn giản',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      height: 16 / 12,
                                      color: productMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      _cell(
                        product.maximumPrice != null &&
                                product.maximumPrice != product.price
                            ? productMoney(product.price) +
                                  ' - ' +
                                  productMoney(product.maximumPrice!)
                            : productMoney(product.price),
                        weight: FontWeight.w500,
                      ),
                      Tooltip(
                        message:
                            'Có thể bán: ${product.availableStock ?? product.stock} · Tổng tồn: ${product.stock}',
                        child: Center(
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
                                ProductStockTone.empty => const Color(
                                  0xFFFEE2E2,
                                ),
                              },
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              '${product.availableStock ?? product.stock}',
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
                          padding: const EdgeInsets.symmetric(horizontal: 16),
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
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            key: ValueKey('product-edit-${product.key}'),
                            tooltip: 'Chỉnh sửa ${product.name}',
                            onPressed: widget.onEdit == null
                                ? null
                                : () => widget.onEdit!(product),
                            constraints: const BoxConstraints.tightFor(
                              width: 44,
                              height: 44,
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 20),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: product.id == null
                                ? 'Xóa ${product.name}'
                                : 'Ẩn ${product.name}',
                            onPressed:
                                widget.onDelete == null ||
                                    (product.id != null && !product.visible)
                                ? null
                                : () => widget.onDelete!(product),
                            icon: Icon(
                              product.id == null
                                  ? Icons.delete_outline
                                  : Icons.visibility_off_outlined,
                              size: 20,
                            ),
                            constraints: const BoxConstraints.tightFor(
                              width: 44,
                              height: 44,
                            ),
                          ),
                        ],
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
    double horizontalPadding = 16,
    String? semanticsLabel,
  }) => Padding(
    padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 12),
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
