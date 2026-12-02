import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_app.dart';
import 'package:lenlab_customer/features/cart/presentation/cart_page.dart';
import 'package:lenlab_customer/features/checkout/presentation/address_page.dart';
import 'package:lenlab_customer/features/checkout/presentation/widgets/order_review_totals.dart';
import 'package:lenlab_customer/features/vouchers/data/customer_voucher_services.dart';
import 'package:lenlab_customer/features/vouchers/data/voucher_demo_environment.dart';
import 'package:lenlab_customer/features/vouchers/data/voucher_source.dart';
import 'package:lenlab_customer/features/vouchers/presentation/widgets/voucher_card.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'address_test.dart' as address;
import 'voucher_navigation_test.dart' as navigation;

VoucherDemoEnvironment demo({bool member = true, bool hasAddress = true}) {
  final e = VoucherDemoEnvironment(
    repository: MockLenlabRepository(latency: Duration.zero),
    authSource: MockCustomerAuthSource(latency: Duration.zero),
  );
  addTearDown(e.store.dispose);
  if (member) {
    final s = e.store;
    s.signedIn = true;
    s.cart.clear();
    s.addToCart(
      (s.repository as MockLenlabRepository).catalog.singleWhere(
        (p) => p.id == 'carrot',
      ),
      1,
      'demo',
    );
    if (hasAddress) s.deliveryAddress = s.addresses.single;
    s.checkoutNote = 'Preserve note';
  }
  return e;
}

void bind(VoucherDemoEnvironment e) => CustomerApp(voucherServices: e.services);

Future<void> mount(
  WidgetTester t,
  VoucherDemoEnvironment e, {
  bool enabled = true,
  String route = '/cart',
}) async {
  t.view.physicalSize = const Size(390, 1250);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    CustomerApp(
      store: e.store,
      voucherServices: enabled ? e.services : null,
      initialRoute: route,
    ),
  );
  await t.pumpAndSettle();
}

Future<void> choose(WidgetTester t, String id) async {
  final card = find.byWidgetPredicate(
    (w) => w is VoucherCard && w.voucher.id == id,
  );
  final button = find.descendant(of: card, matching: find.text('Dùng ngay'));
  await t.ensureVisible(button);
  await t.tap(button);
  await t.pumpAndSettle();
}

CustomerVoucherServices services(
  VoucherDemoEnvironment e,
  ShippingPreviewSource shipping, {
  CustomerVoucherUsageSource? usage,
}) => CustomerVoucherServices(
  e.store,
  campaigns: e.services.campaigns,
  usage: usage ?? e.services.usage,
  shipping: shipping,
  clock: voucherDemoClock,
);

class ForbiddenUsage implements CustomerVoucherUsageSource {
  int calls = 0;
  @override
  Future<List<CustomerVoucherUsage>> load() async {
    calls++;
    throw StateError('Guest must not read private usage');
  }
}

