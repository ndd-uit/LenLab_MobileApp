import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_admin/app/admin_scope.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/products/data/admin_products_source.dart';
import 'package:lenlab_admin/features/products/data/api_admin_products_source.dart';
import 'package:lenlab_admin/features/products/presentation/product_editor.dart';
import 'package:lenlab_admin/widgets/admin_catalog_image.dart';

import 'support/admin_test_session.dart';

class ContentImagesApi extends AdminApi {
  int stock = 2;
  final images = <Map<String, dynamic>>[
    {
      'id': 'i1',
      'url': 'https://example.test/one.webp',
      'is_primary': true,
      'sort_order': 0,
    },
    {
      'id': 'i2',
      'url': 'https://example.test/two.webp',
      'is_primary': false,
      'sort_order': 1,
    },
  ];
  final writes = <({String method, String path, Map<String, dynamic> body})>[];
  String? picked = 'https://example.test/three.webp';
  Completer<void>? gate;
  bool failWrites = false;
  @override
  Future<List<dynamic>> all(String resource) async => resource == 'categories'
      ? [
          {'id': 'fashion', 'name': 'Thời trang'},
        ]
      : [
          {
            'id': 'p1',
            'name': 'Áo len',
            'price': 100000,
            'category_id': 'fashion',
            'status': 'active',
            'description': 'Mô tả cũ',
            'detail': 'Chi tiết cũ',
            'product_images': images,
            'product_variants': [
              {
                'id': 'v1',
                'name': 'Tiêu chuẩn',
                'sku': 'AO-LEN-001',
                'price': 100000,
                'stock': stock,
              },
            ],
          },
        ];
  @override
  Future<String?> pickAndUpload({
    required bool digital,
    bool banner = false,
    ValueChanged<Uint8List>? onFileReady,
  }) async => picked;
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
  }) async {
    if (method == 'GET') {
      expect(path, '/admin/manage/products/p1/images');
      return [for (final row in images) Map<String, dynamic>.from(row)];
    }
    final data = Map<String, dynamic>.from(body as Map? ?? {});
    writes.add((method: method, path: path, body: data));
    if (gate != null) await gate!.future;
    if (failWrites) throw Exception('Không lưu được ảnh sản phẩm');
    if (path == '/admin/manage/images') images.add({'id': 'i3', ...data});
    if (method == 'PATCH' && path.contains('/images/')) {
      for (final image in images) {
        image['is_primary'] = path.endsWith('/${image['id']}');
      }
    }
    if (method == 'DELETE')
      images.removeWhere((row) => path.endsWith('/${row['id']}'));
    return {};
  }
}

