import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/app/admin_scope.dart';
import 'package:lenlab_admin/app/admin_session.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/customers/data/api_admin_customers_source.dart';
import 'package:lenlab_admin/features/customers/presentation/admin_customer_detail_page.dart';
import 'package:lenlab_admin/features/customers/presentation/admin_customers_content.dart';
import 'package:lenlab_admin/features/customers/presentation/widgets/customers_header.dart';
import 'package:lenlab_admin/features/reviews/data/api_admin_reviews_source.dart';
import 'package:lenlab_admin/features/reviews/presentation/admin_reviews_page.dart';

import 'support/admin_test_session.dart';

AdminApi _api(Object Function(http.Request) respond) {
  final api = AdminApi(
    baseUrl: 'https://test.invalid/api',
    client: MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer admin-local');
      return http.Response.bytes(
        utf8.encode(jsonEncode(respond(request))),
        200,
      );
    }),
  )..setSession('admin-local', 'admin-id', 'Admin');
  addTearDown(api.dispose);
  return api;
}

void main() {
  testWidgets('live customer list locks and unlocks only customers', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var status = 'active';
    final writes = <String>[];
    final api = _api((request) {
      if (request.method == 'PATCH') {
        expect(request.url.path, '/api/admin/users/c1/status');
        status = (jsonDecode(request.body) as Map)['status'] as String;
        writes.add(status);
        return {'success': true, 'userId': 'c1', 'status': status};
      }
      expect(request.url.path, '/api/admin/users');
      expect(request.url.queryParameters['page'], '1');
      return {
        'page': 1,
        'total': 2,
        'data': [
          {
            'id': 'c1',
            'full_name': 'Khách thử',
            'role': 'customer',
            'status': status,
          },
          {
            'id': 'a1',
            'full_name': 'Admin thử',
            'role': 'admin',
            'status': 'active',
          },
        ],
      };
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const CustomersHeader(live: true),
                AdminCustomersContent(
                  source: ApiAdminCustomersSource(api),
                  live: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final action = find.byKey(const ValueKey('customer-status-c1'));
    expect(find.byKey(const ValueKey('customer-status-a1')), findsNothing);
    expect(find.text('Thêm người dùng'), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
    await tester.tap(action);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(writes, isEmpty);
    for (final label in ['Khóa tài khoản', 'Mở khóa tài khoản']) {
      expect(tester.widget<IconButton>(action).tooltip, '$label Khách thử');
      await tester.tap(action);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, label));
      await tester.pumpAndSettle();
    }
    expect(writes, ['inactive', 'active']);
  });

  testWidgets(
    'customer status requires confirmation and reloads both directions',
    (tester) async {
      var status = 'active';
      final writes = <String>[];
      final api = _api((request) {
        switch ((request.method, request.url.path)) {
          case ('GET', '/api/admin/users/c1'):
            return {
              'id': 'c1',
              'email': 'buyer@example.test',
              'full_name': 'Khách thử',
              'role': 'customer',
              'status': status,
            };
          case ('GET', '/api/admin/users/c1/orders'):
            return [];
          case ('GET', '/api/admin/erp/customers/c1'):
            return {'id': 'c1', 'addresses': []};
          case ('PATCH', '/api/admin/users/c1/status'):
            status = (jsonDecode(request.body) as Map)['status'] as String;
            writes.add(status);
            return {'success': true, 'userId': 'c1', 'status': status};
          default:
            throw StateError(request.url.toString());
        }
      });
      final session = AdminSession(source: ImmediateTestAuth(), api: api);
      addTearDown(session.dispose);
      await session.signIn('admin', 'test');
      api.setSession('admin-local', 'admin-id', 'Admin');
      await tester.pumpWidget(
        AdminScope(
          session: session,
          child: MaterialApp(
            home: Scaffold(
              body: AdminCustomerDetailPage(
                id: 'c1',
                source: ApiAdminCustomersSource(api),
                live: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final toggle = find.byType(Switch);
      expect(find.text('Quay lại'), findsNothing);
      expect(find.text('Đóng'), findsOneWidget);
      expect(find.text('Lý do khóa / Mở khóa'), findsNothing);
      expect(find.text('Ghi chú thêm'), findsNothing);
      expect(find.text('Ghi chú nội bộ'), findsOneWidget);
      expect(find.text('Chưa đặt địa chỉ mặc định'), findsOneWidget);
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(writes, isEmpty);
      for (final action in ['Khóa tài khoản', 'Mở khóa tài khoản']) {
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, action));
        await tester.pumpAndSettle();
        expect(tester.widget<Switch>(toggle).value, action == 'Khóa tài khoản');
      }
      expect(writes, ['inactive', 'active']);
    },
  );

  testWidgets('new review reply and edit are saved to the selected review', (
    tester,
  ) async {
    String? reply;
    var comment = 'Đã nhận hàng';
    final writes = <String>[];
    final api = _api((request) {
      switch ((request.method, request.url.path)) {
        case ('GET', '/api/admin/manage/reviews'):
          return {
            'total': 1,
            'data': [
              {
                'id': 'r1',
                'rating': 5,
                'comment': comment,
                'users': {'full_name': 'Lan Nguyễn'},
                'photos': ['https://test.invalid/review.png'],
                'is_visible': true,
                'admin_reply': reply,
              },
            ],
          };
        case ('PATCH', '/api/admin/manage/reviews/r1'):
          reply = (jsonDecode(request.body) as Map)['admin_reply'] as String;
          writes.add(reply!);
          return {'id': 'r1', 'admin_reply': reply};
        default:
          throw StateError(request.url.toString());
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminReviewsPage(source: ApiAdminReviewsSource(api)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('LN'), findsOneWidget);
    expect(find.textContaining('Chỉ xem đánh giá'), findsNothing);
    expect(find.byKey(const ValueKey('reviews-filter-hidden')), findsNothing);
    final photo = find.byTooltip('Mở ảnh đánh giá 1');
    await tester.ensureVisible(photo);
    await tester.tap(photo);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Đóng ảnh'));
    await tester.pumpAndSettle();
    comment = 'Len đẹp';
    await tester.tap(find.byTooltip('Tải lại đánh giá'));
    await tester.pumpAndSettle();
    expect(find.text('Len đẹp'), findsOneWidget);
    final action = find.byKey(const ValueKey('review-reply-r1'));
    final input = find.byKey(const ValueKey('review-reply-input'));
    final save = find.widgetWithText(FilledButton, 'Lưu phản hồi');
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(writes, isEmpty);
    await tester.enterText(input, '  Cảm ơn bạn  ');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Cảm ơn bạn'), findsOneWidget);
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(input).controller!.text, 'Cảm ơn bạn');
    await tester.enterText(input, 'Cảm ơn bạn đã mua hàng');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(writes, ['Cảm ơn bạn', 'Cảm ơn bạn đã mua hàng']);
    expect(find.text('Cảm ơn bạn đã mua hàng'), findsOneWidget);
  });
}
