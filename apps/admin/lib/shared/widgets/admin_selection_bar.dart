import 'package:flutter/material.dart';

import 'admin_list_styles.dart';

/// Keeps selection actions separate from the table headings and row content.
class AdminSelectionBar extends StatelessWidget {
  const AdminSelectionBar({
    super.key,
    required this.summary,
    required this.actions,
    required this.onClear,
    this.hint,
  });
  final String summary;
  final List<Widget> actions;
  final VoidCallback? onClear;
  final String? hint;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: const BoxDecoration(
      color: Color(0xFFF9FAFB),
      border: Border(bottom: BorderSide(color: adminListBorder)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 24,
          runSpacing: 12,
          children: [
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  summary,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w600,
                    color: adminListInk,
                  ),
                ),
              ),
            ),
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                ...actions,
                TextButton(onPressed: onClear, child: const Text('Bỏ chọn')),
              ],
            ),
          ],
        ),
        if (hint != null) ...[
          const SizedBox(height: 8),
          Text(
            hint!,
            style: const TextStyle(
              color: adminListMuted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ],
    ),
  );
}
