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
  test(
    'successful API order consumes its note; a rejected request preserves it',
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
      store.checkoutNote = 'Gift wrap';
      final checkout = ApiCheckout(store, client: client);
      await expectLater(
        checkout.submit(ApiCheckout.requestId(), 'cod'),
        throwsA(isA<RepositoryException>()),
      );
      expect(store.checkoutNote, 'Gift wrap');
      fail = false;
      await checkout.submit(ApiCheckout.requestId(), 'bankTransfer');
      expect(store.checkoutNote, isEmpty);
    },
  );

  testWidgets(
    'merged overview refreshes the saved default and retains totals and note',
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
      expect(store.checkoutNote, 'Gift wrap');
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
