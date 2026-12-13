import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/products/data/api_admin_products_source.dart';
import 'package:lenlab_admin/features/products/presentation/product_excel_dialog.dart';

void main() {
  for (final valid in [true, false]) {
    testWidgets('Excel preview before confirmation, valid=$valid', (
      tester,
    ) async {
      final calls = <String>[];
      final api = AdminApi(
        client: MockClient((request) async {
          calls.add(request.url.pathSegments.last);
          expect(request.headers['Authorization'], 'Bearer test');
          final data = jsonDecode(request.body);
          expect(data['file'], 'AQID');
          expect(data['archive'] == true, valid);
          if (calls.last == 'import') {
            expect(data['digest'], 'ok');
            return http.Response('{"count":1}', 200);
          }
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'count': 1,
                'needed': [],
                'digest': 'ok',
                'rows': [
                  {
                    'line': 2,
                    'code': 'SP01',
                    'name': 'Áo len',
                    'category': 'Thời trang',
                    'variant': 'Đỏ · M',
                    'qty': '5',
                    'base': '50000',
                    'promo': '',
                    'images': 1,
                    'errors': valid ? [] : ['Trùng mã'],
                  },
                ],
              }),
            ),
            200,
          );
        }),
      )..setSession('test', 'id', 'admin');
      final source = ApiAdminProductsSource(api);
      addTearDown(source.dispose);
      addTearDown(api.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<int>(
                  context: context,
                  builder: (_) => ProductExcelDialog(
                    source: source,
                    pick: (_) async => [
                      XFile.fromData(
                        Uint8List.fromList([1, 2, 3]),
                        path: valid ? 'data.zip' : 'data.xlsx',
                      ),
                    ],
                  ),
                ),
                child: const Text('Mở'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chọn Excel hoặc ZIP'));
      await tester.pumpAndSettle();
      expect(calls, ['preview']);
      expect(find.textContaining('Áo len'), findsOneWidget);
      final submit = find.widgetWithText(FilledButton, 'Nhập sản phẩm ẩn');
      if (valid) {
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(calls, ['preview', 'import']);
        expect(source.revision, 1);
        expect(find.byType(ProductExcelDialog), findsNothing);
      } else {
        expect(tester.widget<FilledButton>(submit).onPressed, isNull);
        expect(find.text('Trùng mã'), findsOneWidget);
        await tester.tap(find.text('Hủy'));
        await tester.pumpAndSettle();
        expect(calls, ['preview']);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
