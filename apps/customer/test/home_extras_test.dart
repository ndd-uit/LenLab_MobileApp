import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/home/presentation/widgets/home_extras.dart';
import 'package:lenlab_customer/features/vouchers/data/api_voucher_source.dart';
import 'package:lenlab_customer/features/vouchers/data/voucher_source.dart';
import 'package:lenlab_customer/shared/data/recent_products.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'home_collections_test.dart' show item;

void main() {
  test('Only current offers with available uses are featured', () {
    final now = DateTime.utc(2026, 12, 13);
    bool eligible(Map<String, Object> overrides) =>
        ApiVoucherSource.isCurrentOffer({
          'start_date': '2026-12-12T00:00:00+07:00',
          'end_date': '2026-12-14T00:00:00+07:00',
          'usage_limit': 2,
          'used_count': 1,
          ...overrides,
        }, now);
    expect(eligible({}), isTrue);
    expect(eligible({'used_count': 2}), isFalse);
    expect(eligible({'customer_limit_reached': true}), isFalse);
    expect(eligible({'start_date': '2026-12-14'}), isFalse);
    expect(eligible({'end_date': '2026-12-12'}), isFalse);
  });

  test(
    'wallet explains why an offer cannot be used and respects both boundaries',
    () {
      final now = DateTime.utc(2026, 12, 14);
      WalletVoucherStatus status(Map<String, Object?> overrides) =>
          ApiVoucherSource.statusFor({
            'start_date': '2026-12-14T07:00:00+07:00',
            'end_date': '2026-12-15T07:00:00+07:00',
            ...overrides,
          }, now);
      expect(status({}), WalletVoucherStatus.available);
      expect(
        status({'end_date': now.toIso8601String()}),
        WalletVoucherStatus.available,
      );
      expect(
        status({'start_date': '2026-12-15'}),
        WalletVoucherStatus.upcoming,
      );
      expect(status({'start_date': null}), WalletVoucherStatus.unavailable);
      expect(
        status({'start_date': '2026-12-01', 'end_date': '2026-12-10'}),
        WalletVoucherStatus.expired,
      );
      expect(
        status({'used_count': 3, 'usage_limit': 3}),
        WalletVoucherStatus.exhausted,
      );
      expect(
        status({'used_count': 3, 'usage_limit': null}),
        WalletVoucherStatus.available,
      );
      expect(
        status({'customer_limit_reached': true}),
        WalletVoucherStatus.customerLimitReached,
      );
    },
  );

  test('History is limited to eight unique IDs per session', () {
    LenlabStore store() =>
        LenlabStore(repository: MockLenlabRepository(latency: Duration.zero));
    final history = RecentProducts.of(store());
    for (var i = 0; i < 10; i++) {
      history.record('p$i');
    }
    history.record('p5');
    expect(history.value, ['p5', 'p9', 'p8', 'p7', 'p6', 'p4', 'p3', 'p2']);
    expect(RecentProducts.of(store()).value, isEmpty);
  });

  testWidgets(
    'Compact home extras open wallet and assistant and update history',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LenlabStore(
        repository: MockLenlabRepository(latency: Duration.zero),
      );
      await tester.pumpWidget(
        CustomerScope(
          store: store,
          child: MaterialApp(
            theme: P2.theme(),
            routes: {
              '/chat': (_) => const Scaffold(body: Text('chat')),
              '/vouchers': (_) => const Scaffold(body: Text('wallet')),
            },
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const HomeOfferTicket(
                      voucher: WalletVoucher(
                        id: 'v',
                        kind: WalletVoucherKind.discount,
                        label: 'LENLAB50',
                        title: 'Giảm 50.000đ',
                        description: 'Đơn tối thiểu 300.000đ',
                        expiry: '1/1/2027',
                      ),
                    ),
                    const HomeAssistant(),
                    HomeRecentProducts(
                      products: [
                        item('available', 120000),
                        item('sold', 80000, stock: 0),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('HSD: 01/01/27'), findsOneWidget);
      expect(find.text('Sản phẩm vừa xem'), findsNothing);
      RecentProducts.of(store)
        ..record('sold')
        ..record('gone')
        ..record('available');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('recent-product-available')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('recent-product-sold')), findsNothing);
      for (final pair in [('LENLAB50', 'wallet'), ('Trợ lý LENLAB', 'chat')]) {
        await tester.tap(find.text(pair.$1));
        await tester.pumpAndSettle();
        expect(find.text(pair.$2), findsOneWidget);
        Navigator.pop(tester.element(find.text(pair.$2)));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    },
  );
}
