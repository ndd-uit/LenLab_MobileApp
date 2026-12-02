import 'package:flutter/material.dart';

/// The bulk command does not exist yet. Keep its state visibly disabled.
class UnavailableBulkCheckbox extends StatelessWidget {
  const UnavailableBulkCheckbox({super.key});
  @override
  Widget build(BuildContext context) => const Tooltip(
    message: 'Chưa hỗ trợ chọn hàng loạt. Dùng thao tác của từng dòng.',
    child: Center(
      child: Checkbox(
        value: false,
        onChanged: null,
        semanticLabel: 'Chọn hàng loạt chưa hỗ trợ',
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        side: BorderSide(color: Color(0xFFD1D5DB)),
      ),
    ),
  );
}
