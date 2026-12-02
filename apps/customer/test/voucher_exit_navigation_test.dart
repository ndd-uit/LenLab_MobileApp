import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_app.dart';
import 'package:lenlab_customer/features/cart/presentation/cart_page.dart';
import 'package:lenlab_customer/features/checkout/presentation/address_page.dart';
import 'package:lenlab_customer/features/checkout/presentation/widgets/order_review_totals.dart';
import 'package:lenlab_customer/features/vouchers/data/voucher_source.dart';
import 'package:lenlab_customer/features/vouchers/presentation/voucher_page.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'voucher_evaluation_test.dart' as v;
import 'voucher_navigation_test.dart' as n;
import 'checkout_quote_test.dart' as q;

const exitKey = ValueKey('voucher-exit');
Finder get exitButton => find.byKey(exitKey);
VoidCallback retainedExit(WidgetTester t) =>
    t.widget<TextButton>(exitButton).onPressed!;

Map<String, Object?> retainedData(LenlabStore s) => {
  ...n.snapshot(s)
    ..remove('coupon')
    ..remove('totals'),
  'reference': s.bankTransferReference,
  'generation': s.sessionGeneration,
};

Future<void> mount(
  WidgetTester t,
  LenlabStore s, {
  String route = '/cart',
}) async {
  t.view.physicalSize = const Size(390, 950);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(CustomerApp(store: s, initialRoute: route));
  await t.pumpAndSettle();
}

Future<void> exit(WidgetTester t) async {
  await t.tap(exitButton);
  await t.pumpAndSettle();
}

class Feed implements VoucherSource {
  Feed(this.future);
  final Future<List<WalletVoucher>> future;
  @override
  Future<List<WalletVoucher>> load() => future;
}

class WaitingEvaluation implements VoucherEligibilitySource {
  final release = Completer<VoucherEvaluation>();
  late VoucherEvaluationContext context;
  @override
  Future<VoucherEvaluation> evaluate(
    VoucherEvaluationContext c, {
    String? campaignId,
    String? code,
  }) {
    context = c;
    return release.future;
  }
}

class WaitingQuote implements CheckoutQuoteSource {
  final release = Completer<CheckoutQuote>();
  late CheckoutQuoteRequest request;
  @override
  Future<CheckoutQuote> load(CheckoutQuoteRequest value) {
    request = value;
    return release.future;
  }
}

class WaitingCod implements CodOrderSource {
  final entered = Completer<void>(), release = Completer<Order>();
  late CodOrderDraft draft;
  @override
  Future<Order> submit(CodOrderDraft value) {
    draft = value;
    entered.complete();
    return release.future;
  }
}

