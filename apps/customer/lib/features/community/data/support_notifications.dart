import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../app/customer_scope.dart';
import '../../../shared/data/customer_api.dart';

class SupportInbox extends ChangeNotifier {
  SupportInbox(this.store, {CustomerApi? api}) : _api = api;
  final LenlabStore store;
  CustomerApi? _api;
  CustomerApi get api => _api ??= CustomerApi(store);
  int count = 0;
  bool disposed = false;
  CustomerSessionStamp? refreshActor;
  CustomerSessionStamp? actor;

  void sessionChanged() {
    if (actor != null && store.isCurrentSession(actor!)) return;
    actor = store.captureSession();
    count = 0;
    notifyListeners();
    refresh();
  }

  Future<void> refresh() async {
    if (disposed ||
        (refreshActor != null && store.isCurrentSession(refreshActor!)) ||
        !store.signedIn ||
        store.repository is MockLenlabRepository)
      return;
    final stamp = store.captureSession();
    refreshActor = stamp;
    try {
      final data = await api.request('/support/unread-count') as Map;
      if (disposed || !store.isCurrentSession(stamp)) return;
      count = (data['count'] as num?)?.toInt().clamp(0, 2147483647) ?? 0;
      notifyListeners();
    } catch (_) {
      // Keep the last known count during a temporary disconnection.
    } finally {
      if (identical(refreshActor, stamp)) refreshActor = null;
    }
  }

  Future<void> read(List<dynamic> messages) async {
    final stamp = store.captureSession();
    final ids = messages
        .where(
          (row) =>
              row is Map &&
              row['sender_type'] == 'admin' &&
              row['customer_read_at'] == null,
        )
        .map((row) => row['id'])
        .whereType<String>()
        .toList();
    for (var start = 0; start < ids.length; start += 100) {
      if (disposed || !store.isCurrentSession(stamp)) return;
      await api.request(
        '/support/read',
        method: 'PATCH',
        body: {'ids': ids.skip(start).take(100).toList()},
      );
    }
    if (!disposed && store.isCurrentSession(stamp)) await refresh();
  }

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

class SupportNotifications extends StatefulWidget {
  const SupportNotifications({super.key, required this.child});
  final Widget child;
  @override
  State<SupportNotifications> createState() => _SupportNotificationsState();
}

class _SupportNotificationsState extends State<SupportNotifications>
    with WidgetsBindingObserver {
  SupportInbox? inbox;
  Timer? timer;
  bool foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = CustomerScope.of(context);
    if (inbox != null && identical(inbox!.store, store)) return;
    inbox?.store.removeListener(changed);
    inbox?.dispose();
    inbox = SupportInbox(store);
    store.addListener(changed);
    scheduleMicrotask(changed);
    timer?.cancel();
    if (store.repository is! MockLenlabRepository) {
      timer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (foreground) inbox?.refresh();
      });
    }
  }

  void changed() {
    if (mounted) inbox?.sessionChanged();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground) inbox?.refresh();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    inbox?.store.removeListener(changed);
    inbox?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SupportNotificationScope(inbox: inbox!, child: widget.child);
}

class SupportNotificationScope extends InheritedNotifier<SupportInbox> {
  const SupportNotificationScope({
    super.key,
    required SupportInbox inbox,
    required super.child,
  }) : super(notifier: inbox);
  static SupportInbox? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<SupportNotificationScope>()
      ?.notifier;
}

class SupportUnreadBadge extends StatelessWidget {
  const SupportUnreadBadge({
    super.key,
    required this.child,
    this.enabled = true,
  });
  final Widget child;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final count = SupportNotificationScope.maybeOf(context)?.count ?? 0;
    return Badge(
      isLabelVisible: enabled && count > 0,
      backgroundColor: const Color(0xFFB3261E),
      textColor: Colors.white,
      label: Text(count > 99 ? '99+' : '$count'),
      child: child,
    );
  }
}
