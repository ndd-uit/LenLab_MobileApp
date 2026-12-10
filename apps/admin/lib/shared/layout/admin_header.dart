import 'package:flutter/material.dart';

import 'admin_styles.dart';

class AdminHeader extends StatelessWidget {
  const AdminHeader({super.key, this.onMenu, this.live = false});
  final VoidCallback? onMenu;
  final bool live;
  @override
  Widget build(BuildContext context) => onMenu == null
      ? const SizedBox(width: double.infinity, height: 0)
      : Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            tooltip: 'Mở menu quản trị',
            onPressed: onMenu,
            icon: const Icon(Icons.menu, color: adminText),
          ),
        );
}
