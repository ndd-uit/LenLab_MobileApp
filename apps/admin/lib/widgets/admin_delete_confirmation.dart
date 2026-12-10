import '../shared/widgets/admin_list_styles.dart';

import 'package:flutter/material.dart';

Future<bool> confirmAdminDelete(
  BuildContext context, {
  required String title,
  required String description,
  required bool Function() isCurrentSession,
  required Future<void> Function() delete,
  String confirmLabel = 'Xóa',
  String busyLabel = 'Đang xóa…',
  String failureLabel = 'Không xóa được. Hãy tải lại danh sách.',
}) async {
  var busy = false;
  String? error;
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => StatefulBuilder(
          builder: (context, update) => PopScope(
            canPop: !busy,
            child: AlertDialog(
              titlePadding: adminDialogTitlePadding,
              contentPadding: adminDialogContentPadding,
              actionsPadding: adminDialogActionsPadding,
              title: Text(title),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(description),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  child: const Text('Hủy'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: adminDanger,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: busy
                      ? null
                      : () async {
                          if (busy) return;
                          if (!isCurrentSession()) {
                            Navigator.pop(context);
                            return;
                          }
                          update(() {
                            busy = true;
                            error = null;
                          });
                          final route = ModalRoute.of(context)!;
                          void close(bool result) {
                            if (route.isCurrent) {
                              route.navigator!.pop(result);
                            } else if (route.isActive) {
                              route.navigator!.removeRoute(route, result);
                            }
                          }

                          try {
                            await delete();
                            if (context.mounted) close(isCurrentSession());
                          } catch (failure) {
                            if (!context.mounted) return;
                            if (!isCurrentSession()) {
                              close(false);
                              return;
                            }
                            update(() {
                              busy = false;
                              error = failure is Exception
                                  ? failure.toString().replaceFirst(
                                      'Exception: ',
                                      '',
                                    )
                                  : failureLabel;
                            });
                          }
                        },
                  child: Text(busy ? busyLabel : confirmLabel),
                ),
              ],
            ),
          ),
        ),
      ) ??
      false;
}
