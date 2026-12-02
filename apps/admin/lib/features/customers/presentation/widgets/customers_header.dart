import 'package:flutter/material.dart';

import '../../../../shared/layout/admin_styles.dart';
import 'customer_styles.dart';

class CustomersHeader extends StatelessWidget {
  const CustomersHeader({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: adminListBorder)),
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
                    'Quản lý người dùng',
                    style: TextStyle(
                      fontSize: 24,
                      height: 32 / 24,
                      fontWeight: FontWeight.bold,
                      color: adminListInk,
                    ),
                  ),
                  Text(
                    'Chỉ xem thông tin người dùng; chưa hỗ trợ thêm, sửa hoặc khóa tài khoản.',
                    style: TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      color: adminListMuted,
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
            adminUnavailableIcon(
              'Đổi giao diện',
              customerAsset('imgContainer9', 17.96, 17.955),
            ),
            Tooltip(
              message: 'Thêm người dùng chưa triển khai trong bản chỉ đọc',
              child: FilledButton.icon(
                onPressed: null,
                style: FilledButton.styleFrom(
                  disabledBackgroundColor: adminDisabledBackground,
                  disabledForegroundColor: adminDisabledForeground,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: customerAsset('imgContainer10', 12.852, 9.352),
                label: const Text(
                  'Thêm người dùng',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                ),
              ),
            ),
          ],
        );
        return constraints.maxWidth >= 750 &&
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
      },
    ),
  );
}
