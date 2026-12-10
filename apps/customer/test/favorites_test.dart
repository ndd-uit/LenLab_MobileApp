import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/app/customer_app.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/shared/data/customer_api.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';
import 'package:lenlab_customer/features/favorites/data/favorites_source.dart';
import 'package:lenlab_customer/features/favorites/presentation/favorites_page.dart';
import 'package:lenlab_customer/features/favorites/presentation/favorite_button.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

Future<LenlabStore> apiStore() async {
  final store = LenlabStore(
    repository: ApiLenlabRepository(),
    authSource: MockCustomerAuthSource(
      latency: Duration.zero,
      accounts: const [
        CustomerIdentity(
          id: 'A',
          name: 'A',
          email: 'a@example.test',
          accessToken: 'token-a',
        ),
        CustomerIdentity(
          id: 'B',
          name: 'B',
          email: 'b@example.test',
          accessToken: 'token-b',
        ),
      ],
    ),
  );
  await store.signIn(identity: 'a@example.test', password: 'test');
  return store;
}

FavoritesSource sourceFor(
  LenlabStore store,
  Future<http.Response> Function(http.Request) handler,
) => FavoritesSource(
  store,
  api: CustomerApi(
    store,
    baseUrl: 'https://test/api',
    client: MockClient(handler),
  ),
);
http.Response ids(List<String> values) =>
    http.Response(jsonEncode({'productIds': values}), 200);

class FavoritesCatalog extends MockLenlabRepository {
  FavoritesCatalog(this.items);
  final List<Product> items;
  bool fail = false;
  @override
  Future<List<Product>> products() async {
    if (fail) throw const RepositoryException('Catalog unavailable');
    return items;
  }
}

