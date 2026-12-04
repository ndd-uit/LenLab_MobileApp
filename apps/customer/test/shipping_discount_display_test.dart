import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_app.dart';
import 'package:lenlab_customer/features/cart/presentation/widgets/cart_voucher.dart';
import 'package:lenlab_customer/features/cart/presentation/widgets/cart_summary.dart';
import 'package:lenlab_customer/features/checkout/data/mock_checkout_quote_source.dart';
import 'package:lenlab_customer/features/checkout/presentation/order_review_styles.dart';
import 'package:lenlab_customer/features/checkout/presentation/widgets/checkout_quote_builder.dart';
import 'package:lenlab_customer/features/checkout/presentation/widgets/order_review_totals.dart';
import 'package:lenlab_customer/features/vouchers/data/voucher_source.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'checkout_quote_test.dart' as q;
import 'voucher_evaluation_test.dart' as v;
import 'voucher_navigation_test.dart' as navigation;

const captureKey = ValueKey('r5-capture');

Future<void> mount(
  WidgetTester t,
  Widget child, {
  double width = 390,
  double scale = 1,
}) async {
  t.view.physicalSize = Size(width, 1250);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(RepaintBoundary(key: captureKey, child: child));
  await t.pumpAndSettle();
}

Future<void> screenshot(WidgetTester t, String name) async {
  final boundary = t.renderObject<RenderRepaintBoundary>(
    find.byKey(captureKey),
  );
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/r5-display/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

Finder row(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(Row)).first;
void expectAmount(String label, int value, {bool negative = false}) => expect(
  find.descendant(
    of: row(label),
    matching: find.text('${negative ? '-' : ''}${reviewMoney(value)}'),
  ),
  findsOneWidget,
);

Future<CheckoutQuote> setup(
  LenlabStore s,
  VoucherRuleType type, {
  int gross = 17000,
  int eligible = 12000,
  int amount = 10000,
}) async {
  s.deliveryAddress = s.addresses.single;
  final campaign = q.campaign(v.rules(type: type, amount: amount, cap: 5000));
  final public = MockPublicCampaignSource(s, campaigns: [campaign]);
  final usage = MockCustomerVoucherUsageSource(s, usage: []);
  final provider = MockShippingPreviewSource(
    s,
    clock: () => v.now,
    loader: (c) async => ShippingPreview.ready(
      contextKey: c.key,
      session: c.session,
      grossShippingFeeVnd: gross,
      eligibleShippingFeeVnd: eligible,
    ),
  );
  await s.evaluateVoucher(
    v.evaluator(s, [campaign], shippingSource: provider),
    campaignId: campaign.id,
  );
  s.configureCheckoutQuoteSource(
    MockCheckoutQuoteSource(
      s,
      campaigns: public,
      usage: usage,
      shippingSource: provider,
      clock: () => v.now,
    ),
  );
  return (await s.requestCheckoutQuote())!;
}

class IncompleteQuote implements CheckoutQuoteSource {
  IncompleteQuote(this.status);
  final CheckoutQuoteStatus status;
  @override
  Future<CheckoutQuote> load(CheckoutQuoteRequest r) async => CheckoutQuote(
    id: 'test-incomplete',
    version: 1,
    session: r.context.session,
    contextKey: r.key,
    lines: r.context.lines,
    campaignId: r.campaignId,
    status: status,
    reason: 'SHIPPING_CONTEXT_REQUIRED',
    itemsSubtotalVnd: r.context.subtotal,
    itemsDiscountVnd: 10000,
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final font in {
      'BeVietnamPro': 'BeVietnamPro-Regular.ttf',
      'PlayfairDisplay': 'PlayfairDisplay.ttf',
    }.entries) {
      final loader = FontLoader('packages/lenlab_shared/${font.key}');
      loader.addFont(
        rootBundle.load('packages/lenlab_shared/assets/fonts/${font.value}'),
      );
      if (font.key == 'BeVietnamPro') {
        loader.addFont(
          rootBundle.load(
            'packages/lenlab_shared/assets/fonts/BeVietnamPro-Bold.ttf',
          ),
        );
      }
      await loader.load();
    }
  });

  for (final c in [
    ('fixed', VoucherRuleType.itemsFixed, 17000, 12000, 10000, 10000, 0, 52000),
    (
      'percent',
      VoucherRuleType.itemsPercentage,
      17000,
      12000,
      10000,
      5000,
      0,
      57000,
    ),
    (
      'capped',
      VoucherRuleType.shippingDiscountCapped,
      17000,
      12000,
      10000,
      0,
      10000,
      52000,
    ),
    (
      'full-partial',
      VoucherRuleType.shippingFreeFull,
      17000,
      12000,
      10000,
      0,
      12000,
      50000,
    ),
    (
      'full-all',
      VoucherRuleType.shippingFreeFull,
      17000,
      17000,
      10000,
      0,
      17000,
      45000,
    ),
    (
      'cap-exceeds-eligible',
      VoucherRuleType.shippingDiscountCapped,
      17000,
      12000,
      50000,
      0,
      12000,
      50000,
    ),
    ('zero-fee', VoucherRuleType.shippingFreeFull, 0, 0, 10000, 0, 0, 45000),
  ]) {
    testWidgets(
      '${c.$1}: Cart and Review separate item/ship savings and preserve quote total',
      (t) async {
        final s = v.sample();
        final quote = (await t.runAsync(
          () => setup(s, c.$2, gross: c.$3, eligible: c.$4, amount: c.$5),
        ))!;
        final before = navigation.snapshot(s);
        await mount(t, CustomerApp(store: s, initialRoute: '/cart'));
        final label = c.$6 > 0
            ? 'Ước tính giảm tiền hàng ${money(c.$6)}'
            : c.$7 > 0
            ? 'Ước tính giảm phí ship ${money(c.$7)}'
            : 'Kiểm tra ưu đãi đã chọn';
        expect(
          find.descendant(
            of: find.byType(CartVoucher),
            matching: find.text(label),
          ),
          findsOneWidget,
        );
        expect(t.widget<CartSummary>(find.byType(CartSummary)).discount, c.$6);
        if (c.$1 == 'capped') await screenshot(t, 'cart-capped');
        navigation.nav(t).pushNamed('/order-review');
        await t.pumpAndSettle();
        final details = t.widget<OrderReviewPaymentDetails>(
          find.byType(OrderReviewPaymentDetails),
        );
        expect(details.quote, same(quote));
        expectAmount('Tiền hàng', 45000);
        expectAmount('Phí vận chuyển', c.$3);
        expectAmount('Giảm tiền hàng', c.$6, negative: c.$6 > 0);
        if (c.$7 > 0) {
          expectAmount('Giảm phí vận chuyển', c.$7, negative: true);
          expect(
            find.text('Còn thanh toán: ${reviewMoney(c.$3 - c.$7)}'),
            findsOneWidget,
          );
        } else {
          expect(find.text('Giảm phí vận chuyển'), findsNothing);
          expect(find.textContaining('Còn thanh toán:'), findsNothing);
        }
        expectAmount('Tổng cộng', c.$8);
        expect(quote.grandTotalVnd, c.$8);
        expect(find.textContaining('Miễn phí'), findsNothing);
        expect(navigation.snapshot(s), before);
        await expectLater(
          s.submitCodOrder(totals: quote.reviewTotals),
          throwsA(isA<RepositoryException>()),
        );
        if (c.$1 == 'capped') {
          await t.ensureVisible(find.byType(OrderReviewPaymentDetails));
          await t.pumpAndSettle();
          await screenshot(t, 'review-capped');
        }
        expect(t.takeException(), isNull);
      },
    );
  }

  for (final state in [
    CheckoutQuoteStatus.loading,
    CheckoutQuoteStatus.needsContext,
    CheckoutQuoteStatus.error,
    CheckoutQuoteStatus.stale,
  ]) {
    testWidgets(
      '$state never displays a shipping saving or final total from partial money',
      (t) async {
        final s = v.sample();
        await t.runAsync(() => setup(s, VoucherRuleType.itemsFixed));
        s.configureCheckoutQuoteSource(IncompleteQuote(state));
        await t.runAsync(() => s.requestCheckoutQuote());
        await mount(t, CustomerApp(store: s, initialRoute: '/cart'));
        expect(find.text('Kiểm tra ưu đãi đã chọn'), findsOneWidget);
        expect(find.textContaining('Ước tính giảm'), findsNothing);
        navigation.nav(t).pushNamed('/order-review');
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        expect(find.byType(CheckoutQuoteStatusPanel), findsOneWidget);
        expect(find.text('Tổng cộng'), findsNothing);
        expect(find.text('Giảm phí vận chuyển'), findsNothing);
        expect(s.checkoutQuote!.grandTotalVnd, isNull);
        expect(t.takeException(), isNull);
      },
    );
  }

  for (final discount in [0, 50000]) {
    testWidgets(
      'legacy discount $discount keeps the original row labels and shipping',
      (t) async {
        await mount(
          t,
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: P2.theme(),
            home: Scaffold(
              body: OrderReviewPaymentDetails(
                totals: OrderReviewTotals(
                  subtotal: 90000,
                  discount: discount,
                  shipping: 30000,
                ),
              ),
            ),
          ),
        );
        expectAmount('Phí vận chuyển', 30000);
        expectAmount('Giảm giá', discount, negative: discount > 0);
        expectAmount('Tổng cộng', 120000 - discount);
        expect(find.text('Giảm tiền hàng'), findsNothing);
        expect(find.text('Giảm phí vận chuyển'), findsNothing);
      },
    );
  }

  testWidgets(
    'quantity and selection refresh visible values without treating ship savings as items',
    (t) async {
      final s = v.sample();
      await t.runAsync(() => setup(s, VoucherRuleType.shippingDiscountCapped));
      await mount(t, CustomerApp(store: s, initialRoute: '/cart'));
      s.changeQuantity(s.cart.single, 1);
      await t.pumpAndSettle();
      final summary = t.widget<CartSummary>(find.byType(CartSummary));
      expect(summary.subtotal, 90000);
      expect(summary.discount, 0);
      expect(
        find.text('Ước tính giảm phí ship ${money(10000)}'),
        findsOneWidget,
      );
      s.toggleCartLine(s.cart.single);
      await t.pumpAndSettle();
      expect(find.textContaining('Ước tính giảm'), findsNothing);
      expect(s.checkoutLines, isEmpty);
      expect(s.cart.single.quantity, 2);
    },
  );

  testWidgets(
    'Review quote remains the display authority even if a stale totals argument is supplied',
    (t) async {
      final s = v.sample();
      final quote = (await t.runAsync(
        () => setup(s, VoucherRuleType.shippingDiscountCapped),
      ))!;
      await mount(
        t,
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: P2.theme(),
          home: Scaffold(
            body: OrderReviewPaymentDetails(
              quote: quote,
              totals: const OrderReviewTotals(
                subtotal: 999999,
                discount: 999,
                shipping: 30000,
              ),
            ),
          ),
        ),
      );
      expectAmount('Tiền hàng', 45000);
      expectAmount('Phí vận chuyển', 17000);
      expectAmount('Giảm phí vận chuyển', 10000, negative: true);
      expectAmount('Giảm tiền hàng', 0);
      expectAmount('Tổng cộng', 52000);
      expect(find.text(reviewMoney(999999)), findsNothing);
    },
  );

  testWidgets('shipping breakdown wraps on narrow screens with large text', (
    t,
  ) async {
    final s = v.sample();
    final quote = (await t.runAsync(
      () => setup(s, VoucherRuleType.shippingDiscountCapped),
    ))!;
    await mount(
      t,
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: P2.theme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: OrderReviewPaymentDetails(
              quote: quote,
              totals: quote.reviewTotals,
            ),
          ),
        ),
      ),
      width: 360,
      scale: 1.5,
    );
    expect(find.text('Còn thanh toán: ${reviewMoney(7000)}'), findsOneWidget);
    expectAmount('Tổng cộng', 52000);
    expect(t.takeException(), isNull);
    await screenshot(t, 'review-capped-360-text150');
  });
}
