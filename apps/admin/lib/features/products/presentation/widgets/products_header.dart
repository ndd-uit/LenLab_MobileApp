import 'package:flutter/material.dart';

import '../../../../shared/layout/admin_styles.dart';
import 'product_styles.dart';

class ProductsHeader extends StatelessWidget {
  const ProductsHeader({
    super.key,
    this.onMenu,
    this.onAdd,
    this.onCategories,
    this.onImport,
    this.onExport,
    this.hasBulkHide = false,
    this.live = false,
  });
  final VoidCallback? onMenu;
  final VoidCallback? onAdd;
  final VoidCallback? onCategories;
  final VoidCallback? onImport, onExport;
  final bool hasBulkHide;
  final bool live;

  @override
  Widget build(BuildContext context) => Container(
    padding: adminHeaderPadding,
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: productBorder)),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final title = Row(
          children: [
            if (onMenu != null)
              IconButton(
                tooltip: 'Mở menu quản trị',
                onPressed: onMenu,
                icon: const Icon(Icons.menu, color: adminText),
              ),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Danh sách sản phẩm',
                    style: TextStyle(
                      fontSize: 24,
                      height: 32 / 24,
                      fontWeight: FontWeight.bold,
                      color: productInk,
                    ),
                  ),
                  Text(
                    'Quản lý kho hàng và danh mục sản phẩm của bạn.',
                    style: TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      color: productMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
        final actions = Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!live)
              adminUnavailableIcon(
                'Đổi giao diện',
                productAsset('imgContainer9', 17.96, 17.955),
              ),
            if (!hasBulkHide)
              _action(
                'Xóa mục đã chọn',
                'imgContainer10',
                13.969,
                18,
                const Color(0xFFEF4444),
              ),
            if (onImport != null)
              OutlinedButton.icon(
                onPressed: onImport,
                icon: const Icon(Icons.upload_file_outlined, size: 18),
                label: const Text('Nhập Excel'),
              ),
            if (onExport != null)
              OutlinedButton.icon(
                onPressed: onExport,
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('Xuất Excel'),
              ),
            _action(
              'Thêm mới',
              'imgContainer11',
              13.969,
              13.969,
              productAccent,
              onPressed: onAdd,
            ),
            if (onCategories != null)
              OutlinedButton(
                onPressed: onCategories,
                child: const Text('Quản lý danh mục'),
              ),
          ],
        );
        final header =
            constraints.maxWidth >= (onImport == null ? 850 : 1030) &&
                MediaQuery.textScalerOf(context).scale(14) <= 16
            ? Row(
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 16),
                  actions,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [title, const SizedBox(height: 12), actions],
              );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            if (onAdd != null && !hasBulkHide)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Chưa hỗ trợ chọn/xóa hàng loạt. Dùng Sửa sản phẩm hoặc Thao tác ở từng dòng.',
                  style: TextStyle(fontSize: 12, color: productMuted),
                ),
              ),
          ],
        );
      },
    ),
  );

  Widget _action(
    String label,
    String asset,
    double width,
    double height,
    Color color, {
    VoidCallback? onPressed,
  }) => Tooltip(
    message: onPressed == null
        ? 'Chưa hỗ trợ thao tác này. Dùng thao tác của từng sản phẩm.'
        : label,
    child: FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        disabledBackgroundColor: const Color(0xFFE5E7EB),
        backgroundColor: color,
        foregroundColor: const Color(0xFF523A30),
        disabledForegroundColor: productMuted,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: productAsset(asset, width, height),
      label: Text(
        label,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
    ),
  );
}
