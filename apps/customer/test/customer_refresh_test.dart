import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/home/presentation/home_page.dart';
import 'package:lenlab_customer/features/catalog/presentation/catalog_page.dart';
import 'package:lenlab_customer/features/products/presentation/product_detail_route.dart';
import 'package:lenlab_customer/features/orders/presentation/order_list_page.dart';
import 'package:lenlab_customer/features/orders/presentation/order_detail_page.dart';
import 'package:lenlab_customer/features/vouchers/presentation/voucher_page.dart';
import 'package:lenlab_customer/features/reviews/presentation/reviews_page.dart';
import 'package:lenlab_customer/features/address_book/presentation/address_book_page.dart';
import 'package:lenlab_customer/features/profile/presentation/profile_page.dart';
import 'package:lenlab_customer/features/cart/presentation/cart_page.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';
import 'package:lenlab_customer/shared/widgets/customer_refresh.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class CountingRepository extends MockLenlabRepository {
  CountingRepository() : super(latency: Duration.zero);
  final counts = <String, int>{};
  @override
  Future<void> operation(String name) async {
    counts.update(name, (value) => value + 1, ifAbsent: () => 1);
    await super.operation(name);
  }
}

class RefreshAuth implements CustomerAuthSource {
  @override
  Future<CustomerIdentity> signIn({
    required String identity,
    required String password,
  }) async => const CustomerIdentity(
    id: 'buyer',
    name: 'Test',
    accessToken: 'test-token',
  );
  @override
  Future<CustomerIdentity> register({
    required String name,
    required String identity,
    required String password,
  }) => signIn(identity: identity, password: password);
}

Future<void> pull(WidgetTester tester) async {
  final scroll = find
      .byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      )
      .first;
  await tester.drag(scroll, const Offset(0, 400));
  await tester.pumpAndSettle();
}

Widget app(LenlabStore store, Widget child) => CustomerScope(
  store: store,
  child: MaterialApp(theme: P2.theme(), home: child),
);