void main() {
  for (final state in ['candidate', 'ready', 'stale', 'legacy', 'none']) {
    testWidgets(
      '$state exits to existing Cart preserving data and legacy pricing',
      (t) async {
        final s = v.sample();
        final repo = s.repository as MockLenlabRepository;
        s.addToCart(
          repo.catalog.singleWhere((p) => p.id == 'beanie'),
          3,
          'kept',
        );
        s.toggleCartLine(s.cart.last);
        s.deliveryAddress = s.addresses.single;
        s.checkoutNote = 'Retain draft';
        s.bankTransferReference = 'Retain reference';
        if (state == 'candidate') {
          s.selectVoucherCandidate(
            'pending-selection',
            session: s.captureSession(),
          );
        } else if (state == 'legacy') {
          s.changeQuantity(s.cart.first, 1);
          s.coupon = 'LEN50';
          expect(s.checkoutDiscount, 50000);
        } else if (state == 'ready' || state == 'stale') {
          await t.runAsync(() async {
            final campaign = await q.apply(s);
            s.configureCheckoutQuoteSource(q.source(s, campaign));
            expect(
              (await s.requestCheckoutQuote())!.status,
              CheckoutQuoteStatus.ready,
            );
          });
          if (state == 'stale') s.changeQuantity(s.cart.first, 1);
        }
        final data = retainedData(s);
        final line = s.cart.first;
        await mount(t, s);
        final cart = t.state(find.byType(CartPage));
        await n.wallet(t);
        expect(find.text('Không dùng voucher'), findsOneWidget);
        if (state == 'legacy') {
          expect(find.text('Bỏ mã LEN50 đang áp dụng'), findsOneWidget);
        }
        await exit(t);
        expect(t.state(find.byType(CartPage)), same(cart));
        expect(s.cart.first, same(line));
        expect(retainedData(s), data);
        expect(s.voucherCandidate, isNull);
        expect(s.voucherEvaluation, isNull);
        expect(s.appliedVoucher, isNull);
        expect(s.checkoutQuote, isNull);
        expect(s.coupon, isEmpty);
        expect(s.checkoutDiscount, 0);
        expect(s.hasUnquotedVoucherSelection, isFalse);
        expect(t.takeException(), isNull);
      },
    );
  }

  for (final feedState in ['loading', 'empty', 'error']) {
    testWidgets('exit available when public feed is $feedState', (t) async {
      final s = v.sample()..coupon = 'LEN50';
      await mount(t, s);
      final release = Completer<List<WalletVoucher>>();
      n
          .nav(t)
          .push(
            MaterialPageRoute<void>(
              settings: const RouteSettings(name: '/vouchers'),
              builder: (_) => VoucherPage(source: Feed(release.future)),
            ),
          );
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      if (feedState == 'empty') release.complete([]);
      if (feedState == 'error') {
        release.completeError(StateError('feed failed'));
      }
      await t.pump();
      expect(t.widget<TextButton>(exitButton).onPressed, isNotNull);
      await exit(t);
      expect(find.byType(CartPage), findsOneWidget);
      expect(s.coupon, isEmpty);
      if (feedState == 'loading') release.complete([]);
    });
  }

  testWidgets('Back preserves candidate and explicit legacy target', (t) async {
    final s = v.sample()..coupon = 'LEN50';
    s.selectVoucherCandidate('candidate', session: s.captureSession());
    await mount(t, s);
    await n.wallet(t);
    n.nav(t).pop();
    await t.pumpAndSettle();
    expect(s.coupon, 'LEN50');
    expect(s.voucherCandidate!.campaignId, 'candidate');
  });

  for (final change in ['candidate', 'coupon-ABA', 'B', 'same-A', 'covered']) {
    testWidgets('old callback cannot clear target after $change', (t) async {
      final s = v.sample()..coupon = 'LEN50';
      s.selectVoucherCandidate('original', session: s.captureSession());
      await mount(t, s);
      await n.wallet(t);
      final old = retainedExit(t);
      if (change == 'candidate') {
        s.selectVoucherCandidate('new-target', session: s.captureSession());
      } else if (change == 'coupon-ABA') {
        s.coupon = 'OTHER';
        s.coupon = 'LEN50';
      } else if (change == 'covered') {
        n
            .nav(t)
            .push(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Cover')),
              ),
            );
      } else {
        await t.runAsync(
          () => s.signIn(
            identity: change == 'B' ? mockCustomerB.email : mockCustomerA.email,
            password: 'mock',
          ),
        );
        s.selectVoucherCandidate('new-session', session: s.captureSession());
      }
      final coupon = s.coupon, target = s.voucherExitCampaignId;
      final revision = s.voucherSelectionRevision;
      old(); // Before the next rebuild: same-session intent checks must still win.
      expect(s.coupon, coupon);
      expect(s.voucherExitCampaignId, target);
      expect(s.voucherSelectionRevision, revision);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }

  for (final fail in [false, true]) {
    testWidgets(
      'late eligibility ${fail ? 'error' : 'success'} cannot undo UI exit',
      (t) async {
        final s = v.sample();
        await mount(t, s);
        await n.wallet(t);
        final source = WaitingEvaluation();
        final pending = s.evaluateVoucher(source, campaignId: 'pending');
        await t.pump();
        await exit(t);
        if (fail) {
          source.release.completeError(StateError('late failure'));
        } else {
          source.release.complete(
            VoucherEvaluation(
              status: VoucherEligibilityStatus.eligible,
              reason: 'TEST_ONLY',
              contextKey: source.context.key,
              campaignId: 'pending',
              itemsDiscountVnd: 10000,
            ),
          );
        }
        expect(await pending, isNull);
        await t.pumpAndSettle();
        expect(s.appliedVoucher, isNull);
        expect(s.voucherCandidate, isNull);
        expect(s.checkoutDiscount, 0);
        expect(find.textContaining('late failure'), findsNothing);
      },
    );

    testWidgets(
      'late quote ${fail ? 'error' : 'success'} cannot undo UI exit',
      (t) async {
        final s = v.sample();
        await t.runAsync(() => q.apply(s));
        final source = WaitingQuote();
        s.configureCheckoutQuoteSource(source);
        await mount(t, s, route: '/vouchers');
        final pending = s.requestCheckoutQuote();
        await t.pump();
        await exit(t);
        if (fail) {
          source.release.completeError(StateError('late quote failure'));
        } else {
          final request = source.request;
          source.release.complete(
            CheckoutQuote(
              id: 'late-quote',
              version: 1,
              session: request.context.session,
              contextKey: request.key,
              lines: request.context.lines,
              campaignId: request.campaignId,
              status: CheckoutQuoteStatus.ready,
              reason: 'TEST_ONLY',
              itemsSubtotalVnd: request.context.subtotal,
              itemsDiscountVnd: 10000,
              shippingFeeVnd: 17000,
              shippingDiscountVnd: 0,
            ),
          );
        }
        expect(await pending, isNull);
        await t.pumpAndSettle();
        expect(s.checkoutQuote, isNull);
        expect(s.hasUnquotedVoucherSelection, isFalse);
        expect(s.checkoutDiscount, 0);
      },
    );
  }

  testWidgets('COD lock blocks stale rendered tap without changing request', (
    t,
  ) async {
    final s = v.sample()..coupon = 'LEN50';
    s.deliveryAddress = s.addresses.single;
    await mount(t, s);
    await n.wallet(t);
    final old = retainedExit(t);
    final source = WaitingCod();
    final pending = s.submitCodOrder(
      totals: OrderReviewTotals(
        subtotal: s.checkoutSubtotal,
        discount: s.checkoutDiscount,
        shipping: 30000,
      ),
      source: source,
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 1));
    expect(source.entered.isCompleted, isTrue);
    old();
    expect(s.coupon, 'LEN50');
    expect(s.isSubmittingCod, isTrue);
    await t.pumpAndSettle();
    expect(t.widget<TextButton>(exitButton).onPressed, isNull);
    final failure = expectLater(pending, throwsA(isA<RepositoryException>()));
    source.release.completeError(const RepositoryException('TEST_FAILURE'));
    await t.pump();
    await failure;
    await t.pumpAndSettle();
    expect(s.coupon, 'LEN50');
    expect(t.widget<TextButton>(exitButton).onPressed, isNotNull);
  });

  testWidgets(
    'exit with no selected lines never auto-selects; legacy checkout resumes once selected',
    (t) async {
      final s = v.sample();
      s.toggleCartLine(s.cart.single);
      s.selectVoucherCandidate('candidate', session: s.captureSession());
      await mount(t, s);
      await n.wallet(t);
      await exit(t);
      expect(s.checkoutLines, isEmpty);
      expect(s.orders, hasLength(4));
      s.toggleCartLine(s.cart.single);
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Thanh toán'));
      await t.tap(find.text('Thanh toán'));
      await t.pumpAndSettle();
      expect(find.byType(AddressPage), findsOneWidget);
      expect(s.orders, hasLength(4));
    },
  );

  testWidgets(
    'exit drops 17k quote and Review uses consistent legacy 30k pricing',
    (t) async {
      final s = v.sample();
      await t.runAsync(() async {
        final campaign = await q.apply(s);
        s.configureCheckoutQuoteSource(q.source(s, campaign));
        expect((await s.requestCheckoutQuote())!.shippingFeeVnd, 17000);
      });
      await mount(t, s);
      await n.wallet(t);
      await exit(t);
      expect(s.checkoutQuote, isNull);
      n.nav(t).pushNamed('/order-review');
      await t.pumpAndSettle();
      final details = t.widget<OrderReviewPaymentDetails>(
        find.byType(OrderReviewPaymentDetails),
      );
      expect(details.quote, isNull);
      expect(details.totals.shipping, 30000);
      expect(details.totals.discount, 0);
      expect(details.totals.total, s.checkoutSubtotal + 30000);
      expect(s.orders, hasLength(4));
    },
  );

  testWidgets('Guest public wallet cannot execute member exit or replay it', (
    t,
  ) async {
    final s = v.sample(guest: true);
    await mount(t, s, route: '/vouchers');
    expect(t.widget<TextButton>(exitButton).onPressed, isNull);
    expect(find.text('LEN20'), findsOneWidget);
    expect(s.appliedVoucher, isNull);
    expect(s.voucherCandidate, isNull);
    expect(s.coupon, isEmpty);
  });
}