void main() {
  testWidgets(
    'unavailable favorites stay saved but hidden, and available card opens current product',
    (tester) async {
      Product product(String id, {int stock = 1, bool published = true}) =>
          Product(
            id: id,
            name: id,
            price: 45000,
            image: '',
            category: '',
            stock: stock,
            published: published,
          );
      final repo = FavoritesCatalog([
        product('available'),
        product('sold-out', stock: 0),
        product('hidden', published: false),
      ]);
      final store = LenlabStore(repository: repo)..signedIn = true;
      addTearDown(store.dispose);
      store.replaceFavorites(['available', 'sold-out', 'hidden', 'deleted']);
      Product? opened;
      await tester.pumpWidget(
        CustomerScope(
          store: store,
          child: MaterialApp(
            home: const FavoritesPage(),
            onGenerateRoute: (settings) {
              opened = settings.arguments as Product;
              return MaterialPageRoute(
                builder: (_) =>
                    const Scaffold(body: Text('Current product detail')),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('available'), findsOneWidget);
      expect(find.text('sold-out'), findsNothing);
      expect(find.text('hidden'), findsNothing);
      expect(store.favorites.length, 4);
      await tester.tap(find.text('available'));
      await tester.pumpAndSettle();
      expect(opened!.id, 'available');
      expect(find.text('Current product detail'), findsOneWidget);
    },
  );
  testWidgets('catalog load failure shows retry and does not erase saved IDs', (
    tester,
  ) async {
    final repo = FavoritesCatalog([])..fail = true;
    final store = LenlabStore(repository: repo)..signedIn = true;
    addTearDown(store.dispose);
    store.replaceFavorites(['sold-out']);
    await tester.pumpWidget(
      CustomerScope(
        store: store,
        child: MaterialApp(theme: P2.theme(), home: const FavoritesPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải sản phẩm yêu thích'), findsOneWidget);
    expect(store.favorites, {'sold-out'});
    repo.fail = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Sản phẩm yêu thích hiện chưa có hàng'), findsOneWidget);
    expect(store.favorites, {'sold-out'});
  });
  test('API loads favorites and restores them in a new Store', () async {
    for (var i = 0; i < 2; i++) {
      final store = await apiStore();
      final source = sourceFor(store, (req) async {
        expect(req.headers['Authorization'], 'Bearer token-a');
        return ids(['p']);
      });
      await source.load();
      expect(store.favorites, {'p'});
      store.dispose();
    }
  });
  test('save/remove use explicit idempotent methods, keep cart and voucher unchanged', () async {
    final store = await apiStore();
    addTearDown(store.dispose);
    final methods = <String>[];
    final source = sourceFor(store, (req) async {
      methods.add(req.method);
      return req.method == 'GET' ? ids([]) : http.Response('{}', 200);
    });
    await source.setSaved('p', true);
    expect(store.favorites, {'p'});
    await source.setSaved('p', false);
    expect(store.favorites, isEmpty);
    expect(methods, ['GET', 'PUT', 'DELETE']);
    expect(store.cart, isEmpty);
    expect(store.coupon, isEmpty);
  });
  test('failed write keeps existing state and can retry', () async {
    final store = await apiStore();
    addTearDown(store.dispose);
    var fail = true;
    final source = sourceFor(
      store,
      (req) async => req.method == 'GET'
          ? ids(['p'])
          : http.Response('{}', fail ? 503 : 200),
    );
    await source.load();
    await expectLater(
      source.setSaved('p', false),
      throwsA(isA<RepositoryException>()),
    );
    expect(store.favorites, {'p'});
    fail = false;
    await source.setSaved('p', false);
    expect(store.favorites, isEmpty);
  });
  test(
    'failed read does not erase favorites or mark the cache loaded',
    () async {
      final store = await apiStore();
      addTearDown(store.dispose);
      store.replaceFavorites(['p']);
      var fail = true;
      final source = sourceFor(
        store,
        (_) async => fail ? http.Response('{}', 503) : ids(['q']),
      );
      await expectLater(source.load(), throwsA(isA<RepositoryException>()));
      expect(store.favorites, {'p'});
      fail = false;
      await source.load();
      expect(store.favorites, {'q'});
    },
  );
  test('duplicate writes share one request', () async {
    final store = await apiStore();
    addTearDown(store.dispose);
    final pending = Completer<http.Response>();
    var puts = 0;
    final source = sourceFor(store, (req) async {
      if (req.method == 'GET') return ids([]);
      puts++;
      return pending.future;
    });
    final a = source.setSaved('p', true), b = source.setSaved('p', true);
    expect(identical(a, b), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(puts, 1);
    pending.complete(http.Response('{}', 200));
    await Future.wait([a, b]);
    expect(store.favorites, {'p'});
  });
  for (final method in ['GET', 'PUT']) {
    test('late $method for A cannot overwrite B', () async {
      final store = await apiStore();
      addTearDown(store.dispose);
      final pending = Completer<http.Response>();
      final source = sourceFor(store, (req) async {
        if (req.headers['Authorization'] == 'Bearer token-b') return ids(['b']);
        return req.method == method ? pending.future : ids([]);
      });
      final old = method == 'GET' ? source.load() : source.setSaved('a', true);
      final assertion = expectLater(old, throwsA(isA<RepositoryException>()));
      await Future<void>.delayed(Duration.zero);
      store.logout();
      await store.signIn(identity: 'b@example.test', password: 'test');
      await source.load();
      pending.complete(method == 'GET' ? ids(['a']) : http.Response('{}', 200));
      await assertion;
      expect(store.favorites, {'b'});
    });
  }
  test('guest cannot read or write private favorites', () async {
    final store = LenlabStore();
    addTearDown(store.dispose);
    final source = FavoritesSource(store);
    expect(() => source.load(), throwsA(isA<RepositoryException>()));
    expect(
      () => source.setSaved('p', true),
      throwsA(isA<RepositoryException>()),
    );
  });
  testWidgets(
    'Profile opens favorites, remove updates empty state without cart changes',
    (tester) async {
      final store = LenlabStore(
        repository: MockLenlabRepository(latency: Duration.zero),
      )..signedIn = true;
      addTearDown(store.dispose);
      final product = (await tester.runAsync(
        () => store.repository.products(),
      ))!.first;
      store.replaceFavorites([product.id]);
      final count = store.cartCount;
      await tester.pumpWidget(
        CustomerApp(store: store, initialRoute: '/profile'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sản phẩm yêu thích'));
      await tester.pumpAndSettle();
      expect(find.text(product.name), findsOneWidget);
      await tester.tap(find.byTooltip('Bỏ yêu thích'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có sản phẩm yêu thích'), findsOneWidget);
      expect(store.cartCount, count);
    },
  );
  testWidgets('favorite button double tap toggles only once', (tester) async {
    final store = LenlabStore()..signedIn = true;
    addTearDown(store.dispose);
    await tester.pumpWidget(
      CustomerScope(
        store: store,
        child: const MaterialApp(
          home: Scaffold(body: FavoriteButton(productId: 'p')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final press = tester.widget<IconButton>(find.byType(IconButton)).onPressed!;
    press();
    press();
    await tester.pumpAndSettle();
    expect(store.favorites, {'p'});
  });
  testWidgets('favorites list supports narrow screen and large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = LenlabStore(
      repository: MockLenlabRepository(latency: Duration.zero),
    )..signedIn = true;
    addTearDown(store.dispose);
    store.replaceFavorites(
      (await tester.runAsync(() => store.repository.products()))!
          .take(2)
          .map((p) => p.id),
    );
    await tester.pumpWidget(
      CustomerScope(
        store: store,
        child: MaterialApp(theme: P2.theme(), home: const FavoritesPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FavoriteButton), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
  testWidgets('logout hides the private list', (tester) async {
    final store = LenlabStore()..signedIn = true;
    addTearDown(store.dispose);
    await tester.pumpWidget(
      CustomerApp(store: store, initialRoute: '/favorites'),
    );
    await tester.pumpAndSettle();
    store.logout();
    await tester.pumpAndSettle();
    expect(find.text('Chưa có sản phẩm yêu thích'), findsNothing);
    expect(find.text('Đăng nhập'), findsWidgets);
  });
}