void main() {
  testWidgets('short lists remain bounded after a fast upward swipe', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerRefresh(
            onRefresh: () async {},
            child: const SingleChildScrollView(
              child: SizedBox(height: 120, child: Text('Short list')),
            ),
          ),
        ),
      ),
    );
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    expect(
      position.pixels,
      inInclusiveRange(position.minScrollExtent, position.maxScrollExtent),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'API cart pull gets fresh quantity/price and preserves unchecked lines',
    (tester) async {
      var reads = 0;
      var quantity = 1;
      var price = 10000;
      await http.runWithClient(
        () async {
          final store = LenlabStore(
            repository: ApiLenlabRepository(baseUrl: 'http://test/api'),
            authSource: RefreshAuth(),
          );
          addTearDown(store.dispose);
          await store.signIn(identity: 'buyer', password: 'test');
          await tester.pumpWidget(app(store, const CartPage()));
          await tester.pumpAndSettle();
          expect(reads, 1);
          store.toggleCartLine(store.cart.single);
          expect(store.checkoutLines, isEmpty);
          quantity = 2;
          price = 12000;
          await pull(tester);
          expect(reads, 2);
          expect(store.cart.single.quantity, 2);
          expect(store.cart.single.product.price, 12000);
          expect(store.isCartLineSelected(store.cart.single), isFalse);
          expect(store.checkoutLines, isEmpty);
          expect(tester.takeException(), isNull);
        },
        () => MockClient((request) async {
          final Object body;
          if (request.url.path.endsWith('/cart')) {
            reads++;
            body = {
              'lines': [
                {
                  'id': 'line-1',
                  'productId': 'p1',
                  'quantity': quantity,
                  'variant': 'L',
                  'product': {'price': price},
                },
              ],
            };
          } else {
            body = {
              'total': 1,
              'data': [
                {
                  'id': 'p1',
                  'name': 'Test product',
                  'price': price,
                  'status': 'active',
                  'product_variants': [
                    {'name': 'L', 'price': price, 'stock': 10},
                  ],
                },
              ],
            };
          }
          return http.Response.bytes(
            utf8.encode(jsonEncode(body)),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
    },
  );

  for (final scenario in <(String, Widget Function(LenlabStore))>[
    ('products', (_) => const HomePage()),
    ('products', (_) => const CatalogPage()),
    ('products', (_) => const ProductDetailRoute(productId: 'merino')),
    ('orderList', (_) => const OrderListPage()),
    ('orderDetail', (store) => OrderDetailPage(orderId: store.orders.first.id)),
    ('vouchers', (_) => const VoucherPage()),
    ('reviews', (_) => const ReviewsPage(productId: 'merino')),
    ('addressBook', (_) => const AddressBookPage()),
    ('profile', (_) => const ProfilePage()),
  ]) {
    testWidgets(
      'pull reloads ${scenario.$2} from its source without changing the cart or voucher',
      (tester) async {
        final repo = CountingRepository();
        final store = LenlabStore(repository: repo)
          ..signedIn = true
          ..coupon = 'LEN50';
        addTearDown(store.dispose);
        final page = scenario.$2(store);
        await tester.pumpWidget(app(store, page));
        await tester.pumpAndSettle();
        final before = repo.counts[scenario.$1] ?? 0;
        expect(before, greaterThan(0));
        final selected = store.checkoutLines.map((line) => line.key).toList();
        final subtotal = store.checkoutSubtotal;
        await pull(tester);
        expect(repo.counts[scenario.$1], greaterThan(before));
        expect(store.coupon, 'LEN50');
        expect(store.checkoutLines.map((line) => line.key).toList(), selected);
        expect(store.checkoutSubtotal, subtotal);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final fail in [false, true]) {
    testWidgets('empty/error orders remain pullable and recover: error=$fail', (
      tester,
    ) async {
      final repo = CountingRepository();
      final store = LenlabStore(repository: repo)..signedIn = true;
      addTearDown(store.dispose);
      store.orders.clear();
      if (fail) repo.failNext('orderList');
      await tester.pumpWidget(app(store, const OrderListPage()));
      await tester.pumpAndSettle();
      expect(
        find.text(
          fail
              ? 'Không thể tải danh sách đơn hàng'
              : 'Bạn chưa có đơn hàng nào',
        ),
        findsOneWidget,
      );
      await pull(tester);
      expect(repo.counts['orderList'], 2);
      expect(find.text('Bạn chưa có đơn hàng nào'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'catalog refresh retains entered search and empty results stay pullable',
    (tester) async {
      final repo = CountingRepository();
      final store = LenlabStore(repository: repo);
      addTearDown(store.dispose);
      await tester.pumpWidget(app(store, const CatalogPage()));
      await tester.pumpAndSettle();
      final field = find.byType(TextField).first;
      await tester.enterText(field, 'no-matching-product');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await pull(tester);
      expect(
        tester.widget<TextField>(field).controller!.text,
        'no-matching-product',
      );
      expect(find.text('Không có kết quả'), findsOneWidget);
      expect(repo.counts['products'], 2);
    },
  );

  testWidgets('deduplicates in-flight reloads and finishes after errors', (
    tester,
  ) async {
    final response = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerRefresh(
            onRefresh: () {
              calls++;
              return response.future;
            },
            child: const CustomerRefreshMessage(child: Text('Empty')),
          ),
        ),
      ),
    );
    final indicator = tester.widget<RefreshIndicator>(
      find.byType(RefreshIndicator),
    );
    final first = indicator.onRefresh();
    final second = indicator.onRefresh();
    expect(calls, 1);
    response.completeError(const RepositoryException('offline'));
    await Future.wait([first, second]);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('drops a response from the previous session, including Guest', (
    tester,
  ) async {
    final store = LenlabStore(repository: CountingRepository());
    addTearDown(store.dispose);
    late BuildContext pageContext;
    await tester.pumpWidget(
      app(
        store,
        Builder(
          builder: (context) {
            pageContext = context;
            return const SizedBox();
          },
        ),
      ),
    );
    final response = Completer<String>();
    final pending = customerReload(pageContext, () => response.future);
    final assertion = expectLater(pending, throwsA(isA<RepositoryException>()));
    store.signedIn = true;
    response.complete('old guest data');
    await assertion;
  });
}
