import 'package:flutter/material.dart';

import 'admin_styles.dart';

class AdminHeader extends StatelessWidget {
  const AdminHeader({super.key, this.onMenu, this.live = false});
  final VoidCallback? onMenu;
  final bool live;
  @override
  Widget build(BuildContext context) {
    if (live) {
      return onMenu == null
          ? const SizedBox.shrink()
          : Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: 'Mở menu quản trị',
                onPressed: onMenu,
                icon: const Icon(Icons.menu, color: adminText),
              ),
            );
    }
    return Container(
      constraints: const BoxConstraints(minHeight: 68),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: adminDivider)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 1),
            blurRadius: 2,
          ),
        ],
      ),
      child: Row(
        children: [
          if (onMenu != null)
            IconButton(
              tooltip: 'Mở menu quản trị',
              onPressed: onMenu,
              icon: const Icon(Icons.menu, color: adminText),
            ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: EdgeInsets.only(left: onMenu == null ? 16 : 0),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 512),
                  child: Material(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFFE5E7EB)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            adminAsset('imgIcon', 17.054, 17.054),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'Tìm kiếm toàn hệ thống chưa hỗ trợ',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: adminText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          adminUnavailableIcon(
            'Thông báo',
            adminAsset('imgContainer9', 15.197, 19.5),
          ),
          adminUnavailableIcon(
            'Đổi giao diện',
            adminAsset('imgContainer10', 17.96, 17.955),
          ),
        ],
      ),
    );
  }
}
