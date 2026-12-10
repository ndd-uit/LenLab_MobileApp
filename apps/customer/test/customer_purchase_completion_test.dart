import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_app.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/products/presentation/widgets/merino_variant_sheet.dart';
import 'package:lenlab_customer/features/checkout/presentation/widgets/payment_method_footer.dart';
import 'package:lenlab_customer/features/checkout/presentation/widgets/order_review_totals.dart';
import 'package:lenlab_customer/features/orders/presentation/order_detail_page.dart';
import 'package:lenlab_customer/features/orders/presentation/order_list_page.dart';
import 'package:lenlab_customer/features/orders/presentation/widgets/order_detail_actions.dart';
import 'package:lenlab_customer/features/orders/presentation/widgets/order_action_button.dart';
import 'package:lenlab_customer/features/orders/presentation/widgets/order_detail_information.dart';
import 'package:lenlab_customer/features/orders/presentation/widgets/order_list_card.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'address_test.dart' as address;

LenlabStore sample() {
  final s = LenlabStore(
    repository: MockLenlabRepository(latency: Duration.zero),
  )..signedIn = true;
  addTearDown(s.dispose);
  return s;
}

Future<void> mount(WidgetTester t, Widget child, {bool settle = true}) async {
  t.view.physicalSize = const Size(430, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(child);
  if (settle) {
    await t.pumpAndSettle();
  } else {
    await t.pump();
  }
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

class Detail implements OrderDetailSource {
  Detail(this.result);
  final Future<Order?> result;
  @override
  Future<Order?> load(String id) => result;
}

class History implements OrderListSource {
  History(this.result);
  final Future<List<Order>> result;
  @override
  Future<List<Order>> load({OrderState? state}) => result;
}

Widget detailHost(LenlabStore s, String id, {OrderDetailSource? source}) =>
    CustomerScope(
      store: s,
      child: MaterialApp(
        theme: P2.theme(),
        home: OrderDetailPage(orderId: id, source: source),
      ),
    );
Widget listHost(LenlabStore s, OrderListSource source) => CustomerScope(
  store: s,
  child: MaterialApp(
    theme: P2.theme(),
    home: OrderListPage(source: source),
  ),
);
void main() {
  for (final code in ['', 'LEN50']) {
    testWidgets(
      'catalog variant cart checkout $code confirmation actual history and snapshot',
      (t) async {
        final s = sample()..coupon = code;
        s.cart.clear();
        await mount(t, CustomerApp(store: s, initialRoute: '/products'));
        final nav = t.state<NavigatorState>(find.byType(Navigator));
        await t.enterText(find.byType(TextField), 'Merino');
        await t.pumpAndSettle();
        await tap(t, find.text('Khăn Len Merino Thủ Công').first);
        await tap(t, find.text('Thêm vào giỏ'));
        expect(find.byType(MerinoVariantSheet), findsOneWidget);
        await tap(t, find.text('Nâu').last);
        await tap(t, find.text('200 cm').last);
        await tap(t, find.text('+').last);
        await tap(t, find.byKey(const ValueKey('variant-confirm')));
        expect(s.cart.single.variant, 'Nâu · 200cm');
        expect(s.cart.single.quantity, 2);
        nav.pushNamed('/cart');
        await t.pumpAndSettle();
        final repo = s.repository as MockLenlabRepository;
        s.addToCart(repo.catalog.first, 1, 'not selected');
        s.toggleCartLine(s.cart.last);
        final unselected = s.cart.last;
        await t.pumpAndSettle();
        final expectedSubtotal = s.checkoutSubtotal;
        final expectedDiscount = s.checkoutDiscount;
        await tap(t, find.text('Thanh toán'));
        await address.chooseSaved(t);
        await tap(t, find.text('Xem lại đơn hàng'));
        final totals = t
            .widget<OrderReviewPaymentDetails>(
              find.byType(OrderReviewPaymentDetails),
            )
            .totals;
        expect(totals.subtotal, expectedSubtotal);
        expect(totals.discount, expectedDiscount);
        expect(totals.shipping, 30000);
        await tap(t, find.text('Chọn thanh toán'));
        final button = t.widget<PaymentMethodFooter>(
          find.byType(PaymentMethodFooter),
        );
        expect(button.total, totals.total);
        button.onContinue!();
        button.onContinue!();
        await t.pumpAndSettle();
        expect(find.text('Đặt hàng thành công!'), findsOneWidget);
        expect(s.orders.length, 5);
        final order = s.orders.first;
        expect(order.couponCode, code.isEmpty ? null : code);
        expect(order.total, totals.total);
        expect(order.lines.single.quantity, 2);
        expect(order.lines.single.variant, 'Nâu · 200cm');
        expect(s.cart.single, same(unselected));
        await tap(t, find.text('Xem chi tiết đơn hàng'));
        expect(
          t
              .widget<OrderDetailInformation>(
                find.byType(OrderDetailInformation),
              )
              .order,
          same(order),
        );
        expect(find.text('Hủy đơn hàng'), findsNothing);
        nav.pushNamed('/orders');
        await t.pumpAndSettle();
        expect(
          t
              .widget<OrderListCard>(find.byKey(ValueKey('order-${order.id}')))
              .order,
          same(order),
        );
        expect(s.orders.where((o) => o.id == order.id).length, 1);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'foreign history injected source is rejected without exposing cards',
    (t) async {
      final s = sample();
      final foreign = Order(
        id: 'PRIVATE',
        ownerId: mockCustomerB.id,
        lines: [],
        address: const Address(ownerId: 'customer-demo-b'),
      );
      await mount(t, listHost(s, History(Future.value([foreign]))));
      expect(find.text('Không thể tải danh sách đơn hàng'), findsOneWidget);
      expect(find.byType(OrderListCard), findsNothing);
      expect(find.textContaining('PRIVATE'), findsNothing);
    },
  );
  for (final wrong in ['id', 'owner']) {
    testWidgets('detail rejects wrong $wrong from injected source', (t) async {
      final s = sample();
      final original = s.orders.first;
      final bad = Order(
        id: wrong == 'id' ? 'WRONG' : original.id,
        ownerId: wrong == 'owner' ? mockCustomerB.id : s.userId,
        lines: original.lines,
        address: original.address,
        state: OrderState.delivered,
      );
      await mount(
        t,
        detailHost(s, original.id, source: Detail(Future.value(bad))),
      );
      expect(find.text('Không thể tải chi tiết đơn hàng'), findsOneWidget);
      expect(find.byType(OrderDetailInformation), findsNothing);
      expect(find.byType(OrderDetailActions), findsNothing);
    });
  }
  testWidgets(
    'detail ID can change on same widget state without showing prior order',
    (t) async {
      final s = sample();
      await mount(t, detailHost(s, s.orders.first.id));
      await t.pumpWidget(detailHost(s, s.orders.last.id));
      await t.pumpAndSettle();
      expect(
        t
            .widget<OrderDetailInformation>(find.byType(OrderDetailInformation))
            .order,
        same(s.orders.last),
      );
    },
  );
  testWidgets('replaced detail source ignores prior pending result', (t) async {
    final s = sample(), pending = Completer<Order?>();
    final id = s.orders.first.id;
    await mount(
      t,
      detailHost(s, id, source: Detail(pending.future)),
      settle: false,
    );
    await t.pumpWidget(
      detailHost(s, id, source: Detail(Future.value(s.orders.first))),
    );
    await t.pumpAndSettle();
    pending.completeError(StateError('Old request'));
    await t.pumpAndSettle();
    expect(
      t
          .widget<OrderDetailInformation>(find.byType(OrderDetailInformation))
          .order,
      same(s.orders.first),
    );
    expect(t.takeException(), isNull);
  });
  testWidgets('replaced history source ignores prior pending result', (
    t,
  ) async {
    final s = sample(), pending = Completer<List<Order>>();
    await mount(t, listHost(s, History(pending.future)), settle: false);
    await t.pumpWidget(listHost(s, History(Future.value([s.orders.first]))));
    await t.pumpAndSettle();
    pending.complete([s.orders.last]);
    await t.pumpAndSettle();
    expect(find.byKey(ValueKey('order-${s.orders.first.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('order-${s.orders.last.id}')), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'retained order actions cannot navigate after logout and B login',
    (t) async {
      final s = sample();
      await mount(t, CustomerApp(store: s, initialRoute: '/order-detail'));
      final nav = t.state<NavigatorState>(find.byType(Navigator));
      nav.pushNamed('/order-detail', arguments: s.orders.first.id);
      await t.pumpAndSettle();
      final button = t.widget<OrderActionButton>(
        find.widgetWithText(OrderActionButton, 'Hỗ trợ'),
      );
      s.logout();
      await t.runAsync(
        () => s.signIn(identity: mockCustomerB.email, password: 'mock'),
      );
      await t.pumpAndSettle();
      button.onPressed!();
      await t.pumpAndSettle();
      expect(find.text('Hỗ trợ'), findsNothing);
      expect(s.userId, mockCustomerB.id);
      expect(s.orders, isEmpty);
      expect(t.takeException(), isNull);
    },
  );
}
