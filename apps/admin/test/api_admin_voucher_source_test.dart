import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/app/admin_scope.dart';
import 'package:lenlab_admin/features/coupons/data/admin_fixed_coupon_source.dart';
import 'package:lenlab_admin/features/coupons/data/admin_voucher_source.dart';
import 'package:lenlab_admin/features/coupons/data/api_admin_voucher_source.dart';
import 'package:lenlab_admin/features/coupons/presentation/admin_fixed_coupon_page.dart';

import 'support/admin_test_session.dart';

void main() {
  testWidgets('live list shows Vietnamese voucher details and backend usage', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = await createSession();
    final api = AdminApi(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        return http.Response(
          jsonEncode({
            'total': 2,
            'data': [
              {
                'id': 'id-for-fixed',
                'code': 'TEST25',
                'version': 1,
                'discount_type': 'fixed',
                'discount_value': 25000,
                'start_date': '2026-11-30T17:00:00Z',
                'end_date': '2026-12-04T16:59:59Z',
                'usage_limit': 10,
                'used_count': 2,
                'status': 'active',
                'publication': 'public',
              },
              {
                'id': 'id-for-percent',
                'code': 'TEST10',
                'version': 1,
                'discount_type': 'percent',
                'discount_value': 10,
                'used_count': null,
                'status': 'active',
                'publication': 'draft',
              },
            ],
          }),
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
    await tester.ensureVisible(
      find.byKey(const ValueKey('saved-voucher-id-for-fixed')),
    );
    expect(find.text('TEST25'), findsOneWidget);
    expect(find.text('Đã công bố'), findsOneWidget);
    expect(find.text('Ngừng công bố'), findsOneWidget);
    expect(find.text('Giảm 25.000đ'), findsOneWidget);
    expect(find.text('Hiệu lực 01/12/2026 – 04/12/2026'), findsOneWidget);
    expect(find.text('Đã dùng 2/10 lượt'), findsOneWidget);
    expect(find.textContaining('id-for-fixed'), findsNothing);
    expect(find.text('Giảm 10%'), findsOneWidget);
    expect(find.text('Chưa có số liệu lượt dùng'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'delete requires confirmation and preserves a voucher on conflict',
    (tester) async {
      final session = await createSession();
      var deletes = 0;
      final api = AdminApi(
        client: MockClient((request) async {
          if (request.method == 'DELETE') {
            expect(request.url.path, '/api/admin/manage/vouchers/voucher-1');
            expect(request.url.queryParameters['expectedVersion'], '2');
            if (++deletes == 1) {
              return http.Response('{"message":"Voucher đã dùng"}', 409);
            }
            return http.Response('{"success":true}', 200);
          }
          return http.Response(
            jsonEncode({
              'total': 1,
              'data': [
                {
                  'id': 'voucher-1',
                  'code': 'TEST25',
                  'version': 2,
                  'discount_type': 'fixed',
                  'discount_value': 25000,
                  'status': 'active',
                  'publication': 'draft',
                },
              ],
            }),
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
      final button = find.byKey(const ValueKey('delete-voucher-voucher-1'));
      expect(tester.widget<IconButton>(button).tooltip, 'Xóa voucher');
      Future<void> open() async {
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await open();
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(deletes, 0);
      for (var i = 0; i < 2; i++) {
        await open();
        await tester.tap(find.text('Xác nhận xóa'));
        await tester.pumpAndSettle();
        if (i == 0) expect(source.items.single.id, 'voucher-1');
      }
      expect(deletes, 2);
      expect(source.items, isEmpty);
      expect(button, findsNothing);
    },
  );

  test(
    'saves a backend draft and publishes only after the explicit action',
    () async {
      final row = <String, dynamic>{'id': 'voucher-1', 'version': 0};
      final api = AdminApi(
        client: MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer test-token');
          final body = jsonDecode(request.body) as Map;
          if (request.method == 'POST') {
            expect(request.url.path, '/api/admin/manage/vouchers');
            expect(body['publication'], 'draft');
            expect(body['discount_value'], 25000);
            expect(body['start_date'], '2026-11-30T17:00:00.000Z');
            expect(body['end_date'], '2026-12-04T16:59:59.999Z');
          } else {
            expect(request.url.path, '/api/admin/manage/vouchers/voucher-1');
            expect(body.remove('expected_version'), row['version']);
          }
          row.addAll(body.cast<String, dynamic>());
          row['version'] = (row['version'] as int) + 1;
          return http.Response(
            jsonEncode(row),
            request.method == 'POST' ? 201 : 200,
          );
        }),
      )..token = 'test-token';
      final source = ApiAdminVoucherSource(api);
      addTearDown(api.dispose);
      addTearDown(source.dispose);
      final draft = await source.save(
        const AdminFixedCoupon(
          code: 'TEST25',
          amount: 25000,
          minimumOrder: 100000,
          quantityLimit: 10,
          startDateLabel: '01/12/2026',
          expiryDateLabel: '04/12/2026',
        ),
      );
      expect(draft.publication, AdminVoucherPublication.draft);
      expect(draft.fields.expiryDateLabel, '04/12/2026');
      await source.publication(
        draft.id,
        draft.version,
        AdminVoucherPublication.published,
      );
      final published = source.items.single;
      expect(published.publication, AdminVoucherPublication.published);
      await expectLater(
        source.publication(
          draft.id,
          draft.version,
          AdminVoucherPublication.hidden,
        ),
        throwsStateError,
      );
      await source.publication(
        draft.id,
        published.version,
        AdminVoucherPublication.hidden,
      );
      expect(source.items.single.publication, AdminVoucherPublication.hidden);
      expect(source.items.single.version, 3);
    },
  );
}
