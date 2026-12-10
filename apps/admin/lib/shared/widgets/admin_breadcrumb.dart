import 'package:flutter/material.dart';

import '../layout/admin_styles.dart';

class AdminBreadcrumb extends StatelessWidget {
  const AdminBreadcrumb({
    super.key,
    required this.parent,
    required this.current,
    required this.onParent,
    this.parentKey,
  });
  final String parent, current;
  final VoidCallback? onParent;
  final Key? parentKey;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      TextButton(
        key: parentKey,
        onPressed: onParent,
        style: TextButton.styleFrom(
          foregroundColor: adminText,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          minimumSize: const Size(44, 44),
          textStyle: const TextStyle(
            fontFamily: 'packages/lenlab_shared/Inter',
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        child: Text(parent),
      ),
      const ExcludeSemantics(
        child: Icon(
          Icons.chevron_right_rounded,
          size: 16,
          color: Color(0xFF6B7280),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          current,
          style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
        ),
      ),
    ],
  );
}
