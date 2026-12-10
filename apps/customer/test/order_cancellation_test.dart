import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/orders/presentation/api_order_actions.dart';
import 'package:lenlab_customer/shared/data/customer_api.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class CancelApi extends CustomerApi {
  CancelApi(super.store);
  int calls = 0;
  final response = Completer<dynamic>();
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
  }) {
    expect(path, '/orders/order-id/cancel');
    expect(method, 'POST');
    expect(body, isNull);
    calls++;
    return response.future;
  }
}

void main() {
  for (final outcome in [
    'success',
    'failure',
    'logout',
    'bad-response',
    'dismiss',
  ]) {
    testWidgets('cancel confirmation and $outcome keep owner and busy guards', (
      tester,
    ) async {
      final store = LenlabStore()..signedIn = true;
      addTearDown(store.dispose);
      final seed = store.orders.first;
      final owner = store.currentUser!.id;
      final order = Order(
        id: 'order-id',
        ownerId: owner,
        lines: seed.lines,
        address: seed.address,
        paymentMethod: CheckoutPaymentMethod.cod,
        payment: PaymentState.cod,
      );
      final api = CancelApi(store);
      var reloads = 0;
      await tester.pumpWidget(
        CustomerScope(
          store: store,
          child: MaterialApp(
            theme: P2.theme(),
            home: Scaffold(
              body: ApiOrderActions(
                order: order,
                canReview: false,
                api: api,
                onCancelled: () => reloads++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy đơn'));
      await tester.pumpAndSettle();
      expect(api.calls, 0);
      if (outcome == 'dismiss') {
        await tester.tap(find.text('Giữ đơn'));
        await tester.pumpAndSettle();
        expect(api.calls, 0);
        return;
      }
      await tester.tap(find.text('Xác nhận hủy'));
      await tester.pumpAndSettle();
      expect(api.calls, 1);
      expect(find.text('Đang hủy…'), findsOneWidget);
      await tester.tap(find.text('Đang hủy…'));
      expect(api.calls, 1);
      if (outcome == 'logout') store.logout();
      if (outcome == 'failure') {
        api.response.completeError(
          const RepositoryException('Đơn đã thay đổi'),
        );
      } else {
        api.response.complete({
          'id': order.id,
          'user_id': outcome == 'bad-response' ? 'another-owner' : owner,
          'status': 'cancelled',
        });
      }
      await tester.pumpAndSettle();
      expect(reloads, outcome == 'success' ? 1 : 0);
      expect(
        order.state,
        OrderState.pending,
      ); // No optimistic or cross-session mutation.
      if (outcome == 'failure')
        expect(find.text('Đơn đã thay đổi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  for (final state in OrderState.values.where((s) => s != OrderState.pending)) {
    testWidgets('$state never offers customer cancellation', (tester) async {
      final store = LenlabStore()..signedIn = true;
      addTearDown(store.dispose);
      final order = store.orders.first..state = state;
      await tester.pumpWidget(
        CustomerScope(
          store: store,
          child: MaterialApp(
            home: Scaffold(
              body: ApiOrderActions(
                order: order,
                canReview: false,
                onCancelled: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hủy đơn'), findsNothing);
    });
  }
  testWidgets('paid pending order does not offer cancellation', (tester) async {
    final store = LenlabStore()..signedIn = true;
    addTearDown(store.dispose);
    final seed = store.orders.first;
    final order = Order(
      id: 'paid',
      ownerId: store.currentUser!.id,
      lines: seed.lines,
      address: seed.address,
      paymentMethod: CheckoutPaymentMethod.bankTransfer,
      payment: PaymentState.confirmed,
    );
    await tester.pumpWidget(
      CustomerScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: ApiOrderActions(
              order: order,
              canReview: false,
              onCancelled: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hủy đơn'), findsNothing);
  });
}
