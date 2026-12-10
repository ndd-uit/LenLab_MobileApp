import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/app/admin_scope.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/coupons/data/api_admin_voucher_source.dart';
import 'package:lenlab_admin/features/coupons/presentation/admin_fixed_coupon_page.dart';

import 'support/admin_test_session.dart';

void main() {
  testWidgets(
    'list pages and filters; edits opposite voucher type in a guarded modal',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final session = await createSession();
      final rows = List.generate(
        11,
        (i) => <String, dynamic>{
          'id': 'voucher-$i',
          'code': 'CODE$i',
          'version': 1,
          'discount_type': i == 0 ? 'percent' : 'fixed',
          'discount_value': i == 0 ? 10 : 20000,
          'max_discount': 50000,
          'min_order_amount': 100000,
          'usage_limit': 100,
          'used_count': 0,
          'start_date': '2026-12-01T00:00:00Z',
          'end_date': '2026-12-31T16:59:59Z',
          'status': 'active',
          'publication': i == 10 ? 'public' : 'draft',
        },
      );
      var writes = 0;
      final api = AdminApi(
        client: MockClient((request) async {
          if (request.method == 'PATCH') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expectSync(body['discount_type'], 'percent');
            expectSync(body['expected_version'], 1);
            expectSync(body['discount_value'], 15);
            writes++;
            rows.first.addAll(body);
            rows.first['version'] = 2;
            return http.Response(jsonEncode(rows.first), 200);
          }
          return http.Response(
            jsonEncode({'total': rows.length, 'data': rows}),
            200,
          );
        }),
      )..token = 'test-token';
      final source = ApiAdminVoucherSource(api);
      addTearDown(source.dispose);
      addTearDown(api.dispose);
      await tester.pumpWidget(
        AdminScope(
          session: session,
          child: MaterialApp(
            home: Scaffold(body: AdminFixedCouponPage(memory: source)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('CODE0'), findsOneWidget);
      expect(find.text('CODE10'), findsNothing);
      await tester.ensureVisible(find.byTooltip('Trang 2'));
      await tester.tap(find.byTooltip('Trang 2'));
      await tester.pumpAndSettle();
      expect(find.text('CODE10'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('Lọc trạng thái'));
      await tester.tap(find.byTooltip('Lọc trạng thái'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is CheckedPopupMenuItem<String> && widget.value == 'draft',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('CODE0'), findsOneWidget);
      expect(find.text('CODE10'), findsNothing);
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'CODE0');
      await tester.pumpAndSettle();
      expect(find.text('CODE10'), findsNothing);
      await tester.tap(find.byTooltip('Sửa nháp'));
      await tester.pumpAndSettle();
      expect(find.text('Giảm theo phần trăm'), findsOneWidget);
      final inputs = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextFormField),
      );
      final value = inputs
          .evaluate()
          .map((e) => e.widget as TextFormField)
          .firstWhere((w) => w.controller!.text == '10');
      await tester.enterText(find.byWidget(value), '15');
      await tester.tap(find.text('Hủy').last);
      await tester.pumpAndSettle();
      expect(find.text('Bỏ thay đổi chưa lưu?'), findsOneWidget);
      await tester.tap(find.text('Tiếp tục chỉnh sửa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu nháp'));
      await tester.pumpAndSettle();
      expect(writes, 1);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Giảm 15%'), findsOneWidget);
      await tester.tap(find.byTooltip('Thêm mã giảm giá'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Giảm tiền cố định'));
      await tester.pumpAndSettle();
      expect(find.text('Thêm mã giảm giá').last, findsOneWidget);
      expect(find.text('Giảm tiền cố định'), findsOneWidget);
      await tester.tap(find.text('Hủy').last);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