Future<ContentImagesApi> openContentEditor(
  WidgetTester t, {
  GlobalKey? boundary,
}) async {
  t.view.physicalSize = const Size(1280, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final api = ContentImagesApi()..token = 'test';
  final source = ApiAdminProductsSource(api);
  addTearDown(api.dispose);
  addTearDown(source.dispose);
  final product = (await source.fetch(const AdminProductsQuery())).items.single;
  expect(product.stockTone, ProductStockTone.warning);
  final session = await createSession();
  await t.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: AdminScope(
        session: session,
        child: MaterialApp(
          theme: P2.theme(admin: true),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    editAdminProduct(context, source, product: product),
                child: const Text('edit'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('edit'));
  await t.pumpAndSettle();
  return api;
}

Future<void> tapContent(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  test(
    'live product stock colors match the low stock threshold of five',
    () async {
      final api = ContentImagesApi();
      final source = ApiAdminProductsSource(api);
      addTearDown(api.dispose);
      addTearDown(source.dispose);
      for (final entry in {
        0: ProductStockTone.empty,
        1: ProductStockTone.warning,
        4: ProductStockTone.warning,
        5: ProductStockTone.available,
      }.entries) {
        api.stock = entry.key;
        expect(
          (await source.fetch(const AdminProductsQuery()))
              .items
              .single
              .stockTone,
          entry.value,
        );
      }
    },
  );
  testWidgets(
    'content editing loads and clears text without rewriting prices, inventory or images',
    (t) async {
      final api = await openContentEditor(t);
      final description = find.byKey(const ValueKey('product-description'));
      final detail = find.byKey(const ValueKey('product-detail'));
      expect(t.widget<TextFormField>(description).controller!.text, 'Mô tả cũ');
      expect(t.widget<TextFormField>(detail).controller!.text, 'Chi tiết cũ');
      await t.ensureVisible(description);
      await t.enterText(description, '  Len mềm, đan thủ công  ');
      await t.ensureVisible(detail);
      await t.enterText(detail, '');
      await tapContent(t, find.byKey(const ValueKey('product-save')));
      expect(api.writes.single.body, {
        'description': 'Len mềm, đan thủ công',
        'detail': '',
      });
      expect(find.byType(AlertDialog), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'album adds a photo, changes cover and preserves the information draft',
    (t) async {
      final api = await openContentEditor(t);
      final description = find.byKey(const ValueKey('product-description'));
      await t.ensureVisible(description);
      await t.enterText(description, 'Mô tả mới');
      await tapContent(t, find.text('Hình ảnh'));
      expect(find.text('2 ảnh sản phẩm'), findsOneWidget);
      await tapContent(t, find.byKey(const ValueKey('images-add')));
      expect(find.text('3 ảnh sản phẩm'), findsOneWidget);
      expect(find.byKey(const ValueKey('images-error')), findsNothing);
      expect(api.writes.single.body, {
        'product_id': 'p1',
        'url': api.picked,
        'is_primary': false,
        'sort_order': 2,
      });
      await tapContent(t, find.byKey(const ValueKey('image-primary-i3')));
      expect(
        api.images.where((i) => i['is_primary'] == true).single['id'],
        'i3',
      );
      expect(find.byKey(const ValueKey('images-error')), findsNothing);
      await tapContent(t, find.text('Thông tin chung'));
      expect(
        t.widget<TextFormField>(description).controller!.text,
        'Mô tả mới',
      );
      expect(
        t.widget<AdminCatalogImage>(find.byType(AdminCatalogImage)).reference,
        api.picked,
      );
      await tapContent(t, find.byKey(const ValueKey('product-save')));
      expect(api.writes.last.path, '/admin/manage/products/p1');
      expect(api.writes.last.body, {'description': 'Mô tả mới'});
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'deleting cover requires confirmation and uses the remaining image without recreating it',
    (t) async {
      final api = await openContentEditor(t);
      await tapContent(t, find.text('Hình ảnh'));
      final remove = find.byKey(const ValueKey('image-delete-i1'));
      await tapContent(t, remove);
      expect(api.writes, isEmpty);
      await tapContent(t, find.text('Hủy'));
      expect(api.images.length, 2);
      await tapContent(t, remove);
      await tapContent(t, find.text('Xóa ảnh'));
      expect(api.images.single['id'], 'i2');
      expect(find.byKey(const ValueKey('images-error')), findsNothing);
      await tapContent(t, find.text('Thông tin chung'));
      expect(
        t.widget<AdminCatalogImage>(find.byType(AdminCatalogImage)).reference,
        api.images.single['url'],
      );
      await t.enterText(
        find.byKey(const ValueKey('product-name')),
        'Áo len mới',
      );
      await tapContent(t, find.byKey(const ValueKey('product-save')));
      expect(api.writes.first.method, 'DELETE');
      expect(api.writes.last.body, {'name': 'Áo len mới'});
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'cancelled picker makes no write and failed upload cannot dispatch twice',
    (t) async {
      final api = await openContentEditor(t);
      await tapContent(t, find.text('Hình ảnh'));
      api.picked = null;
      final add = find.byKey(const ValueKey('images-add'));
      await tapContent(t, add);
      expect(api.writes, isEmpty);
      api.picked = 'https://example.test/three.webp';
      api.gate = Completer<void>();
      api.failWrites = true;
      await t.tap(add);
      await t.pump();
      await t.tap(add);
      await t.pump();
      expect(api.writes.length, 1);
      api.gate!.complete();
      await t.pumpAndSettle();
      expect(
        find.textContaining('Không lưu được ảnh sản phẩm'),
        findsOneWidget,
      );
      expect(find.text('2 ảnh sản phẩm'), findsOneWidget);
      expect(api.images.length, 2);
      expect(t.takeException(), isNull);
    },
  );
}
