import '../../../../shared/widgets/admin_list_styles.dart';

import 'package:flutter/material.dart';

import '../../data/admin_customer.dart';

Future<bool?> confirmCustomerStatus(
  BuildContext context,
  AdminCustomer customer, {
  required bool blocked,
}) {
  final action = blocked ? 'Khóa tài khoản' : 'Mở khóa tài khoản';
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      titlePadding: adminDialogTitlePadding,
      contentPadding: adminDialogContentPadding,
      actionsPadding: adminDialogActionsPadding,
      title: Text('$action?'),
      content: Text(
        blocked
            ? '${customer.name} sẽ mất quyền truy cập bằng tài khoản này cho đến khi được mở khóa.'
            : '${customer.name} sẽ đăng nhập lại được.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
}
