import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/app/admin_scope.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/banners/admin_banners_content.dart';
import 'package:lenlab_admin/features/products/data/api_admin_products_source.dart';
import 'package:lenlab_admin/features/products/presentation/catalog_options_dialog.dart';
import 'package:lenlab_admin/features/products/data/admin_products_source.dart';

import 'support/admin_test_session.dart';

const _product = AdminProduct(
  id: 'p1',
  sku: 'SKU-1',
  name: 'Mũ len',
  variant: 'Tiêu chuẩn',
  price: 100000,
  stock: 8,
  category: ProductCategory.toys,
  visible: true,
  stockTone: ProductStockTone.available,
  thumbnail: ProductThumbnail.pending,
);
const _variant = {
  'id': 'v1',
  'name': 'Tiêu chuẩn',
  'sku': 'SKU-1',
  'price': 100000,
  'stock': 8,
};

ApiAdminProductsSource _source(
  Future<http.Response> Function(http.Request) handler,
) {
  final api = AdminApi(
    baseUrl: 'https://example.test/api',
    client: MockClient(handler),
  )..setSession('local-test', 'test', 'Admin');
  final source = ApiAdminProductsSource(api);
  addTearDown(api.dispose);
  addTearDown(source.dispose);
  return source;
}

class _BannerUploadApi extends AdminApi {
  _BannerUploadApi({required super.client});
  final upload = Completer<String?>();
  @override
  Future<String?> pickAndUpload({
    required bool digital,
    bool banner = false,
    ValueChanged<Uint8List>? onFileReady,
  }) {
    onFileReady?.call(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aLa8AAAAASUVORK5CYII=',
      ),
    );
    return upload.future;
  }
}

