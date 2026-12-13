import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

/// Keep only IDs. Prices and availability always come from the catalog.
class RecentProducts extends ValueNotifier<List<String>> {
  RecentProducts._(this.session) : super(const []) {
    if (session.userId != null) _pending = _restore();
  }

  final CustomerSessionStamp session;
  static final _history = Expando<RecentProducts>();
  static const _storage = FlutterSecureStorage();
  Future<void> _pending = Future.value();
  String get _key => 'lenlab.recent.${session.userId}';

  static RecentProducts of(LenlabStore store) {
    final previous = _history[store];
    if (previous != null && store.isCurrentSession(previous.session)) {
      return previous;
    }
    return _history[store] = RecentProducts._(store.captureSession());
  }

  void record(String id) {
    if (id.isEmpty || value.firstOrNull == id) return;
    value = {id, ...value}.take(8).toList();
    if (session.userId == null) return;
    _pending = _pending.then((_) async {
      try {
        await _storage.write(key: _key, value: jsonEncode(value));
      } catch (_) {
        // Storage can be unavailable in private browsing. Keep this session.
      }
    });
  }

  Future<void> _restore() async {
    try {
      final stored = await _storage.read(key: _key);
      if (stored == null) return;
      final ids = (jsonDecode(stored) as List).whereType<String>();
      value = {...value, ...ids}.take(8).toList();
    } catch (_) {
      // A damaged cache should never block browsing.
    }
  }
}
