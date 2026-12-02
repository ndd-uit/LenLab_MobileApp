import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';

void main() {
  test('loads product details and stock from API', () async {
    final repo = ApiLenlabRepository(
      baseUrl: 'http://test/api',
      client: MockClient((request) async {
        final data = {
          'data': [
            {
              'id': 'p1',
              'name': 'Test',
              'price': 100,
              'old_price': 150,
              'detail': 'Cotton',
              'status': 'active',
              'categories': {'name': 'Yarn'},
              'product_variants': [
                {'name': 'Tiêu chuẩn', 'sku': 'SKU', 'price': 100, 'stock': 3},
              ],
              'product_images': [],
            },
          ],
          'total': 1,
        };
        return http.Response(
          jsonEncode(data),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final products = await repo.products();
    expect(products.single.id, 'p1');
    expect(products.single.stock, 3);
    expect(products.single.oldPrice, 150);
    expect(products.single.detail, 'Cotton');
    expect(products.single.sku, 'SKU');
    expect(products.single.variants.single.price, 100);
  });
}
