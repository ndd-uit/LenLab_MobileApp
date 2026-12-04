import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';
import 'package:lenlab_customer/features/checkout/presentation/widgets/bank_transfer_payment_dialog.dart';
import 'package:lenlab_customer/features/orders/data/api_order_source.dart';
import 'package:lenlab_customer/features/orders/presentation/order_detail_page.dart';
import 'package:lenlab_customer/shared/data/customer_api.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class _Auth implements CustomerAuthSource {
  @override
  Future<CustomerIdentity> signIn({
    required String identity,
    required String password,
  }) async =>
      CustomerIdentity(id: identity, name: identity, accessToken: identity);

  @override
  Future<CustomerIdentity> register({
    required String name,
    required String identity,
    required String password,
  }) => signIn(identity: identity, password: password);
}

void main() {
  const code = 'WOOL-01234567-89ab-cdef-0123-456789abcdef';
  const qr = {
    'qrUrl': 'https://vietqr.app/img?amount=30000',
    'bank': 'Fixture bank',
    'holder': 'Fixture holder',
    'account': 'fixture-account',
    'amount': 30000,
    'reference': 'LL0123456789ABCDEF0123456789ABCDEF',
  };

  Widget page(LenlabStore store, http.Client client) {
    const base = 'http://test/api';
    return CustomerScope(
      store: store,
      child: MaterialApp(
        home: OrderDetailPage(
          orderId: 'order-1',
          source: ApiOrderDetailSource(
            ApiOrders(store, client: client, baseUrl: base),
          ),
          paymentApi: CustomerApi(store, client: client, baseUrl: base),
        ),
      ),
    );
  }

  Map<String, Object> order({
    String method = 'bankTransfer',
    bool paid = false,
  }) => {
    'id': 'order-1',
    'order_code': code,
    'status': paid ? 'processing' : 'pending',
    'payment_method': method,
    'payment_status': paid
        ? 'confirmed'
        : method == 'cod'
        ? 'cod'
        : 'pending',
    'shipping_fee': 30000,
    'order_items': [],
  };

  http.Response response(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'Content-Type': 'application/json; charset=utf-8'},
  );

  testWidgets('Reopens pending QR and reloads paid order after closing', (
    tester,
  ) async {
    final store = LenlabStore(
      repository: ApiLenlabRepository(),
      authSource: _Auth(),
    );
    addTearDown(store.dispose);
    await store.signIn(identity: 'buyer', password: 'test');
    var paid = false;
    var qrLoads = 0;
    final client = MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer buyer');
      expect(request.method, 'GET');
      if (request.url.path == '/api/orders/order-1') {
        return response(order(paid: paid));
      }
      expect(request.url.path, '/api/payments/bank-transfer/$code');
      qrLoads++;
      return response(qr);
    });
    await tester.pumpWidget(page(store, client));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở mã QR'));
    await tester.pumpAndSettle();
    final dialog = tester.widget<BankTransferPaymentDialog>(
      find.byType(BankTransferPaymentDialog),
    );
    expect(dialog.reference, qr['reference']);
    expect(dialog.amount, qr['amount']);
    expect(qrLoads, 1);
    paid = true;
    await tester.tap(find.text('Về đơn hàng'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đã xác nhận thanh toán'), findsOneWidget);
    expect(find.text('Mở mã QR'), findsNothing);
    expect(find.text('Kiểm tra thanh toán'), findsNothing);
  });

  testWidgets('QR failure can be retried and COD never exposes QR', (
    tester,
  ) async {
    final store = LenlabStore(
      repository: ApiLenlabRepository(),
      authSource: _Auth(),
    );
    addTearDown(store.dispose);
    await store.signIn(identity: 'buyer', password: 'test');
    var method = 'bankTransfer';
    var qrLoads = 0;
    final client = MockClient((request) async {
      if (request.url.path == '/api/orders/order-1') {
        return response(order(method: method));
      }
      qrLoads++;
      return response({...qr, 'amount': 30001});
    });
    await tester.pumpWidget(page(store, client));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở mã QR'));
    await tester.pumpAndSettle();
    expect(find.byType(BankTransferPaymentDialog), findsNothing);
    expect(find.text('Mở mã QR'), findsOneWidget);
    expect(qrLoads, 1);
    method = 'cod';
    await tester.tap(find.text('Kiểm tra thanh toán'));
    await tester.pumpAndSettle();
    expect(find.text('Mở mã QR'), findsNothing);
    expect(qrLoads, 1);
  });

  testWidgets('A delayed payment response is discarded on account change', (
    tester,
  ) async {
    final store = LenlabStore(
      repository: ApiLenlabRepository(),
      authSource: _Auth(),
    );
    addTearDown(store.dispose);
    await store.signIn(identity: 'buyer', password: 'test');
    final pending = Completer<http.Response>();
    final client = MockClient((request) async {
      if (request.url.path == '/api/orders/order-1') {
        return response(
          order(
            method: request.headers['authorization'] == 'Bearer other'
                ? 'cod'
                : 'bankTransfer',
          ),
        );
      }
      return pending.future;
    });
    await tester.pumpWidget(page(store, client));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở mã QR'));
    await tester.pump();
    await store.signIn(identity: 'other', password: 'test');
    await tester.pumpAndSettle();
    pending.complete(response(qr));
    await tester.pumpAndSettle();
    expect(find.byType(BankTransferPaymentDialog), findsNothing);
    expect(find.text('Mở mã QR'), findsNothing);
  });
}
