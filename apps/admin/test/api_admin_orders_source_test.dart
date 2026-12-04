import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/app/admin_scope.dart';
import 'package:lenlab_admin/features/orders/data/admin_orders_source.dart';
import 'package:lenlab_admin/features/orders/data/api_admin_orders_source.dart';
import 'package:lenlab_admin/features/orders/data/selected_orders_csv.dart';
import 'package:lenlab_admin/features/orders/presentation/admin_order_detail_page.dart';
import 'package:lenlab_admin/features/orders/presentation/admin_orders_content.dart';

import 'support/admin_test_session.dart';

void main() {
  testWidgets('edits pending recipient and refreshes the order', (
    tester,
  ) async {
    final session = await createSession();
    final order = <String, dynamic>{
      'id': 'server-id',
      'order_code': 'WOOL-TEST',
      'recipient_name': 'Old buyer',
      'phone': '0123456789',
      'total_amount': 210000,
      'status': 'pending',
      'updated_at': '2026-12-03T04:00:00Z',
    };
    var writes = 0;
    final api = AdminApi(
      client: MockClient((request) async {
        if (request.method == 'PATCH') {
          expect(request.url.path, '/api/admin/erp/orders/server-id/recipient');
          expect(jsonDecode(request.body), {
            'recipientName': 'New buyer',
            'phone': '0987654321',
            'expectedUpdatedAt': '2026-12-03T04:00:00Z',
          });
          if (++writes == 1) {
            return http.Response('{"message":"Order changed"}', 409);
          }
          order['recipient_name'] = 'New buyer';
          order['phone'] = '0987654321';
          order['status'] = 'confirmed';
        }
        if (request.url.path.endsWith('/history')) {
          return http.Response('[]', 200);
        }
        return http.Response(jsonEncode(order), 200);
      }),
    )..token = 'test-token';
    final source = ApiAdminOrdersSource(api);
    addTearDown(api.dispose);
    addTearDown(source.dispose);
    await tester.pumpWidget(
      AdminScope(
        session: session,
        child: MaterialApp(
          home: Scaffold(
            body: AdminOrderDetailPage(id: 'WOOL-TEST', source: source),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final edit = find.text('Sửa người nhận');
    await tester.ensureVisible(edit);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    final save = find.text('Lưu người nhận');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, ' New buyer ');
    await tester.enterText(fields.last, 'abc');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Nhập số điện thoại hợp lệ.'), findsOneWidget);
    expect(writes, 0);
    await tester.enterText(fields.last, '098 765 4321');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Order changed'), findsOneWidget);
    expect(find.text('098 765 4321'), findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(writes, 2);
    expect(find.text('New buyer'), findsWidgets);
    expect(edit, findsNothing);
  });

  testWidgets(
    'bulk order action checks each order and reports partial results',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final rows = [
        for (final id in ['1', '2', '3'])
          {
            'id': id,
            'order_code': 'WOOL-$id',
            'total_amount': 100000,
            'status': 'pending',
            'payment_method': id == '3' ? 'bank_transfer' : 'cod',
            'payment_status': id == '3' ? 'pending' : 'cod',
          },
      ];
      final writes = <String>[];
      final api = AdminApi(
        client: MockClient((request) async {
          final path = request.url.path;
          if (path == '/api/admin/orders') {
            return http.Response(
              jsonEncode({'page': 1, 'total': rows.length, 'data': rows}),
              200,
            );
          }
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode(
                rows.singleWhere(
                  (row) => row['order_code'] == request.url.pathSegments.last,
                ),
              ),
              200,
            );
          }
          expect(request.method, 'PATCH');
          final id =
              request.url.pathSegments[request.url.pathSegments.length - 2];
          writes.add(id);
          expect(jsonDecode(request.body), {
            'status': 'processing',
            'expectedStatus': 'pending',
          });
          if (id == '2')
            return http.Response('{"message":"Order changed"}', 409);
          rows.first['status'] = 'processing';
          return http.Response('{}', 200);
        }),
      )..token = 'test-token';
      final source = ApiAdminOrdersSource(api);
      addTearDown(api.dispose);
      addTearDown(source.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AdminOrdersContent(source: source)),
        ),
      );
      await tester.pumpAndSettle();
      final advance = find.text('Chuyển sang Đang xử lý');
      await tester.tap(find.byKey(const ValueKey('select-orders-page')));
      await tester.pumpAndSettle();
      expect(advance, findsNothing);
      await tester.tap(find.byKey(const ValueKey('select-order-WOOL-3')));
      await tester.pumpAndSettle();
      await tester.tap(advance);
      await tester.pumpAndSettle();
      expect(writes, isEmpty);
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();
      expect(writes, ['1', '2']);
      expect(find.textContaining('Đã cập nhật 1/2 đơn'), findsOneWidget);
      expect(find.text('Đang xử lý'), findsWidgets);
    },
  );

  test('order CSV escapes order codes and omits private contact fields', () {
    final bytes = selectedOrdersCsv([
      AdminOrderSummary(
        id: '="X,Y"',
        customerName: 'Private name',
        phone: '1234567890',
        placedAt: DateTime(2026, 12, 3),
        total: 120000,
        payment: AdminOrderPayment.bankTransfer,
        status: AdminOrderStatus.shipping,
        note: 'Private note',
      ),
    ]);
    expect(bytes.take(3), [0xef, 0xbb, 0xbf]);
    final contents = utf8.decode(bytes);
    expect(
      contents,
      contains('Mã đơn,Ngày đặt,Tổng tiền (VND),Thanh toán,Trạng thái\r\n'),
    );
    expect(
      contents,
      contains(
        '''"'=""X,Y""","2026-12-03",120000,"Chuyển khoản","Đang giao"\r\n''',
      ),
    );
    expect(contents, isNot(contains('Private')));
    expect(contents, isNot(contains('1234567890')));
  });
  testWidgets(
    'live orders select a row or visible page without writing to API',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = AdminApi(
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/admin/orders');
          final page = int.parse(request.url.queryParameters['page']!);
          return http.Response(
            jsonEncode({
              'page': page,
              'total': 6,
              'data': [
                for (var i = (page - 1) * 5 + 1; i <= (page == 1 ? 5 : 6); i++)
                  {
                    'order_code': 'WOOL-$i',
                    'recipient_name': 'Buyer $i',
                    'total_amount': 100000,
                    'status': 'pending',
                    'payment_method': i <= 2 ? 'bankTransfer' : 'cod',
                    'payment_status': switch (i) {
                      1 => 'pending',
                      2 => 'confirmed',
                      _ => 'cod',
                    },
                  },
              ],
            }),
            200,
          );
        }),
      )..token = 'test-token';
      final source = ApiAdminOrdersSource(api);
      addTearDown(api.dispose);
      addTearDown(source.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AdminOrdersContent(source: source)),
        ),
      );
      await tester.pumpAndSettle();
      final header = find.byKey(const ValueKey('select-orders-page'));
      final first = find.byKey(const ValueKey('select-order-WOOL-1'));
      expect(find.text('Xuất CSV'), findsNothing);
      expect(find.text('Chờ xác nhận'), findsOneWidget);
      expect(find.text('Đã xác nhận'), findsOneWidget);
      expect(find.text('Thu khi nhận hàng'), findsNWidgets(3));
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(header).value, isNull);
      expect(find.text('Đã chọn 1 đơn'), findsOneWidget);
      expect(find.text('Xuất CSV'), findsOneWidget);
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(find.text('Đã chọn 5 đơn'), findsOneWidget);
      expect(tester.widget<Checkbox>(header).value, isTrue);
      await tester.tap(find.text('Bỏ chọn'));
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(header).value, isFalse);
      expect(find.text('Xuất CSV'), findsNothing);
      await tester.tap(header);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Trang sau'));
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(header).value, isFalse);
      expect(find.textContaining('Đã chọn'), findsNothing);
      expect(find.byKey(const ValueKey('select-order-WOOL-6')), findsOneWidget);
    },
  );

  testWidgets(
    'pending transfer shows payment status without a manual confirmation action',
    (tester) async {
      final session = await createSession();
      final order = <String, dynamic>{
        'id': 'server-id',
        'order_code': 'WOOL-TEST',
        'total_amount': 210000,
        'payment_method': 'bankTransfer',
        'payment_status': 'pending',
        'status': 'pending',
      };
      final api = AdminApi(
        client: MockClient((request) async {
          expect(request.method, 'GET');
          if (request.url.path.endsWith('/history')) {
            return http.Response(
              '[{"type":"placed","at":"2026-12-03T04:00:00Z"}]',
              200,
            );
          }
          expect(request.url.path, '/api/admin/orders/by-code/WOOL-TEST');
          return http.Response(jsonEncode(order), 200);
        }),
      )..token = 'test-token';
      final source = ApiAdminOrdersSource(api);
      addTearDown(api.dispose);
      addTearDown(source.dispose);
      await tester.pumpWidget(
        AdminScope(
          session: session,
          child: MaterialApp(
            home: Scaffold(
              body: AdminOrderDetailPage(id: 'WOOL-TEST', source: source),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Xác nhận chuyển khoản'), findsNothing);
      expect(find.text('Trạng thái: Chờ xác nhận'), findsOneWidget);
      expect(find.text('Đơn hàng đã đặt'), findsOneWidget);
      expect(find.text('SePay đã xác nhận thanh toán'), findsNothing);
      expect(find.text('Bắt đầu giao hàng'), findsNothing);
    },
  );
  test(
    'uses the public code for display and transitions use the server id',
    () async {
      final order = <String, dynamic>{
        'id': 'server-id',
        'order_code': 'WOOL-TEST',
        'display_code': 'LEN-000123',
        'recipient_name': 'Test buyer',
        'total_amount': 210000,
        'shipping_fee': 30000,
        'discount': 0,
        'payment_method': 'bankTransfer',
        'payment_status': 'pending',
        'status': 'pending',
        'order_items': [
          {'quantity': 1, 'unit_price': 180000, 'variant': 'Standard'},
        ],
      };
      final writes = <String>[];
      final api = AdminApi(
        client: MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer test-token');
          if (request.method == 'PATCH') {
            expect(request.url.path, '/api/admin/erp/orders/server-id/status');
            final body = jsonDecode(request.body) as Map;
            expect(body['expectedStatus'], order['status']);
            final status = body['status'] as String;
            writes.add(status);
            order['status'] = status;
            return http.Response(jsonEncode(order), 200);
          }
          if (request.url.path == '/api/admin/orders') {
            expect(request.url.queryParameters, {
              'page': '1',
              'q': '#wool',
              'status': 'pending',
              'payment': 'bankTransfer',
            });
            return http.Response(
              jsonEncode({
                'page': 1,
                'total': 1,
                'data': [order],
              }),
              200,
            );
          }
          expect(request.url.path, '/api/admin/orders/by-code/WOOL-TEST');
          return http.Response(jsonEncode(order), 200);
        }),
      )..token = 'test-token';
      final source = ApiAdminOrdersSource(api);
      addTearDown(api.dispose);
      addTearDown(source.dispose);

      final list = await source.fetch(
        const AdminOrdersQuery(
          search: '#wool',
          status: AdminOrderStatus.pending,
          payment: AdminOrderPayment.bankTransfer,
        ),
      );
      expect(list.items.single.id, 'WOOL-TEST');
      expect(list.items.single.displayCode, 'LEN-000123');
      final detail = (await source.detail('WOOL-TEST'))!;
      expect(detail.summary.displayCode, 'LEN-000123');
      expect(detail.apiId, 'server-id');
      expect(detail.subtotal, 180000);
      expect(detail.shipping, 30000);
      expect(detail.summary.total, 210000);
      expect(detail.paymentStatusLabel, 'Chờ xác nhận');
      expect(detail.nextStatus, isNull);
      expect(detail.canCancel, isFalse);
      await expectLater(
        source.transition(
          'WOOL-TEST',
          AdminOrderStatus.pending,
          AdminOrderStatus.processing,
        ),
        throwsStateError,
      );
      expect(writes, isEmpty);

      order['payment_status'] = 'confirmed';
      order['status'] = 'processing';
      final confirmed = (await source.detail('WOOL-TEST'))!;
      expect(confirmed.paymentStatusLabel, 'Đã xác nhận');
      expect(confirmed.nextStatus, AdminOrderStatus.shipping);

      order['payment_method'] = 'cod';
      order['payment_status'] = 'pending';
      order['status'] = 'pending';
      expect(
        (await source.detail('WOOL-TEST'))!.paymentStatusLabel,
        'Thu khi nhận hàng',
      );
      const states = [
        AdminOrderStatus.pending,
        AdminOrderStatus.processing,
        AdminOrderStatus.shipping,
        AdminOrderStatus.delivered,
      ];
      for (var i = 0; i < states.length - 1; i++) {
        expect((await source.detail('WOOL-TEST'))!.nextStatus, states[i + 1]);
        await source.transition('WOOL-TEST', states[i], states[i + 1]);
      }
      expect(writes, ['processing', 'shipping', 'delivered']);
      expect(
        (await source.detail('WOOL-TEST'))!.summary.status,
        AdminOrderStatus.delivered,
      );
    },
  );
}
