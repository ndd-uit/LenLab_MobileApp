import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/app/admin_scope.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/products/data/api_admin_products_source.dart';
import 'package:lenlab_admin/features/products/presentation/admin_products_content.dart';

import 'support/admin_test_session.dart';

void main() {
  testWidgets(
    'selection spans pages and page checkbox only changes its own rows',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = await createSession();
      final rows = [
        for (var i = 1; i <= 11; i++)
          {
            'id': 'item-$i',
            'name': 'Mẫu $i',
            'price': 50000,
            'status': 'active',
          },
      ];
      final writes = <List<String>>[];
      var reads = 0;
      final api = AdminApi(
        baseUrl: 'https://example.test/api',
        client: MockClient((request) async {
          if (request.method == 'GET') {
            final products = request.url.path.endsWith('/products');
            if (products) reads++;
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'data': products ? rows : [],
                  'total': products ? rows.length : 0,
                }),
              ),
              200,
            );
          }
          expect(request.method, 'POST');
          expect(request.url.path, '/api/admin/manage/products/hide');
          final ids = (jsonDecode(request.body)['ids'] as List).cast<String>();
          writes.add(ids);
          for (final row in rows.where((r) => ids.contains(r['id'])))
            row['status'] = 'hidden';
          return http.Response('{}', 200);
        }),
      )..setSession('test-token', 'admin', 'Admin');
      final source = ApiAdminProductsSource(api);
      addTearDown(source.dispose);
      addTearDown(api.dispose);
      await tester.pumpWidget(
        AdminScope(
          session: session,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AdminProductsContent(source: source),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Finder check(String name) => find.byWidgetPredicate(
        (w) => w is Checkbox && w.semanticLabel == name,
      );
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(check('Chọn Mẫu 1'));
      final initialReads = reads;
      await tap(find.byTooltip('Trang 2'));
      expect(reads, initialReads);
      expect(find.text('Đã chọn 1 sản phẩm'), findsOneWidget);
      final pageCheck = check('Chọn tất cả sản phẩm khả dụng trên trang này');
      expect(tester.widget<Checkbox>(pageCheck).value, isFalse);
      await tap(pageCheck);
      expect(find.text('Đã chọn 2 sản phẩm'), findsOneWidget);
      await tap(pageCheck);
      expect(find.text('Đã chọn 1 sản phẩm'), findsOneWidget);
      await tap(check('Chọn Mẫu 11'));
      await tap(find.byTooltip('Trang 1'));
      expect(tester.widget<Checkbox>(check('Chọn Mẫu 1')).value, isTrue);
      expect(tester.widget<Checkbox>(pageCheck).value, isNull);
      expect(reads, initialReads);
      await tap(find.text('Ẩn 2 mục đã chọn'));
      await tap(find.text('Ẩn sản phẩm'));
      expect(writes.single, ['item-1', 'item-11']);
      expect(rows.first['status'], 'hidden');
      expect(rows.last['status'], 'hidden');
      expect(rows[1]['status'], 'active');
      expect(find.textContaining('Đã chọn'), findsNothing);
      expect(reads, initialReads + 1);
      await tap(check('Chọn Mẫu 3'));
      await tester.enterText(
        find.byKey(const ValueKey('products-search')),
        'Mẫu 4',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Đã chọn'), findsNothing);
      expect(writes, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'bulk visibility only sends rows that match the selected action',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final session = await createSession();
      final writes = <(String, List<String>)>[];
      final rows = [
        for (var i = 1; i <= 11; i++)
          {
            'id': 'item-$i',
            'name': 'Mẫu $i',
            'price': 50000,
            'status': i == 2 ? 'hidden' : 'active',
          },
      ];
      http.Response page(List<dynamic> data) => http.Response.bytes(
        utf8.encode(jsonEncode({'data': data, 'total': data.length})),
        200,
      );
      final api = AdminApi(
        baseUrl: 'https://example.test/api',
        client: MockClient((request) async {
          if (request.method == 'GET') {
            return page(request.url.path.endsWith('/products') ? rows : []);
          }
          expect(request.method, 'POST');
          final action = request.url.pathSegments.last;
          expect(action, anyOf('show', 'hide'));
          final ids = (jsonDecode(request.body)['ids'] as List).cast<String>();
          writes.add((action, ids));
          for (final row in rows.where((row) => ids.contains(row['id']))) {
            row['status'] = action == 'show' ? 'active' : 'hidden';
          }
          return http.Response('{}', 200);
        }),
      )..setSession('test-token', 'admin', 'Admin');
      final source = ApiAdminProductsSource(api);
      addTearDown(api.dispose);
      addTearDown(source.dispose);
      await tester.pumpWidget(
        AdminScope(
          session: session,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AdminProductsContent(source: source),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Finder checkbox(String label) => find.byWidgetPredicate(
        (w) => w is Checkbox && w.semanticLabel == label,
      );
      final selectPage = checkbox(
        'Chọn tất cả sản phẩm khả dụng trên trang này',
      );
      expect(
        tester.widget<Checkbox>(checkbox('Chọn Mẫu 2')).onChanged,
        isNotNull,
      );
      expect(find.textContaining('mục đã chọn'), findsNothing);
      await tester.tap(checkbox('Chọn Mẫu 1'));
      await tester.pump();
      expect(tester.widget<Checkbox>(selectPage).value, isNull);
      expect(find.text('Ẩn 1 mục đã chọn'), findsOneWidget);
      expect(find.text('Đã chọn 1 sản phẩm'), findsOneWidget);
      await tester.tap(find.text('Bỏ chọn'));
      await tester.pump();
      expect(tester.widget<Checkbox>(checkbox('Chọn Mẫu 1')).value, isFalse);
      expect(writes, isEmpty);
      await tester.tap(checkbox('Chọn Mẫu 1'));
      await tester.pump();
      expect(find.textContaining('Hiển thị 1 mục'), findsNothing);
      await tester.tap(checkbox('Chọn Mẫu 1'));
      await tester.pump();
      expect(find.textContaining('mục đã chọn'), findsNothing);
      await tester.tap(selectPage);
      await tester.pump();
      final hide = find.text('Ẩn 9 mục đã chọn');
      expect(find.text('Hiển thị 1 mục đã chọn'), findsOneWidget);
      await tester.tap(hide);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(writes, isEmpty);

      await tester.tap(hide);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ẩn sản phẩm'));
      await tester.pumpAndSettle();
      expect(writes.single.$1, 'hide');
      expect(writes.single.$2, [
        for (var i = 1; i <= 10; i++)
          if (i != 2) 'item-$i',
      ]);
      expect(rows.last['status'], 'active');
      expect(find.textContaining('mục đã chọn'), findsNothing);
      expect(tester.widget<Checkbox>(selectPage).value, isFalse);
      await tester.tap(checkbox('Chọn Mẫu 2'));
      await tester.pump();
      expect(find.text('Ẩn 1 mục đã chọn'), findsNothing);
      await tester.tap(find.text('Hiển thị 1 mục đã chọn'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hiển thị sản phẩm'));
      await tester.pumpAndSettle();
      expect(writes.last.$1, 'show');
      expect(writes.last.$2, ['item-2']);
      expect(rows[1]['status'], 'active');
      expect(rows.first['status'], 'hidden');
      expect(rows.last['status'], 'active');
    },
  );
}
