import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/main.dart' as entry;
import 'package:lenlab_customer/features/vouchers/presentation/widgets/voucher_card.dart';
import 'package:lenlab_customer/features/vouchers/data/voucher_demo_environment.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  testWidgets(
    'normal startup has approved demo vouchers and no automatic private actions',
    (t) async {
      final app = entry.createCustomerApp();
      addTearDown(app.store.dispose);
      expect(app.store.signedIn, isFalse);
      expect(app.store.cart, isEmpty);
      expect(app.store.coupon, isEmpty);
      expect(app.store.orders, isEmpty);
      expect(app.store.voucherCandidate, isNull);
      expect(app.store.appliedVoucher, isNull);
      expect(app.voucherServices, isNotNull);
      app.store.signedIn = true;
      await t.pumpWidget(app);
      await t.pumpAndSettle();
      t.state<NavigatorState>(find.byType(Navigator)).pushNamed('/vouchers');
      await t.pumpAndSettle();
      final campaigns = await t.runAsync(
        () => app.voucherServices!.campaigns.load(),
      );
      expect(
        campaigns!.map((c) => c.id),
        orderedEquals(voucherDemoCampaigns.map((c) => c.id)),
      );
      await t.drag(find.byType(ListView), const Offset(0, -600));
      await t.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) => w is VoucherCard && w.voucher.id == 'demo-q-ship-capped',
        ),
        findsOneWidget,
      );
      expect(app.store.coupon, isEmpty);
      expect(app.store.appliedVoucher, isNull);
      expect(app.store.orders.length, 4);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'normal startup can select demo by ID but new voucher order gate remains locked',
    (t) async {
      final app = entry.createCustomerApp();
      final s = app.store;
      addTearDown(s.dispose);
      s.signedIn = true;
      s.deliveryAddress = s.addresses.single;
      await t.pumpWidget(app);
      await t.pumpAndSettle();
      t.state<NavigatorState>(find.byType(Navigator)).pushNamed('/vouchers');
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Dùng ngay').first);
      await t.tap(find.text('Dùng ngay').first);
      await t.pump();
      expect(find.bySemanticsLabel('Đang kiểm tra voucher'), findsOneWidget);
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
      await t.pumpAndSettle();
      expect(s.appliedVoucher!.campaignId, 'demo-q-fixed');
      expect(s.checkoutQuote!.shippingFeeVnd, 17000);
      expect(s.checkoutQuote!.itemsDiscountVnd, 10000);
      expect(s.coupon, isEmpty);
      expect(s.orders.length, 4);
      expect(
        s.requireVoucherCheckoutReady,
        throwsA(isA<RepositoryException>()),
      );
      expect(t.takeException(), isNull);
    },
  );
}