void main() {
  testWidgets(
    'edit previews the saved banner and only patches editable settings',
    (tester) async {
      Map<String, dynamic>? saved;
      final source = _source((request) async {
        if (request.method == 'GET') {
          return http.Response(
            '{"data":[{"id":"banner","title":"Len","image":"https://example.test/hero.jpg","link":"/products","sort_order":4,"is_active":true}],"total":1}',
            200,
          );
        }
        expect(request.method, 'PATCH');
        saved = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('{}', 200);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AdminBannersContent(api: source.api)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(RegExp(r'^Sửa banner ')));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      expect(
        tester
            .widget<Image>(
              find.descendant(of: dialog, matching: find.byType(Image)),
            )
            .fit,
        BoxFit.contain,
      );
      expect(find.text('Đổi ảnh'), findsOneWidget);
      expect(find.text('Thứ tự hiển thị'), findsNothing);
      await tester.tap(find.byType(SwitchListTile));
      await tester.tap(find.text('Lưu banner'));
      await tester.pumpAndSettle();
      expect(saved, {'is_active': false});
    },
  );
  testWidgets(
    'adding a banner requires only an image and appends it to the visible list',
    (tester) async {
      Map<String, dynamic>? saved;
      final api = _BannerUploadApi(
        client: MockClient((request) async {
          if (request.method == 'GET') {
            return http.Response(
              '{"data":[{"id":"existing","title":"Len","sort_order":4,"is_active":true}],"total":1}',
              200,
            );
          }
          expect(request.method, 'POST');
          saved = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response('{}', 201);
        }),
      )..setSession('test', 'test', 'Admin');
      addTearDown(api.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AdminBannersContent(api: api)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thêm banner'));
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNothing);
      final save = find.widgetWithText(FilledButton, 'Lưu banner');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.tap(find.text('Chọn ảnh'));
      await tester.pump();
      final preview = tester.widget<Image>(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(Image),
        ),
      );
      expect(preview.image, isA<MemoryImage>());
      expect(preview.fit, BoxFit.contain);
      expect(saved, isNull);
      api.upload.complete('https://example.test/banner.jpg');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(Image),
        ),
        findsOneWidget,
      );
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(saved, {
        'title': 'Banner trang chủ',
        'image': 'https://example.test/banner.jpg',
        'is_active': true,
        'sort_order': 5,
        'link': null,
      });
    },
  );
  testWidgets('variant delete targets only the chosen non-default variant', (
    tester,
  ) async {
    final session = await createSession();
    var deleted = false;
    final source = _source((request) async {
      if (request.method == 'GET') {
        final rows = [
          _variant,
          if (!deleted)
            {..._variant, 'id': 'v2', 'name': 'Size L', 'sku': 'SKU-L'},
        ];
        return http.Response.bytes(utf8.encode(jsonEncode(rows)), 200);
      }
      expect(request.method, 'DELETE');
      expect(request.url.path, '/api/admin/manage/variants/v2');
      expect(deleted, isFalse);
      deleted = true;
      return http.Response('{"success":true}', 200);
    });
    await tester.pumpWidget(
      AdminScope(
        session: session,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    manageCatalogOptions(context, source, product: _product),
                child: const Text('Mở kho'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở kho'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Xóa biến thể Tiêu chuẩn'), findsNothing);
    await tester.tap(find.byTooltip('Xóa biến thể Size L'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SKU-L'), findsWidgets);
    await tester.tap(find.text('Xóa'));
    await tester.pumpAndSettle();
    expect(deleted, isTrue);
    expect(find.text('Size L'), findsNothing);
    expect(find.text('Tiêu chuẩn'), findsOneWidget);
  });

  testWidgets(
    'category delete keeps a linked category and reloads on success',
    (tester) async {
      final session = await createSession();
      var attempts = 0;
      var deleted = false;
      final source = _source((request) async {
        if (request.method == 'GET') {
          return http.Response(
            deleted
                ? '{"data":[],"total":0}'
                : '{"data":[{"id":"yarn","name":"Len"}],"total":1}',
            200,
          );
        }
        expect(request.method, 'DELETE');
        expect(request.url.path, '/api/admin/manage/categories/yarn');
        attempts++;
        if (attempts == 1) {
          return http.Response.bytes(
            utf8.encode('{"message":"Danh mục đang được sử dụng."}'),
            400,
          );
        }
        deleted = true;
        return http.Response('{"success":true}', 200);
      });
      await tester.pumpWidget(
        AdminScope(
          session: session,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => manageCatalogOptions(context, source),
                  child: const Text('Mở danh mục'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở danh mục'));
      await tester.pumpAndSettle();
      final button = find.byTooltip('Xóa danh mục Len');
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(attempts, 0);

      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa'));
      await tester.pumpAndSettle();
      expect(source.revision, 0);
      expect(find.text('Danh mục đang được sử dụng.'), findsOneWidget);
      await tester.tap(find.text('Xóa'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(source.revision, 1);
      expect(find.text('Chưa có dữ liệu.'), findsOneWidget);
    },
  );

  testWidgets(
    'banner delete sends one write and refreshes the home banner list',
    (tester) async {
      final session = await createSession();
      final reply = Completer<http.Response>();
      var writes = 0;
      var reads = 0;
      final source = _source((request) async {
        expect(request.headers['authorization'], 'Bearer local-test');
        if (request.method == 'GET') {
          reads++;
          return http.Response(
            reads == 1
                ? '{"data":[{"id":"banner-1","title":"Len","is_active":true}],"total":1}'
                : '{"data":[],"total":0}',
            200,
          );
        }
        expect(request.method, 'DELETE');
        expect(request.url.path, '/api/admin/manage/banners/banner-1');
        writes++;
        return reply.future;
      });
      await tester.pumpWidget(
        AdminScope(
          session: session,
          child: MaterialApp(
            home: Scaffold(body: AdminBannersContent(api: source.api)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Quản lý banner'), findsOneWidget);
      expect(find.text('Banner chính · Vị trí 1'), findsOneWidget);
      await tester.tap(find.byTooltip('Xóa banner Len'));
      await tester.pumpAndSettle();
      final confirm = find.widgetWithText(FilledButton, 'Xóa');
      await tester.tap(confirm);
      await tester.tap(confirm);
      await tester.pump();
      expect(writes, 1);
      expect(find.text('Đang xóa…'), findsOneWidget);
      reply.complete(http.Response('{"success":true}', 200));
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(find.text('Chưa có banner.'), findsOneWidget);
    },
  );

  test(
    'catalog commands use category and variant identities and protect stock',
    () async {
      final writes = <(String, String, Object?)>[];
      final source = _source((request) async {
        expect(request.headers['authorization'], 'Bearer local-test');
        if (request.method == 'GET') {
          expect(request.url.path, '/api/admin/manage/products/p1/variants');
          return http.Response.bytes(utf8.encode(jsonEncode([_variant])), 200);
        }
        writes.add((
          request.method,
          request.url.path,
          jsonDecode(request.body),
        ));
        return http.Response('{}', 200);
      });
      final current = (await source.loadVariants('p1')).single;
      await source.saveCategory('Mũ và khăn', icon: 'fashion');
      await source.saveCategory(
        'Mũ len',
        original: ProductCategory.toys,
        icon: 'materials',
      );
      await source.saveVariant(
        'p1',
        name: 'L',
        sku: 'SKU-L',
        price: 120000,
        stock: 3,
      );
      await source.saveVariant(
        'p1',
        name: current.name,
        sku: current.sku,
        price: 100000,
        stock: 7,
        original: current,
      );
      expect(writes.map((row) => [row.$1, row.$2, row.$3]).toList(), [
        [
          'POST',
          '/api/admin/manage/categories',
          {'name': 'Mũ và khăn', 'icon': 'fashion'},
        ],
        [
          'PATCH',
          '/api/admin/manage/categories/toys',
          {'name': 'Mũ len', 'icon': 'materials'},
        ],
        [
          'POST',
          '/api/admin/manage/variants',
          {
            'product_id': 'p1',
            'name': 'L',
            'sku': 'SKU-L',
            'price': 120000,
            'stock': 3,
            'color': null,
            'size': null,
          },
        ],
        [
          'PATCH',
          '/api/admin/manage/variants/v1',
          {'stock': 7, 'expected_stock': 8},
        ],
      ]);
    },
  );

  testWidgets('stock conflict keeps the input and shows the backend error', (
    tester,
  ) async {
    final session = await createSession();
    var writes = 0;
    final source = _source((request) async {
      if (request.method == 'GET')
        return http.Response.bytes(utf8.encode(jsonEncode([_variant])), 200);
      writes++;
      expect((jsonDecode(request.body) as Map)['expected_stock'], 8);
      return http.Response(
        '{"message":"Tồn kho đã thay đổi"}',
        409,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    await tester.pumpWidget(
      AdminScope(
        session: session,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    manageCatalogOptions(context, source, product: _product),
                child: const Text('Mở kho'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở kho'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiêu chuẩn'));
    await tester.pumpAndSettle();
    final stock = find.byKey(const ValueKey('catalog-stock'));
    await tester.ensureVisible(stock);
    await tester.enterText(stock, '9');
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    expect(writes, 1);
    expect(find.text('Tồn kho đã thay đổi'), findsOneWidget);
    final input = find.descendant(of: stock, matching: find.byType(TextField));
    expect(tester.widget<TextField>(input).controller!.text, '9');
  });
}
