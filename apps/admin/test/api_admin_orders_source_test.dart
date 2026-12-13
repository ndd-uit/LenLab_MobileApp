import 'dart:async';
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
import 'package:lenlab_admin/features/orders/presentation/widgets/order_detail_cards.dart';

import 'support/admin_test_session.dart';

void main() {
  test(
    'API cancellation rechecks pending/unpaid and uses the server id',
    () async {
      final row = <String, dynamic>{
        'id': 'server-id',
        'order_code': 'WOOL-CANCEL',
        'display_code': 'LEN-000999',
        'recipient_name': 'Test',
        'total_amount': 30000,
        'status': 'pending',
        'payment_method': 'bankTransfer',
        'payment_status': 'pending',
        'order_items': <dynamic>[],
      };
      var writes = 0;
      final api = AdminApi(
        client: MockClient((request) async {
          if (request.method == 'PATCH') {
            writes++;
            expect(request.url.path, '/api/admin/erp/orders/server-id/status');
            expect(jsonDecode(request.body), {
              'status': 'cancelled',
              'expectedStatus': 'pending',
            });
            row['status'] = 'cancelled';
          }
          return http.Response(jsonEncode(row), 200);
        }),
      )..token = 'test-token';
      final source = ApiAdminOrdersSource(api);
      addTearDown(api.dispose);
      addTearDown(source.dispose);
      expect((await source.detail('WOOL-CANCEL'))!.canCancel, isTrue);
      row['payment_status'] = 'confirmed';
      expect((await source.detail('WOOL-CANCEL'))!.canCancel, isFalse);
      await expectLater(
        source.transition(
          'WOOL-CANCEL',
          AdminOrderStatus.pending,
          AdminOrderStatus.cancelled,
        ),
        throwsStateError,
      );
      expect(writes, 0);
      row['payment_status'] = 'pending';
      row['status'] = 'processing';
      expect((await source.detail('WOOL-CANCEL'))!.canCancel, isFalse);
      row['status'] = 'pending';
      row['payment_review_required'] = true;
      expect((await source.detail('WOOL-CANCEL'))!.canCancel, isFalse);
      row['payment_review_required'] = false;
      await source.transition(
        'WOOL-CANCEL',
        AdminOrderStatus.pending,
        AdminOrderStatus.cancelled,
      );
      expect(writes, 1);
      expect((await source.detail('WOOL-CANCEL'))!.canCancel, isFalse);
    },
  );
  test('flags a late bank payment for manual review instead of showing it as confirmed', () async {
    final api = AdminApi(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'id': 'late-order',
            'order_code': 'LEN-000123',
            'status': 'cancelled',
            'total_amount': 10000,
            'payment_method': 'bankTransfer',
            'payment_status': 'pending',
            'payment_review_required': true,
            'order_items': [],
          }),
          200,
        ),
      ),
    )..token = 'test-token';
    final source = ApiAdminOrdersSource(api);
    addTearDown(api.dispose);
    addTearDown(source.dispose);
    final order = (await source.detail('LEN-000123'))!;
    expect(order.paymentStatusLabel, contains('tiền về sau khi hủy/hết hạn'));
    expect(order.paymentStatusLabel, contains('liên hệ khách'));
  });

  testWidgets('order history recovers after retry', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrderHistoryCard(
            load: () async {
              if (++attempts == 1) throw StateError('offline');
              return [(label: 'Recovered', at: null)];
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thử lại lịch sử'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Recovered'), findsOneWidget);
    expect(attempts, 2);
  });

  test(
    'order detail reads account email, cover and matching variant SKU',
    () async {
      final product = {
        'name': 'Test product',
        'product_images': [
          {'url': 'other', 'is_primary': false},
          {'url': 'cover', 'is_primary': true},
        ],
        'product_variants': [
          {'name': 'Small', 'sku': 'S001'},
          {'name': 'Large', 'sku': 'L001'},
        ],
      };
      final api = AdminApi(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'order_code': 'LEN-000004',
              'status': 'delivered',
              'total_amount': 200,
              'users': {'email': 'buyer@example.test'},
              'order_items': [
                for (final variant in ['Large', 'Removed'])
                  {
                    'products': product,
                    'variant': variant,
                    if (variant == 'Removed') ...{
                      'variant_snapshot': {
                        'name': 'Removed',
                        'sku': 'EX-001',
                        'color': 'Kem',
                        'size': 'L',
                      },
                      'image_snapshot': 'old-image',
                    },
                    'quantity': 1,
                    'unit_price': 100,
                  },
              ],
            }),
            200,
          ),
        ),
      )..token = 'test-token';
      final source = ApiAdminOrdersSource(api);
      addTearDown(api.dispose);
      addTearDown(source.dispose);
      final order = (await source.detail('LEN-000004'))!;
      expect(order.email, 'buyer@example.test');
      expect(order.lines.first.imageUrl, 'cover');
      expect(order.lines.first.sku, 'L001');
      expect(order.lines.last.sku, 'EX-001');
      expect(order.lines.last.variant, 'Kem · L');
      expect(order.lines.last.imageUrl, 'old-image');
      expect(order.subtotal, 200);
    },
  );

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
          home: Scaffold(
            body: SingleChildScrollView(
              child: AdminOrdersContent(source: source),
            ),
          ),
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
              'total': 11,
              'data': [
                for (
                  var i = (page - 1) * 10 + 1;
                  i <= (page == 1 ? 10 : 11);
                  i++
                )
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
          home: Scaffold(
            body: SingleChildScrollView(
              child: AdminOrdersContent(source: source),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final header = find.byKey(const ValueKey('select-orders-page'));
      final first = find.byKey(const ValueKey('select-order-WOOL-1'));
      expect(find.text('Xuất CSV'), findsNothing);
      expect(find.text('Chờ xác nhận'), findsOneWidget);
      expect(find.text('Đã xác nhận'), findsOneWidget);
      expect(find.text('Thu khi nhận hàng'), findsNWidgets(8));
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(header).value, isNull);
      expect(find.text('Đã chọn 1 đơn'), findsOneWidget);
      expect(find.text('Xuất CSV'), findsOneWidget);
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(find.text('Đã chọn 10 đơn'), findsOneWidget);
      expect(tester.widget<Checkbox>(header).value, isTrue);
      await tester.tap(find.text('Bỏ chọn'));
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(header).value, isFalse);
      expect(find.text('Xuất CSV'), findsNothing);
      await tester.tap(header);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Trang sau'));
      await tester.tap(find.byTooltip('Trang sau'));
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(header).value, isFalse);
      expect(find.text('Đã chọn 10 đơn'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('select-order-WOOL-11')),
        findsOneWidget,
      );
      await tester.ensureVisible(header);
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(find.text('Đã chọn 11 đơn'), findsOneWidget);
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(find.text('Đã chọn 10 đơn'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('select-order-WOOL-11')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Trang trước'));
      await tester.tap(find.byTooltip('Trang trước'));
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(first).value, isTrue);
      expect(tester.widget<Checkbox>(header).value, isTrue);
      expect(find.text('Đã chọn 11 đơn'), findsOneWidget);
      await tester.ensureVisible(find.text('Bỏ chọn'));
      await tester.tap(find.text('Bỏ chọn'));
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(header).value, isFalse);
      expect(find.text('Xuất CSV'), findsNothing);
      await tester.tap(first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, 'Buyer');
      await tester.pumpAndSettle();
      expect(find.textContaining('Đã chọn'), findsNothing);
    },
  );

  testWidgets(
    'orders on different pages are processed together after confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final rows = [
        for (var i = 1; i <= 11; i++)
          <String, dynamic>{
            'id': '$i',
            'order_code': 'LEN-$i',
            'recipient_name': 'Buyer $i',
            'total_amount': 100000,
            'status': 'pending',
            'payment_method': 'cod',
            'payment_status': 'cod',
          },
      ];
      final gate = Completer<void>();
      var delayPage = true;
      final writes = <String>[];
      final rechecked = <String>[];
      final api = AdminApi(
        client: MockClient((request) async {
          if (request.url.path == '/api/admin/orders') {
            final page = int.parse(request.url.queryParameters['page']!);
            if (page == 2 && delayPage) await gate.future;
            return http.Response(
              jsonEncode({
                'page': page,
                'total': rows.length,
                'data': page == 1
                    ? rows.take(10).toList()
                    : rows.skip(10).toList(),
              }),
              200,
            );
          }
          if (request.method == 'GET') {
            final code = request.url.pathSegments.last;
            rechecked.add(code);
            return http.Response(
              jsonEncode(rows.singleWhere((r) => r['order_code'] == code)),
              200,
            );
          }
          final id =
              request.url.pathSegments[request.url.pathSegments.length - 2];
          writes.add(id);
          expect(jsonDecode(request.body), {
            'status': 'processing',
            'expectedStatus': 'pending',
          });
          if (id == '11')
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
          home: Scaffold(
            body: SingleChildScrollView(
              child: AdminOrdersContent(source: source),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final first = find.byKey(const ValueKey('select-order-LEN-1'));
      await tester.tap(first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Trang sau'));
      await tester.tap(find.byTooltip('Trang sau'));
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(first, findsOneWidget);
      expect(tester.widget<Checkbox>(first).onChanged, isNull);
      expect(
        tester
            .widget<OutlinedButton>(
              find.descendant(
                of: find.byTooltip('Trang sau'),
                matching: find.byType(OutlinedButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Xuất CSV'),
            )
            .onPressed,
        isNull,
      );
      delayPage = false;
      gate.complete();
      await tester.pumpAndSettle();
      final last = find.byKey(const ValueKey('select-order-LEN-11'));
      await tester.ensureVisible(last);
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(find.text('Đã chọn 2 đơn'), findsOneWidget);
      expect(
        find.text('Lựa chọn bao gồm đơn hàng ở các trang khác.'),
        findsOneWidget,
      );
      final advance = find.text('Chuyển sang Đang xử lý');
      await tester.ensureVisible(advance);
      await tester.tap(advance);
      await tester.pumpAndSettle();
      expect(find.text('Chuyển 2 đơn sang Đang xử lý?'), findsOneWidget);
      expect(writes, isEmpty);
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();
      expect(rechecked, ['LEN-1', 'LEN-11']);
      expect(writes, ['1', '11']);
      expect(find.textContaining('Đã cập nhật 1/2 đơn'), findsOneWidget);
      expect(find.textContaining('Đã chọn'), findsNothing);
      expect(tester.takeException(), isNull);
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
      expect(detail.canCancel, isTrue);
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
