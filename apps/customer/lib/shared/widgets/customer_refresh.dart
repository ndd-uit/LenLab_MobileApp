import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../app/customer_scope.dart';

/// Drop an old session's response before it can replace page data.
Future<T> customerReload<T>(
  BuildContext context,
  Future<T> Function() load,
) async {
  final store = CustomerScope.of(context);
  final actor = store.captureSession();
  final value = await load();
  if (!store.isCurrentSession(actor)) {
    throw const RepositoryException('Phiên đã thay đổi. Vui lòng tải lại.');
  }
  return value;
}

/// Pull-to-refresh for existing page scrollables, including short/empty lists.
/// Each page owns its data and session checks; this widget owns the gesture.
class CustomerRefresh extends StatefulWidget {
  const CustomerRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.enabled = true,
  });
  final Future<void> Function() onRefresh;
  final Widget child;
  final bool enabled;

  @override
  State<CustomerRefresh> createState() => _CustomerRefreshState();
}

class _CustomerRefreshState extends State<CustomerRefresh> {
  Future<void>? pending;

  Future<void> refresh() {
    if (!widget.enabled || ModalRoute.of(context)?.isCurrent != true) {
      return Future.value();
    }
    return pending ??= Future.sync(widget.onRefresh)
        .catchError((Object _) {
          // The page keeps its error/retry UI; always finish the indicator.
        })
        .whenComplete(() => pending = null);
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: refresh,
    notificationPredicate: (notification) =>
        widget.enabled &&
        notification.depth == 0 &&
        notification.metrics.axis == Axis.vertical,
    child: ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(
        physics: AlwaysScrollableScrollPhysics(
          parent: ScrollConfiguration.of(context).getScrollPhysics(context),
        ),
      ),
      child: widget.child,
    ),
  );
}

/// Empty/error content still occupies a full pullable viewport.
class CustomerRefreshMessage extends StatelessWidget {
  const CustomerRefreshMessage({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: Center(
          child: Padding(padding: const EdgeInsets.all(24), child: child),
        ),
      ),
    ),
  );
}
