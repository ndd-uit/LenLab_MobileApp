import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/products/data/admin_products_source.dart';
import 'package:lenlab_admin/features/products/data/api_admin_products_source.dart';

void main() {
  test('uses server ids and omits unchanged stock, price and image', () async {
    final requests = <(String, String, Object?)>[];
    final api = AdminApi(
      client: MockClient((request) async {
        final path = request.url.path;
        if (request.method != 'GET') {
          requests.add((
            request.method,
            path,
            request.body.isEmpty ? null : jsonDecode(request.body),
          ));
          return http.Response('{}', 200);
        }
        final data = path.endsWith('/categories')
            ? [
                {'id': 'cat-1', 'name': 'Danh mục thử'},
              ]
            : [
                {
                  'id': 'product-1',
                  'category_id': 'cat-1',
                  'name': 'Sợi len',
                  'price': 20000,
                  'status': 'active',
                  'product_variants': [
                    {'name': 'Tiêu chuẩn', 'sku': 'TEST', 'stock': 2},
                    {
                      'name': 'Màu cam',
                      'sku': 'TEST2',
                      'stock': 7,
                      'is_sellable': false,
                      'price': 1000,
                    },
                  ],
                },
              ];
        return http.Response(
          jsonEncode({'data': data, 'total': 1}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    )..token = 'test-token';
    final source = ApiAdminProductsSource(api);
    addTearDown(api.dispose);
    addTearDown(source.dispose);
    final items = await source.fetch(const AdminProductsQuery());
    final old = items.items.single;
    expect(old.category.label, 'Danh mục thử');
    expect(old.stock, 9);
    expect(old.availableStock, 2);
    expect(old.price, 20000);
    expect(old.canEditStock, isFalse);
    await source.save(
      AdminProduct(
        id: old.id,
        sku: old.sku,
        name: 'Sợi len đã sửa',
        variant: old.variant,
        price: old.price,
        stock: old.stock,
        category: old.category,
        visible: old.visible,
        stockTone: old.stockTone,
        thumbnail: old.thumbnail,
        canEditStock: old.canEditStock,
      ),
      original: old,
      expectedRevision: 0,
    );
    final patch = requests.single;
    expect(patch.$1, 'PATCH');
    expect(patch.$2, '/api/admin/manage/products/product-1');
    expect(patch.$3, {'name': 'Sợi len đã sửa'});
    await expectLater(
      source.delete(old.key, expectedRevision: 0),
      throwsStateError,
    );
    await source.delete(old.key, expectedRevision: 1);
    expect(requests.last, (
      'DELETE',
      '/api/admin/manage/products/product-1',
      null,
    ));
  });
}
