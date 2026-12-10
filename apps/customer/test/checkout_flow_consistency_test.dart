import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_app.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';
import 'package:lenlab_customer/features/checkout/presentation/order_review_page.dart';
import 'package:lenlab_customer/features/checkout/presentation/payment_method_page.dart';
import 'package:lenlab_customer/features/checkout/presentation/widgets/payment_method_footer.dart';
import 'package:lenlab_customer/features/checkout/presentation/widgets/order_review_totals.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'voucher_evaluation_test.dart' as v;
import 'checkout_quote_test.dart' as q;

void main() {
  testWidgets('API voucher discount survives review and is rejected after a cart change', (t) async {
    final store = LenlabStore(repository: ApiLenlabRepository())..signedIn = true;
    final image = MockLenlabRepository().catalog.first.image;
    store.cart.clear();
    for (final price in [200000, 150000]) {
      store.cart.add(CartLine(Product(id: '$price', name: 'Item $price', price: price, image: image, category: 'Len')));
    }
    store.deliveryAddress = const Address(ownerId: mockCustomerAId);
    store.applyApiVoucher('SHOP50', 50000);
    await t.pumpWidget(CustomerScope(store: store, child: MaterialApp(
      home: const OrderReviewPage(),
      routes: {'/payment-method': (_) => const PaymentMethodPage()},
    )));
    await t.pumpAndSettle();
    await t.tap(find.text('Chọn thanh toán'));
    await t.pumpAndSettle();
    expect(t.widget<PaymentMethodFooter>(find.byType(PaymentMethodFooter)).total, 330000);
    store.applyApiVoucher('SHOP50', 40000);
    await t.pumpAndSettle();
    expect(t.widget<PaymentMethodFooter>(find.byType(PaymentMethodFooter)).total, 340000);
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    store.toggleCartLine(store.cart.last);
    await t.pumpAndSettle();
    await t.tap(find.text('Chọn thanh toán'));
    await t.pumpAndSettle();
    expect(find.text('Giỏ hàng đã đổi. Vui lòng chọn lại voucher.'), findsOneWidget);
    expect(find.byType(PaymentMethodPage), findsNothing);
  });
  for (final type in [
    VoucherRuleType.itemsFixed,
    VoucherRuleType.itemsPercentage,
    VoucherRuleType.shippingDiscountCapped,
  ]) {
    testWidgets('$type Review to Payment shares quote and blocks order', (
      t,
    ) async {
      final s = v.sample();
      final c = (await t.runAsync(() => q.apply(s, type: type)))!;
      s.configureCheckoutQuoteSource(q.source(s, c));
      await t.pumpWidget(CustomerApp(store: s, initialRoute: '/order-review'));
      await t.pumpAndSettle();
      final quote = s.checkoutQuote!;
      expect(
        t
            .widget<OrderReviewPaymentDetails>(
              find.byType(OrderReviewPaymentDetails),
            )
            .quote,
        same(quote),
      );
      await t.tap(find.text('Chọn thanh toán'));
      await t.pumpAndSettle();
      expect(
        t
            .widget<OrderReviewPaymentDetails>(
              find.byType(OrderReviewPaymentDetails),
            )
            .quote,
        same(quote),
      );
      final footer = t.widget<PaymentMethodFooter>(
        find.byType(PaymentMethodFooter),
      );
      expect(footer.total, quote.grandTotalVnd);
      expect(footer.onContinue, isNull);
      expect(s.orders.length, 4);
      expect(
        () => s.requireVoucherCheckoutReady(),
        throwsA(isA<RepositoryException>()),
      );
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Payment missing shipping has no legacy total or submit', (
    t,
  ) async {
    final s = v.sample();
    final c = (await t.runAsync(() => q.apply(s)))!;
    s.configureCheckoutQuoteSource(q.source(s, c, shipping: false));
    await t.pumpWidget(CustomerApp(store: s, initialRoute: '/payment-method'));
    await t.pumpAndSettle();
    final footer = t.widget<PaymentMethodFooter>(
      find.byType(PaymentMethodFooter),
    );
    expect(footer.total, isNull);
    expect(footer.onContinue, isNull);
    expect(s.checkoutQuote!.status, CheckoutQuoteStatus.needsContext);
    expect(find.text('Chọn hoặc bỏ voucher'), findsOneWidget);
  });
  testWidgets('exit from Payment returns to consistent legacy pricing', (
    t,
  ) async {
    final s = v.sample();
    final c = (await t.runAsync(() => q.apply(s)))!;
    s.configureCheckoutQuoteSource(q.source(s, c));
    await t.pumpWidget(CustomerApp(store: s, initialRoute: '/payment-method'));
    await t.pumpAndSettle();
    expect(s.checkoutQuote!.shippingFeeVnd, 17000);
    await t.ensureVisible(find.text('Chọn hoặc bỏ voucher'));
    await t.tap(find.text('Chọn hoặc bỏ voucher'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('voucher-exit')));
    await t.pumpAndSettle();
    expect(s.hasUnquotedVoucherSelection, isFalse);
    expect(s.checkoutQuote, isNull);
    t
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed('/payment-method');
    await t.pumpAndSettle();
    final footer = t.widget<PaymentMethodFooter>(
      find.byType(PaymentMethodFooter),
    );
    expect(footer.total, s.checkoutSubtotal + 30000);
    expect(footer.onContinue, isNotNull);
    expect(s.cart.single.quantity, 1);
    expect(s.orders.length, 4);
  });
  testWidgets(
    'retained submit cannot place order after address changed without notify',
    (t) async {
      final s = v.sample()
        ..deliveryAddress = const Address(ownerId: mockCustomerAId);
      await t.pumpWidget(
        CustomerApp(store: s, initialRoute: '/payment-method'),
      );
      await t.pumpAndSettle();
      final callback = t
          .widget<PaymentMethodFooter>(find.byType(PaymentMethodFooter))
          .onContinue!;
      s.deliveryAddress = const Address(
        ownerId: mockCustomerAId,
        name: 'Changed',
      );
      callback();
      await t.pumpAndSettle();
      expect(s.orders.length, 4);
      expect(s.cart.single.quantity, 1);
      expect(find.byKey(const ValueKey('cod-review-updated')), findsOneWidget);
    },
  );
  testWidgets(
    'direct bank route with new voucher does not create legacy preview',
    (t) async {
      final s = v.sample();
      await t.runAsync(() => q.apply(s));
      await t.pumpWidget(CustomerApp(store: s, initialRoute: '/bank-transfer'));
      await t.pumpAndSettle();
      expect(
        find.text('Chưa hỗ trợ chuyển khoản với voucher mới'),
        findsOneWidget,
      );
      expect(s.bankTransferReference, isNull);
      expect(s.checkoutPaymentMethod, CheckoutPaymentMethod.cod);
      expect(s.orders.length, 4);
    },
  );
}
