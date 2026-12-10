import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';
import 'package:lenlab_customer/features/catalog/presentation/widgets/catalog_product_card.dart';

void main() {
  test(
    'customer cover and first detail image follow the admin primary selection',
    () async {
      final repo = ApiLenlabRepository(
        baseUrl: 'https://example.test/api',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'total': 1,
              'data': [
                {
                  'id': 'p1',
                  'name': 'Yarn',
                  'price': 100,
                  'status': 'active',
                  'description': 'Soft yarn',
                  'detail': 'Cotton 100%',
                  'product_variants': [
                    {'name': 'Standard', 'stock': 2, 'price': 100},
                  ],
                  'product_images': [
                    {
                      'id': 'a',
                      'url': 'old',
                      'sort_order': 0,
                      'is_primary': false,
                    },
                    {
                      'id': 'b',
                      'url': 'cover',
                      'sort_order': 5,
                      'is_primary': true,
                    },
                    {
                      'id': 'c',
                      'url': 'extra',
                      'sort_order': 2,
                      'is_primary': false,
                    },
                  ],
                },
              ],
            }),
            200,
          ),
        ),
      );
      final product = (await repo.products()).single;
      expect(product.image, 'cover');
      expect(product.images, ['cover', 'old', 'extra']);
      expect(product.description, 'Soft yarn');
      expect(product.detail, 'Cotton 100%');
    },
  );
  for (final outOfStockCheap in [false, true]) {
    test(
      'catalog price follows purchasable variants, cheap out of stock: $outOfStockCheap',
      () async {
        final repo = ApiLenlabRepository(
          baseUrl: 'https://example.test/api',
          client: MockClient(
            (request) async => http.Response(
              jsonEncode({
                'data': [
                  {
                    'id': 'p1',
                    'name': 'Yarn',
                    'price': 999000,
                    'status': 'active',
                    'product_variants': [
                      {
                        'name': 'Small',
                        'sku': 'S-001',
                        'price': 80000,
                        'stock': outOfStockCheap ? 0 : 2,
                      },
                      {
                        'name': 'Large',
                        'sku': 'L-001',
                        'price': 120000,
                        'stock': 3,
                      },
                    ],
                    'product_images': [],
                  },
                ],
                'total': 1,
              }),
              200,
              headers: {'content-type': 'application/json'},
            ),
          ),
        );
        final p = (await repo.products()).single;
        expect(p.price, outOfStockCheap ? 120000 : 80000);
        expect(p.stock, outOfStockCheap ? 3 : 5);
        expect(
          CatalogProductCard(product: p).displayPrice,
          outOfStockCheap ? '120.000đ' : 'Từ 80.000đ',
        );
        expect(p.variants.last.price, 120000);
      },
    );
  }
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
