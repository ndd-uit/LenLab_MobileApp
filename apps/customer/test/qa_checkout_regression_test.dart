import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/cart/data/api_cart.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';
import 'package:lenlab_customer/features/checkout/data/api_checkout.dart';
import 'package:lenlab_customer/features/checkout/presentation/payment_method_page.dart';
import 'package:lenlab_customer/features/checkout/presentation/widgets/order_review_address.dart';
import 'package:lenlab_customer/features/community/data/support_notifications.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  testWidgets(
    'opening and exiting direct review twice keeps a three-item cart intact',
    (tester) async {
      final store = LenlabStore(
        repository: MockLenlabRepository(latency: Duration.zero),
      )..signedIn = true;
      addTearDown(store.dispose);
      final p = Product(
        id: 'hat',
        name: 'Mũ',
        image: '',
        price: 66000,
        category: '',
      );
      store.cart
        ..clear()
        ..add(CartLine(p, quantity: 3, variant: 'Xanh'));
      store.checkoutNote = 'cart only';
      await tester.pumpWidget(
        CustomerScope(
          store: store,
          child: MaterialApp(
            theme: P2.theme(),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PaymentMethodPage(
                        overview: true,
                        addressSource: _Addresses(),
                        direct: CartLine(p, variant: 'Xanh'),
                      ),
                    ),
                  ),
                  child: const Text('Mua ngay'),
                ),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('Mua ngay'));
        await tester.pumpAndSettle();
        expect(find.text('x1'), findsOneWidget);
        expect(find.text('x3'), findsNothing);
        expect(find.text('cart only'), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(store.cart.single.quantity, 3);
        expect(store.checkoutNote, 'cart only');
      }
    },
  );
  test(
    'cart checkout sends only its own note, including after rejection',
    () async {
      final store = LenlabStore(
        repository: MockLenlabRepository(latency: Duration.zero),
        authSource: MockCustomerAuthSource(
          latency: Duration.zero,
          accounts: const [
            CustomerIdentity(
              id: mockCustomerAId,
              name: 'QA',
              email: 'qa@example.test',
              accessToken: 'test-token',
            ),
          ],
        ),
      );
      addTearDown(store.dispose);
      await store.signIn(identity: 'qa@example.test', password: 'test');
      store.deliveryAddress = const Address(ownerId: mockCustomerAId);
      var fail = true;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/cart')) {
          return http.Response(
            jsonEncode({
              'lines': [
                {
                  'id': 'unavailable',
                  'productId': 'gone',
                  'quantity': 3,
                  'variant': 'M',
                  'available': false,
                  'product': {'name': 'Sold out', 'price': 90000},
                },
                {
                  'id': 'cart-1',
                  'productId': 'sweater',
                  'quantity': 1,
                  'variant': 'Tiêu chuẩn',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        expect(
          (jsonDecode(request.body)['items'] as List).single['id'],
          'cart-1',
        );
        expect(jsonDecode(request.body)['note'], 'Gift wrap');
        return http.Response(
          jsonEncode(
            fail
                ? {'message': 'Try again'}
                : {
                    'order': {'id': 'order-1'},
                  },
          ),
          fail ? 409 : 201,
        );
      });
      await http.runWithClient(() => ApiCart.of(store).load(), () => client);
      expect(store.cart.first.product.name, 'Sold out');
      store.toggleCartLine(store.cart.first);
      expect(store.checkoutLines.single.product.id, 'sweater');
      final checkout = ApiCheckout(store, client: client);
      await expectLater(
        checkout.submit(ApiCheckout.requestId(), 'cod', orderNote: 'Gift wrap'),
        throwsA(isA<RepositoryException>()),
      );
      expect(store.checkoutNote, isEmpty);
      fail = false;
      await checkout.submit(
        ApiCheckout.requestId(),
        'bankTransfer',
        orderNote: 'Gift wrap',
      );
      expect(store.checkoutNote, isEmpty);
    },
  );

  test(
    'direct checkout buys one without consuming the same three in cart',
    () async {
      final store = LenlabStore(
        repository: MockLenlabRepository(latency: Duration.zero),
        authSource: MockCustomerAuthSource(
          latency: Duration.zero,
          accounts: const [
            CustomerIdentity(
              id: mockCustomerAId,
              name: 'QA',
              email: 'qa@example.test',
              accessToken: 'test-token',
            ),
          ],
        ),
      );
      addTearDown(store.dispose);
      await store.signIn(identity: 'qa@example.test', password: 'test');
      store.deliveryAddress = const Address(ownerId: mockCustomerAId);
      final p = Product(
        id: 'hat',
        name: 'Mũ',
        image: '',
        price: 66000,
        category: '',
        variants: const [
          ProductVariant(id: 'hat-green', name: 'Xanh', price: 66000, stock: 3),
        ],
      );
      store.cart
        ..clear()
        ..add(CartLine(p, quantity: 3, variant: 'Xanh'));
      store.checkoutNote = 'Giỏ cũ';
      final client = MockClient((request) async {
        expect(request.url.path, endsWith('/orders'));
        final body = jsonDecode(request.body);
        expect(body['items'], isNull);
        expect(body['direct'], {
          'id': 'hat-green',
          'quantity': 1,
          'unitPrice': 66000,
        });
        expect(body['note'], '');
        expect(body['voucherCode'], isNull);
        return http.Response('{"order":{"id":"new"}}', 201);
      });
      await ApiCheckout(store, client: client).submit(
        ApiCheckout.requestId(),
        'cod',
        direct: CartLine(p, variant: 'Xanh'),
      );
      expect(store.cart.single.quantity, 3);
      expect(store.checkoutNote, 'Giỏ cũ');
    },
  );

  testWidgets(
    'merged overview refreshes default and does not reuse a previous order note',
    (tester) async {
      final store = LenlabStore(
        repository: MockLenlabRepository(latency: Duration.zero),
      )..signedIn = true;
      addTearDown(store.dispose);
      store.deliveryAddress = const Address(
        ownerId: mockCustomerAId,
        id: 'old',
        name: 'Old',
      );
      store.checkoutNote = 'Gift wrap';
      await tester.pumpWidget(
        CustomerScope(
          store: store,
          child: MaterialApp(
            theme: P2.theme(),
            home: PaymentMethodPage(
              overview: true,
              addressSource: _Addresses(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(store.deliveryAddress?.id, 'default-now');
      expect(
        tester
            .widget<OrderReviewAddress>(find.byType(OrderReviewAddress))
            .address
            .name,
        'Updated',
      );
      expect(find.text('Tổng quan đơn hàng'), findsOneWidget);
      expect(find.text('Thanh toán'), findsOneWidget);
      final field = find.byKey(const ValueKey('order-note'));
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      await tester.enterText(field, 'First order only');
      await tester.pumpAndSettle();
      expect(store.checkoutNote, 'Gift wrap');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        CustomerScope(
          store: store,
          child: MaterialApp(
            theme: P2.theme(),
            home: PaymentMethodPage(
              overview: true,
              addressSource: _Addresses(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    },
  );

  test(
    'promotional display price belongs to the cheapest available variant',
    () async {
      final repository = ApiLenlabRepository(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'total': 1,
              'data': [
                {
                  'id': 'p',
                  'name': 'Yarn',
                  'price': 100000,
                  'status': 'active',
                  'product_images': [],
                  'product_variants': [
                    {
                      'name': 'A',
                      'sku': 'A',
                      'stock': 5,
                      'price': 80000,
                      'old_price': 100000,
                    },
                    {
                      'name': 'B',
                      'sku': 'B',
                      'stock': 5,
                      'price': 120000,
                      'old_price': 150000,
                    },
                  ],
                },
              ],
            }),
            200,
          ),
        ),
      );
      final product = (await repository.products()).single;
      expect(product.price, 80000);
      expect(product.oldPrice, 100000);
      expect(product.variants.last.oldPrice, 150000);
    },
  );

  testWidgets('support badge caps at 99+ and clears on account change', (
    tester,
  ) async {
    final store = LenlabStore()..signedIn = true;
    addTearDown(store.dispose);
    final inbox = SupportInbox(store)..count = 105;
    addTearDown(inbox.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SupportNotificationScope(
          inbox: inbox,
          child: const Scaffold(
            body: SupportUnreadBadge(child: Icon(Icons.headset_mic)),
          ),
        ),
      ),
    );
    expect(find.text('99+'), findsOneWidget);
    store.logout();
    inbox.sessionChanged();
    await tester.pump();
    expect(find.text('99+'), findsNothing);
  });
}

class _Addresses implements CheckoutAddressSource {
  @override
  Future<AddressOptions> load() async => const AddressOptions(
    regions: {},
    saved: [
      Address(
        id: 'other',
        ownerId: mockCustomerAId,
        name: 'Other',
        isDefault: false,
      ),
      Address(id: 'default-now', ownerId: mockCustomerAId, name: 'Updated'),
    ],
  );
  @override
  Future<void> save(Address address, {Address? replacing}) async {}
}
