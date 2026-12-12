import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_admin/app/admin_scope.dart';
import 'package:lenlab_admin/app/admin_session.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/products/data/admin_products_source.dart';
import 'package:lenlab_admin/features/products/data/api_admin_products_source.dart';
import 'package:lenlab_admin/features/products/presentation/product_editor.dart';

import 'support/admin_test_session.dart';

class VariantTestApi extends AdminApi {
  List<Map<String, dynamic>> variants = [
    {
      'id': 'v1',
      'name': 'Tiêu chuẩn',
      'sku': 'TEST-001',
      'price': 100000,
      'stock': 5,
    },
  ];
  final writes = <(String, Map<String, dynamic>)>[];
  Completer<void>? gate;
  bool fail = false;
  bool failRead = false;
  @override
  Future<List<dynamic>> all(String resource) async => resource == 'categories'
      ? [
          {'id': 'fashion', 'name': 'Thời trang'},
        ]
      : [
          {
            'id': 'p1',
            'name': 'Áo len',
            'price': 999000,
            'category_id': 'fashion',
            'status': 'active',
            'product_variants': variants,
          },
        ];
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
  }) async {
    if (method == 'GET' && failRead) {
      failRead = false;
      throw Exception('Không tải được phân loại');
    }
    if (method == 'GET')
      return [for (final row in variants) Map<String, dynamic>.from(row)];
    final data = Map<String, dynamic>.from(body as Map? ?? {});
    writes.add((path, data));
    if (gate != null) await gate!.future;
    if (fail) throw Exception('Tồn kho đã thay đổi. Hãy tải lại phân loại.');
    if (path.endsWith('/v1')) variants.first.addAll(data);
    if (path.endsWith('/variants') && method == 'POST') {
      variants.add({'id': 'v2', 'sku': 'TEST-002', ...data});
    }
    if (method == 'DELETE')
      variants.removeWhere((v) => path.endsWith('/${v['id']}'));
    return {};
  }
}

Future<(VariantTestApi, AdminSession)> openEditor(
  WidgetTester t, {
  bool narrow = false,
  GlobalKey? boundary,
}) async {
  t.view.physicalSize = narrow ? const Size(390, 1000) : const Size(1280, 1500);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  if (narrow) {
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  }
  final api = VariantTestApi(), session = await createSession();
  final source = ApiAdminProductsSource(api);
  addTearDown(api.dispose);
  addTearDown(source.dispose);
  final product = (await source.fetch(const AdminProductsQuery())).items.single;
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
  return (api, session);
}

Future<void> tapVisible(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.tap(finder);
  await t.pumpAndSettle();
}

Finder input(String key) => find.byKey(ValueKey('classification-$key'));

