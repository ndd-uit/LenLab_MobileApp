import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/features/orders/data/api_order_source.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class _Auth implements CustomerAuthSource {
  @override
  Future<CustomerIdentity> signIn({
    required String identity,
    required String password,
  }) async =>
      const CustomerIdentity(id: 'u1', name: 'Test', accessToken: 'token');
  @override
  Future<CustomerIdentity> register({
    required String name,
    required String identity,
    required String password,
  }) => signIn(identity: identity, password: password);
}

void main() {
  test('loads authenticated order with historical item price', () async {
    final store = LenlabStore(authSource: _Auth());
    await store.signIn(identity: 'x', password: 'x');
    final api = ApiOrders(
      store,
      baseUrl: 'http://test/api',
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer token');
        return http.Response(
          jsonEncode([
            {
              'id': 'o1',
              'order_code': 'WOOL-TEST',
              'display_code': 'LEN-000123',
              'status': 'delivered',
              'payment_status': 'cod',
              'recipient_name': 'Test',
              'phone': '0900',
              'address': 'Hanoi',
              'shipping_fee': 30000,
              'discount': 0,
              'own_reviews': [
                {'product_id': 'p1'},
              ],
              'order_items': [
                {
                  'product_id': 'p1',
                  'quantity': 2,
                  'unit_price': 100,
                  'variant': 'standard',
                  'products': {'name': 'Product', 'price': 999},
                },
              ],
            },
          ]),
          200,
        );
      }),
    );
    final order = (await ApiOrderListSource(api).load()).single;
    expect(order.displayCode, 'LEN-000123');
    expect(order.id, 'o1');
    expect(order.orderCode, 'WOOL-TEST');
    expect(order.state, OrderState.delivered);
    expect(order.lines.single.product.price, 100);
    expect(order.address.full, 'Hanoi');
    expect(store.hasReviewed(order.id, 'p1'), isTrue);
    expect(store.canReviewOrder(order), isFalse);
    store.dispose();
  });
}