void main() {
  test(
    'approved demo has only three explicit rules, no code or P2 conversion',
    () {
      expect(voucherDemoCampaigns.map((c) => c.id), [
        'demo-q-fixed',
        'demo-q-percent',
        'demo-q-ship-capped',
      ]);
      for (final c in voucherDemoCampaigns) {
        expect(c.code, isNull);
        expect(c.version, 1);
        expect(c.publication, VoucherPublication.published);
        expect(c.rules!.minimumVnd, 0);
        expect(c.rules!.globalLimit!.mode, VoucherLimitMode.unlimited);
        expect(c.rules!.perCustomerLimit!.mode, VoucherLimitMode.unlimited);
        expect(
          c.rules!.endsAt!.difference(c.rules!.startsAt!),
          const Duration(days: 1),
        );
        expect(c.rules!.startsAt, voucherDemoClock());
      }
      expect(voucherDemoCampaigns[0].rules!.fixedAmountVnd, 10000);
      expect(voucherDemoCampaigns[1].rules!.rateBps, 3333);
      expect(voucherDemoCampaigns[1].rules!.maxDiscountVnd, 5000);
      expect(voucherDemoCampaigns[2].rules!.shippingDiscountVnd, 10000);
      expect(
        voucherDemoCampaigns[2].title.toLowerCase(),
        isNot(contains('miễn phí')),
      );
      expect(mockPublicVoucherCampaigns, hasLength(5));
      expect(mockPublicVoucherCampaigns.every((c) => c.rules == null), isTrue);
    },
  );

  test(
    'bundle shares source instances and rejects an app with a foreign Store',
    () {
      final e = demo(), other = demo();
      expect(e.services.eligibility.publicSource, same(e.services.campaigns));
      expect(e.services.quote.campaigns, same(e.services.campaigns));
      expect(e.services.wallet.usageSource, same(e.services.usage));
      expect(e.services.quote.usage, same(e.services.usage));
      expect(e.services.eligibility.shippingSource, same(e.shipping));
      expect(e.services.quote.shippingSource, same(e.shipping));
      expect(e.services.clock, same(e.services.quote.clock));
      expect(e.services.clock, same(e.services.eligibility.clock));
      expect(
        () => CustomerApp(store: other.store, voucherServices: e.services),
        throwsArgumentError,
      );
      expect(other.store.coupon, isEmpty);
      expect(CustomerApp(voucherServices: e.services).store, same(e.store));
    },
  );

  test(
    'Guest public demo never reads private usage or receives an account cart',
    () async {
      final e = demo(member: false), denied = ForbiddenUsage();
      final bundle = services(e, e.shipping, usage: denied);
      expect(await bundle.wallet.load(), hasLength(3));
      expect(denied.calls, 0);
      expect(e.store.cart, isEmpty);
      expect(e.store.coupon, isEmpty);
      expect(e.store.voucherCandidate, isNull);
      expect(e.store.appliedVoucher, isNull);
    },
  );

  test('A and B share campaign IDs while usage stays private', () async {
    final e = demo();
    final usage = MockCustomerVoucherUsageSource(
      e.store,
      usage: [
        const CustomerVoucherUsage(
          userId: mockCustomerAId,
          campaignId: 'demo-q-fixed',
          usedCount: 2,
        ),
      ],
    );
    final bundle = services(e, e.shipping, usage: usage);
    final a = await bundle.wallet.load();
    expect((await usage.load()).single.usedCount, 2);
    await e.store.signIn(identity: mockCustomerB.email, password: 'mock');
    final b = await bundle.wallet.load();
    expect(a.map((v) => v.id), b.map((v) => v.id));
    expect(await usage.load(), isEmpty);
    expect(e.store.cart, isEmpty);
    expect(e.store.appliedVoucher, isNull);
    expect(e.store.coupon, isEmpty);
  });

  for (final entry in [
    ('demo-q-fixed', 10000, 0, 52000),
    ('demo-q-percent', 5000, 0, 57000),
    ('demo-q-ship-capped', 0, 10000, 52000),
  ]) {
    test(
      '${entry.$1} evaluates and quotes through the same approved provider',
      () async {
        final e = demo();
        bind(e);
        final count = e.store.orders.length;
        final result = (await e.store.evaluateVoucher(
          e.services.eligibility,
          campaignId: entry.$1,
        ))!;
        expect(result.status, VoucherEligibilityStatus.eligible);
        final quote = (await e.store.requestCheckoutQuote())!;
        expect(quote.status, CheckoutQuoteStatus.ready);
        expect(quote.itemsSubtotalVnd, 45000);
        expect(quote.itemsDiscountVnd, entry.$2);
        expect(quote.shippingFeeVnd, 17000);
        expect(quote.shippingDiscountVnd, entry.$3);
        expect(quote.grandTotalVnd, entry.$4);
        expect(quote.shippingPreview, same(e.shipping.currentPreview));
        if (entry.$3 > 0) {
          expect(result.shippingPreview, same(quote.shippingPreview));
        }
        expect(quote.campaignVersion, 1);
        expect(
          quote.expiresAt,
          voucherDemoClock().add(const Duration(days: 1)),
        );
        expect(
          e.shipping.currentPreview!.validUntil,
          isNull,
        ); // No shipping TTL.
        expect(e.store.coupon, isEmpty);
        expect(e.store.orders.length, count);
        await expectLater(
          e.store.submitCodOrder(totals: quote.reviewTotals),
          throwsA(isA<RepositoryException>()),
        );
        expect(await e.services.usage.load(), isEmpty);
      },
    );
  }

  test('missing address retains candidate; explicit reevaluation after address produces READY', () async {
    final e = demo(hasAddress: false);
    bind(e);
    final result = (await e.store.evaluateVoucher(
      e.services.eligibility,
      campaignId: 'demo-q-ship-capped',
    ))!;
    expect(result.status, VoucherEligibilityStatus.needsContext);
    expect(result.shippingPreview!.grossShippingFeeVnd, isNull);
    expect(e.shipping.currentPreview, isNull);
    expect(e.store.voucherCandidate!.campaignId, 'demo-q-ship-capped');
    expect(e.store.appliedVoucher, isNull);
    e.store.deliveryAddress = e.store.addresses.single;
    await e.store.evaluateVoucher(
      e.services.eligibility,
      campaignId: 'demo-q-ship-capped',
    );
    expect((await e.store.requestCheckoutQuote())!.shippingPayableVnd, 7000);
  });

  test('quantity, selection and address invalidate preview/quote without editing data', () async {
    final e = demo();
    bind(e);
    await e.store.evaluateVoucher(
      e.services.eligibility,
      campaignId: 'demo-q-fixed',
    );
    var quote = (await e.store.requestCheckoutQuote())!;
    for (final change in [
      () => e.store.changeQuantity(e.store.cart.single, 1),
      () => e.store.deliveryAddress = const Address(
        ownerId: mockCustomerAId,
        street: 'Other demo address',
      ),
    ]) {
      final old = quote.shippingPreview;
      change();
      expect(e.shipping.currentPreview, isNull);
      expect(e.store.checkoutQuote!.status, CheckoutQuoteStatus.stale);
      quote = (await e.store.requestCheckoutQuote())!;
      expect(quote.status, CheckoutQuoteStatus.ready);
      expect(quote.shippingPreview, isNot(same(old)));
    }
    e.store.toggleCartLine(e.store.cart.single);
    expect(e.shipping.currentPreview, isNull);
    final empty = (await e.store.requestCheckoutQuote())!;
    expect(empty.status, CheckoutQuoteStatus.needsContext);
    expect(empty.grandTotalVnd, isNull);
    expect(e.store.cart.single.quantity, 2);
    expect(e.store.checkoutLines, isEmpty);
  });

  test('provider error and retry keep draft; quote does not use another fee or LEN50', () async {
    final e = demo();
    var fail = true, calls = 0;
    final provider = MockShippingPreviewSource(
      e.store,
      clock: voucherDemoClock,
      loader: (c) async {
        calls++;
        if (fail) throw StateError('Shipping demo failure');
        return ShippingPreview.ready(
          contextKey: c.key,
          session: c.session,
          grossShippingFeeVnd: 17000,
          eligibleShippingFeeVnd: 12000,
        );
      },
    );
    final bundle = services(e, provider);
    CustomerApp(voucherServices: bundle);
    expect(
      (await e.store.evaluateVoucher(
        bundle.eligibility,
        campaignId: 'demo-q-ship-capped',
      ))!.reason,
      'SHIPPING_UNAVAILABLE',
    );
    expect(e.store.appliedVoucher, isNull);
    fail = false;
    final evaluation = (await e.store.evaluateVoucher(
      bundle.eligibility,
      campaignId: 'demo-q-ship-capped',
    ))!;
    expect(
      (await e.store.requestCheckoutQuote())!.shippingPreview,
      same(evaluation.shippingPreview),
    );
    expect(calls, 2);
    fail = true;
    e.store.deliveryAddress = const Address(
      ownerId: mockCustomerAId,
      street: 'Changed demo address',
    );
    final failed = (await e.store.requestCheckoutQuote(force: true))!;
    expect(failed.status, CheckoutQuoteStatus.error);
    expect(failed.grandTotalVnd, isNull);
    expect(e.store.checkoutNote, 'Preserve note');
    expect(e.store.cart.single.quantity, 1);
    fail = false;
    final retried = (await e.store.requestCheckoutQuote(force: true))!;
    expect(retried.shippingPayableVnd, 7000);
    expect(retried.shippingFeeVnd, 17000);
    expect(e.store.coupon, isEmpty);
  });

  test(
    'late A preview cannot apply to B through shared demo services',
    () async {
      final e = demo();
      final entered = Completer<void>(), release = Completer<ShippingPreview>();
      late VoucherEvaluationContext old;
      final provider = MockShippingPreviewSource(
        e.store,
        clock: voucherDemoClock,
        loader: (c) {
          old = c;
          entered.complete();
          return release.future;
        },
      );
      final bundle = services(e, provider);
      final pending = e.store.evaluateVoucher(
        bundle.eligibility,
        campaignId: 'demo-q-ship-capped',
      );
      await entered.future;
      await e.store.signIn(identity: mockCustomerB.email, password: 'mock');
      release.complete(
        ShippingPreview.ready(
          contextKey: old.key,
          session: old.session,
          grossShippingFeeVnd: 17000,
          eligibleShippingFeeVnd: 12000,
        ),
      );
      expect(await pending, isNull);
      expect(provider.currentPreview, isNull);
      expect(e.store.userId, mockCustomerB.id);
      expect(e.store.cart, isEmpty);
      expect(e.store.appliedVoucher, isNull);
    },
  );

  test(
    'manual code is not invented from a campaign ID and LEN50 is not replaced',
    () async {
      final e = demo();
      bind(e);
      expect(
        (await e.store.evaluateVoucher(
          e.services.eligibility,
          code: 'demo-q-fixed',
        ))!.status,
        VoucherEligibilityStatus.ineligible,
      );
      e.store.coupon = 'LEN50';
      expect(
        (await e.store.evaluateVoucher(
          e.services.eligibility,
          campaignId: 'demo-q-fixed',
        ))!.reason,
        'LEGACY_COUPON_CONFLICT',
      );
      expect(e.store.coupon, 'LEN50');
      expect(e.store.appliedVoucher, isNull);
    },
  );

  for (final enabled in [false, true]) {
    testWidgets(
      '${enabled ? 'demo' : 'default'} app reads only its own campaign feed without applying',
      (t) async {
        final e = demo();
        await mount(t, e, enabled: enabled, route: '/vouchers');
        final ids = t
            .widgetList<VoucherCard>(find.byType(VoucherCard))
            .map((c) => c.voucher.id)
            .toList();
        expect(
          ids,
          enabled
              ? voucherDemoCampaigns.map((c) => c.id)
              : mockPublicVoucherCampaigns.map((c) => c.id),
        );
        expect(e.store.coupon, isEmpty);
        expect(e.store.voucherCandidate, isNull);
        expect(e.store.appliedVoucher, isNull);
        expect(e.store.orders, hasLength(4));
      },
    );
  }

  for (final entry in [
    ('demo-q-fixed', 10000, 17000),
    ('demo-q-percent', 5000, 17000),
    ('demo-q-ship-capped', 0, 7000),
  ]) {
    testWidgets(
      '${entry.$1}: Wallet to Cart to Review shares READY snapshot and stays COD-gated',
      (t) async {
        final e = demo();
        await mount(t, e);
        await navigation.wallet(t);
        await choose(t, entry.$1);
        expect(find.byType(CartPage), findsOneWidget);
        expect(
          find.textContaining('Chưa hỗ trợ đặt đơn với voucher mới.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Chưa đồng bộ tổng tiền đặt đơn (V04)'),
          findsNothing,
        );
        final quote = e.store.checkoutQuote!;
        expect(quote.status, CheckoutQuoteStatus.ready);
        expect(quote.itemsDiscountVnd, entry.$2);
        expect(quote.shippingPayableVnd, entry.$3);
        navigation.nav(t).pushNamed('/order-review');
        await t.pumpAndSettle();
        final details = t.widget<OrderReviewPaymentDetails>(
          find.byType(OrderReviewPaymentDetails),
        );
        expect(details.quote, same(quote));
        expect(details.totals.total, quote.grandTotalVnd);
        await expectLater(
          e.store.submitCodOrder(totals: quote.reviewTotals),
          throwsA(isA<RepositoryException>()),
        );
        expect(e.store.orders, hasLength(4));
        expect(e.store.checkoutNote, 'Preserve note');
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'shipping bootstrap uses existing address form then explicit Use, without creating an order',
    (t) async {
      final e = demo(hasAddress: false);
      await mount(t, e);
      await navigation.wallet(t);
      await choose(t, 'demo-q-ship-capped');
      expect(e.store.voucherCandidate!.campaignId, 'demo-q-ship-capped');
      expect(e.store.appliedVoucher, isNull);
      await t.ensureVisible(find.text('Thanh toán'));
      await t.tap(find.text('Thanh toán'));
      await t.pumpAndSettle();
      expect(find.byType(AddressPage), findsOneWidget);
      await address.chooseSaved(t);
      await t.ensureVisible(find.text('Xem lại đơn hàng'));
      await t.tap(find.text('Xem lại đơn hàng'));
      await t.pumpAndSettle();
      expect(e.store.deliveryAddress, isNotNull);
      navigation.nav(t).pop();
      await t.pumpAndSettle();
      navigation.nav(t).pop();
      await t.pumpAndSettle();
      await navigation.wallet(t);
      await choose(t, 'demo-q-ship-capped');
      expect(e.store.checkoutQuote!.shippingPayableVnd, 7000);
      expect(
        e.store.checkoutQuote!.shippingPreview,
        same(e.shipping.currentPreview),
      );
      expect(e.store.orders, hasLength(4));
      expect(e.store.coupon, isEmpty);
    },
  );
}