void main() {
  testWidgets(
    'variant retry reloads after a failed read without returning a Future from setState',
    (t) async {
      final (api, _) = await openEditor(t);
      api.failRead = true;
      await tapVisible(t, find.text('Giá & tồn kho'));
      await tapVisible(t, find.text('Không tải được phân loại. Thử lại'));
      expect(find.textContaining('SKU: TEST-001'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  test('Admin projects range and total stock from variants instead of stale base price', () async {
    final api = VariantTestApi()
      ..variants.add({
        'id': 'v2',
        'name': 'L',
        'sku': 'TEST-002',
        'price': 150000,
        'stock': 0,
      });
    final source = ApiAdminProductsSource(api);
    addTearDown(api.dispose);
    addTearDown(source.dispose);
    final product = (await source.fetch(const AdminProductsQuery()))
        .items
        .single;
    expect(product.price, 100000);
    expect(product.maximumPrice, 100000); // Exclude the out-of-stock price.
    expect(product.stock, 5);
    expect(product.variantCount, 2);
    expect(
      (await source.fetch(const AdminProductsQuery(search: 'TEST-002')))
          .items
          .single
          .id,
      product.id,
    );
  });
  testWidgets(
    'single editor preserves info draft; variant save cannot be overwritten by info save',
    (t) async {
      final (api, _) = await openEditor(t);
      expect(find.byKey(const ValueKey('product-price')), findsNothing);
      expect(find.byKey(const ValueKey('product-stock')), findsNothing);
      await t.enterText(
        find.byKey(const ValueKey('product-name')),
        'Áo len mới',
      );
      await tapVisible(t, find.text('Giá & tồn kho'));
      expect(find.textContaining('SKU: TEST-001'), findsOneWidget);
      expect(find.text('Tiêu chuẩn'), findsNothing);
      await tapVisible(t, find.byTooltip('Sửa giá và tồn kho'));
      await t.enterText(input('price'), '80000');
      await t.enterText(input('stock'), '7');
      await tapVisible(t, find.byKey(const ValueKey('classification-save')));
      expect(api.writes.single.$2, containsPair('expected_stock', 5));
      expect(api.variants.single['price'], 80000);
      expect(api.variants.single['stock'], 7);
      await tapVisible(t, find.text('Thông tin chung'));
      expect(
        t
            .widget<TextFormField>(find.byKey(const ValueKey('product-name')))
            .controller!
            .text,
        'Áo len mới',
      );
      await tapVisible(t, find.byKey(const ValueKey('product-save')));
      expect(api.writes.last.$2, {'name': 'Áo len mới'});
      expect(find.byType(AlertDialog), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('stock conflict retains draft and double tap dispatches once', (
    t,
  ) async {
    final (api, _) = await openEditor(t);
    await tapVisible(t, find.text('Giá & tồn kho'));
    await tapVisible(t, find.byTooltip('Sửa giá và tồn kho'));
    await t.enterText(input('stock'), '9');
    api.gate = Completer<void>();
    api.fail = true;
    final save = find.byKey(const ValueKey('classification-save'));
    await t.ensureVisible(save);
    await t.tap(save);
    await t.pump();
    await t.tap(save);
    await t.pump();
    expect(api.writes.length, 1);
    api.gate!.complete();
    await t.pumpAndSettle();
    expect(
      find.text('Tồn kho đã thay đổi. Hãy tải lại phân loại.'),
      findsOneWidget,
    );
    expect(t.widget<TextFormField>(input('stock')).controller!.text, '9');
    expect(api.variants.single['stock'], 5);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'invalid new classification does not save; add/delete keeps standard record',
    (t) async {
      final (api, _) = await openEditor(t);
      await tapVisible(t, find.text('Giá & tồn kho'));
      expect(find.byTooltip('Xóa phân loại Tiêu chuẩn'), findsNothing);
      await tapVisible(t, find.text('Thêm phân loại'));
      await t.enterText(input('name'), 'Size L');
      await t.enterText(input('price'), '0');
      await t.enterText(input('stock'), '-1');
      await tapVisible(t, find.byKey(const ValueKey('classification-save')));
      expect(api.writes, isEmpty);
      await t.enterText(input('price'), '120000');
      await t.enterText(input('stock'), '2');
      await tapVisible(t, find.byKey(const ValueKey('classification-save')));
      expect(api.variants.length, 2);
      expect(api.writes.single.$2.containsKey('sku'), isFalse);
      await tapVisible(t, find.byTooltip('Xóa phân loại Size L'));
      await tapVisible(t, find.widgetWithText(FilledButton, 'Xóa'));
      expect(api.variants.single['name'], 'Tiêu chuẩn');
      expect(api.variants.single['stock'], 5);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'late result after logout cannot close or apply to a new editor session',
    (t) async {
      final (api, session) = await openEditor(t);
      await tapVisible(t, find.text('Giá & tồn kho'));
      await tapVisible(t, find.byTooltip('Sửa giá và tồn kho'));
      await t.enterText(input('stock'), '6');
      api.gate = Completer<void>();
      final save = find.byKey(const ValueKey('classification-save'));
      await t.ensureVisible(save);
      await t.tap(save);
      await t.pump();
      session.signOut();
      api.gate!.complete();
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(input('stock'), findsOneWidget);
      await t.tap(save);
      await t.pumpAndSettle();
      expect(api.writes.length, 1);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('390px text150 classification form scrolls without overflow', (
    t,
  ) async {
    await openEditor(t, narrow: true);
    await tapVisible(t, find.text('Giá & tồn kho'));
    await tapVisible(t, find.byTooltip('Sửa giá và tồn kho'));
    await t.ensureVisible(input('stock'));
    await t.enterText(input('stock'), '6');
    await tapVisible(t, find.byKey(const ValueKey('classification-save')));
    expect(find.text('Tồn kho: 6\nSKU: TEST-001'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'edit and add reveal the inline form on a short desktop viewport',
    (t) async {
      final (api, _) = await openEditor(t);
      api.variants.addAll([
        {
          'id': 'v2',
          'name': 'Size L',
          'sku': 'TEST-002',
          'price': 120000,
          'stock': 3,
        },
        {
          'id': 'v3',
          'name': 'Size M',
          'sku': 'TEST-003',
          'price': 100000,
          'stock': 2,
        },
      ]);
      t.view.physicalSize = const Size(1280, 740);
      await t.pumpAndSettle();
      await tapVisible(t, find.text('Giá & tồn kho'));
      await tapVisible(t, find.byTooltip('Sửa phân loại Size L'));
      final dialog = t.getRect(find.byType(AlertDialog));
      final heading = t.getRect(find.text('Chỉnh sửa giá và tồn kho'));
      expect(heading.top, greaterThan(dialog.top));
      expect(heading.bottom, lessThan(dialog.bottom));
      expect(input('price').hitTestable(), findsOneWidget);
      expect(
        find.byKey(const ValueKey('classification-save')).hitTestable(),
        findsOneWidget,
      );
      expect(find.text('Đang chỉnh sửa'), findsOneWidget);
      await tapVisible(t, find.text('Hủy chỉnh sửa'));
      await tapVisible(t, find.text('Thêm phân loại'));
      expect(input('name').hitTestable(), findsOneWidget);
      expect(input('price').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
