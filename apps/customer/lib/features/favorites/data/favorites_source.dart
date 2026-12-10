import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../shared/data/customer_api.dart';

/// Account-scoped API adapter; the existing Store remains the UI state owner.
class FavoritesSource {
  FavoritesSource(this.store, {CustomerApi? api})
    : api = api ?? CustomerApi(store);
  final LenlabStore store;
  final CustomerApi api;
  static final _sources = Expando<FavoritesSource>();
  static FavoritesSource of(LenlabStore store) =>
      _sources[store] ??= FavoritesSource(store);
  int generation = -1;
  int readVersion = 0;
  Future<void>? loading;
  final writes = <String, Future<void>>{};

  Future<void> load({bool refresh = false}) {
    store.requireCustomer();
    if (store.repository is MockLenlabRepository) return Future.value();
    if (generation != store.sessionGeneration) {
      generation = store.sessionGeneration;
      loading = null;
      writes.clear();
    }
    if (!refresh && loading != null) return loading!;
    final actor = store.captureSession();
    final version = ++readVersion;
    final pending = List.of(writes.values);
    final request = () async {
      await Future.wait(pending);
      store.requireSession(actor);
      final data = await api.request('/users/me/favorites');
      store.requireSession(actor);
      if (data is! Map ||
          data['productIds'] is! List ||
          (data['productIds'] as List).any((id) => id is! String)) {
        throw const RepositoryException('Dữ liệu yêu thích không hợp lệ.');
      }
      if (version == readVersion) {
        store.replaceFavorites((data['productIds'] as List).cast<String>());
      }
    }();
    loading = request;
    // Failed reads can be retried; never turn an API error into an empty list.
    request.then(
      (_) {},
      onError: (Object _, StackTrace __) {
        if (identical(loading, request)) loading = null;
      },
    );
    return request;
  }

  Future<void> setSaved(String id, bool saved) {
    store.requireCustomer();
    final actor = store.captureSession();
    if (generation != store.sessionGeneration) {
      generation = store.sessionGeneration;
      loading = null;
      writes.clear();
    }
    if (writes[id] case final pending?) return pending;
    // Capture the read before registering this write to avoid waiting on itself.
    final ready = load();
    final request = () async {
      await ready;
      store.requireSession(actor);
      if (store.repository is! MockLenlabRepository) {
        await api.request(
          '/users/me/favorites/${Uri.encodeComponent(id)}',
          method: saved ? 'PUT' : 'DELETE',
        );
      }
      store.requireSession(actor);
      final ids = {...store.favorites};
      if (saved) {
        ids.add(id);
      } else {
        ids.remove(id);
      }
      store.replaceFavorites(ids);
    }();
    writes[id] = request;
    request.then(
      (_) {
        if (identical(writes[id], request)) writes.remove(id);
      },
      onError: (Object _, StackTrace __) {
        if (identical(writes[id], request)) writes.remove(id);
      },
    );
    return request;
  }
}
