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
    'bulk visibility only sends rows that match the selected action',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final session = await createSession();
      final writes = <(String, List<String>)>[];
      final rows = [
        for (var i = 1; i <= 6; i++)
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
      expect(find.textContaining('Hiển thị 1 mục'), findsNothing);
      await tester.tap(checkbox('Chọn Mẫu 1'));
      await tester.pump();
      expect(find.textContaining('mục đã chọn'), findsNothing);
      await tester.tap(selectPage);
      await tester.pump();
      final hide = find.text('Ẩn 4 mục đã chọn');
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
      expect(writes.single.$2, ['item-1', 'item-3', 'item-4', 'item-5']);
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
