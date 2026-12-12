import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/features/cart/presentation/widgets/cart_summary.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  testWidgets('no applied discount means no after-discount subtotal', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CartSummary(subtotal: 405000, discount: 0)),
      ),
    );
    expect(find.text('Tiền hàng sau giảm'), findsNothing);
    expect(find.text(money(405000)), findsOneWidget);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CartSummary(subtotal: 405000, discount: 50000)),
      ),
    );
    expect(find.text('Tiền hàng sau giảm'), findsOneWidget);
    expect(find.text(money(355000)), findsOneWidget);
  });
  for (final scenario in [
    (CheckoutQuoteStatus.loading, 'LOADING', 'Đang tính ưu đãi'),
    (CheckoutQuoteStatus.needsContext, 'ADDRESS_REQUIRED', 'Nhập địa chỉ'),
    (
      CheckoutQuoteStatus.needsContext,
      'SHIPPING_CONTEXT_REQUIRED',
      'Cần xác định phí',
    ),
    (CheckoutQuoteStatus.error, 'SOURCE_ERROR', 'Chưa tính được tổng tiền'),
    (
      CheckoutQuoteStatus.stale,
      'CONTEXT_CHANGED',
      'Thông tin tính tiền đã thay đổi',
    ),
  ]) {
    testWidgets(
      '${scenario.$1}/${scenario.$2}: status is small and never a total',
      (t) async {
        t.view.physicalSize = const Size(320, 720);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final store = LenlabStore();
        addTearDown(store.dispose);
        final quote = CheckoutQuote(
          id: 'feedback',
          version: 1,
          session: store.captureSession(),
          contextKey: 'feedback',
          lines: const [],
          status: scenario.$1,
          reason: scenario.$2,
          itemsSubtotalVnd: 1900000,
          itemsDiscountVnd: 10000,
        );
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(24),
                child: CartSummary(
                  subtotal: 1900000,
                  discount: 10000,
                  quote: quote,
                  useQuote: true,
                ),
              ),
            ),
          ),
        );
        expect(find.text('Tạm tính'), findsNothing);
        expect(find.text('—'), findsNothing);
        expect(find.text(money(1900000)), findsOneWidget);
        expect(find.text('-${money(10000)}'), findsOneWidget);
        expect(find.text('Chưa đủ thông tin'), findsNothing);
        final status = t.widget<Text>(
          find.byKey(const ValueKey('cart-quote-status')),
        );
        expect(status.data, contains(scenario.$3));
        expect(status.style!.fontSize, 14);
        expect(status.style!.fontWeight, isNot(FontWeight.w700));
        expect(find.text(money(1890000)), findsNothing);
        expect(quote.grandTotalVnd, isNull);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets('ready quote shows item amounts and the payable Cart total', (
    t,
  ) async {
    final store = LenlabStore();
    addTearDown(store.dispose);
    final quote = CheckoutQuote(
      id: 'ready',
      version: 1,
      session: store.captureSession(),
      contextKey: 'ready',
      lines: const [],
      status: CheckoutQuoteStatus.ready,
      reason: 'READY',
      itemsSubtotalVnd: 0,
      itemsDiscountVnd: 0,
      shippingFeeVnd: 0,
      shippingDiscountVnd: 0,
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CartSummary(
            subtotal: 0,
            discount: 0,
            quote: quote,
            useQuote: true,
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('cart-quote-status')), findsNothing);
    expect(find.text('—'), findsNothing);
    expect(find.text('Tạm tính'), findsNothing);
    expect(find.text(money(0)), findsNWidgets(3));
    expect(find.text('Tổng thanh toán'), findsOneWidget);
    expect(quote.grandTotalVnd, 0);
  });
  testWidgets('legacy subtotal and discount remain unchanged', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CartSummary(subtotal: 1900000, discount: 50000)),
      ),
    );
    expect(find.text('Tạm tính'), findsNothing);
    expect(find.text(money(1900000)), findsOneWidget);
    expect(find.text(money(1850000)), findsOneWidget);
    expect(find.text('Tiền hàng sau giảm'), findsOneWidget);
    expect(find.text('-${money(50000)}'), findsOneWidget);
    expect(find.byKey(const ValueKey('cart-quote-status')), findsNothing);
  });
}
