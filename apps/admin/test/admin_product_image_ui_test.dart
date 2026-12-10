import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/app/admin_scope.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/products/data/api_admin_products_source.dart';
import 'package:lenlab_admin/features/products/presentation/product_editor.dart';
import 'package:lenlab_admin/widgets/admin_catalog_image.dart';

import 'support/admin_test_session.dart';

class ImageTestApi extends AdminApi {
  ImageTestApi(this.picked);
  final String? picked;
  final writes = <Map<String, dynamic>>[];
  @override
  Future<List<dynamic>> all(String resource) async => [
    {'id': 'fashion', 'name': 'Thời trang'},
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
    expect(method, 'POST');
    expect(path, '/admin/manage/products');
    writes.add(Map<String, dynamic>.from(body! as Map));
    return null;
  }
}

void main() {
  for (final picked in [null, 'https://example.test/new.webp']) {
    testWidgets('new product image picker $picked works without URL input', (
      t,
    ) async {
      t.view.physicalSize = const Size(800, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final api = ImageTestApi(picked);
      final source = ApiAdminProductsSource(api);
      addTearDown(api.dispose);
      addTearDown(source.dispose);
      await t.pumpWidget(
        AdminScope(
          session: await createSession(),
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => editAdminProduct(context, source),
                  child: const Text('edit'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('edit'));
      await t.pumpAndSettle();
      expect(find.text('Liên kết HTTPS của ảnh chính'), findsNothing);
      expect(find.byType(AdminCatalogImage), findsNothing);
      final change = find.text('Chọn ảnh');
      await t.ensureVisible(change);
      await t.tap(change);
      await t.pumpAndSettle();
      if (picked == null) {
        expect(find.byType(AdminCatalogImage), findsNothing);
      } else {
        expect(
          t.widget<AdminCatalogImage>(find.byType(AdminCatalogImage)).reference,
          picked,
        );
      }
      for (final field in {
        'name': 'Sản phẩm test',
        'price': '10000',
        'stock': '4',
      }.entries) {
        final input = find.byKey(ValueKey('product-${field.key}'));
        await t.ensureVisible(input);
        await t.enterText(input, field.value);
      }
      await t.ensureVisible(find.byKey(const ValueKey('product-save')));
      await t.tap(find.byKey(const ValueKey('product-save')));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(api.writes.single, {
        'name': 'Sản phẩm test',
        'description': '',
        'detail': '',
        'category_id': 'fashion',
        'price': 10000,
        'stock': 4,
        'status': 'hidden',
        if (picked != null) 'cover_url': picked,
      });
      expect(t.takeException(), isNull);
    });
  }
}
