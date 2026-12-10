import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/orders/presentation/api_order_actions.dart';
import 'package:lenlab_customer/features/orders/presentation/widgets/order_detail_actions.dart';
import 'package:lenlab_customer/features/orders/presentation/widgets/order_list_card.dart';
import 'package:lenlab_customer/features/orders/presentation/widgets/order_action_button.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

Widget app(LenlabStore store, Widget child, {double scale = 1}) =>
    CustomerScope(
      store: store,
      child: MaterialApp(
        theme: P2.theme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(body: child),
      ),
    );

void main() {
  testWidgets('pending transfer footer fills width below payment countdown', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = LenlabStore(
      repository: MockLenlabRepository(latency: Duration.zero),
    )..signedIn = true;
    addTearDown(store.dispose);
    final order = store.orders.first..state = OrderState.pending;
    var opens = 0;
    await tester.pumpWidget(
      app(
        store,
        Align(
          alignment: Alignment.bottomCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Thanh toán trong 15:00'),
              ApiOrderActions(
                order: order,
                canReview: false,
                canAct: () => true,
                onOpenQr: () => opens++,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final footer = tester.getRect(find.byType(ApiOrderActions));
    expect(footer.left, 0);
    expect(footer.width, 320);
    expect(
      tester.getRect(find.text('Thanh toán trong 15:00')).bottom,
      lessThanOrEqualTo(footer.top),
    );
    await tester.tap(find.text('Mở mã QR'));
    expect(opens, 1);
    expect(tester.takeException(), isNull);
  });
  for (final api in [false, true]) {
    testWidgets(
      '${api ? 'API' : 'mock'} delivered detail offers guarded buy again without changing cart',
      (tester) async {
        final store = LenlabStore(
          repository: MockLenlabRepository(latency: Duration.zero),
        )..signedIn = true;
        addTearDown(store.dispose);
        final order = store.orders.first..state = OrderState.delivered;
        final selected = store.checkoutLines.map((line) => line.key).toList();
        final count = store.cartCount;
        var canAct = false;
        final footer = api
            ? ApiOrderActions(
                order: order,
                canReview: true,
                canAct: () => canAct,
              )
            : OrderDetailActions(order: order, canAct: () => canAct);
        await tester.pumpWidget(
          app(store, Align(alignment: Alignment.bottomCenter, child: footer)),
        );
        await tester.pumpAndSettle();
        expect(find.text('Mua lại'), findsOneWidget);
        await tester.tap(find.text('Mua lại'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        canAct = true;
        await tester.tap(find.text('Mua lại'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.text(
            'Chọn sản phẩm để xem giá hiện tại và chọn lại phân loại, số lượng.',
          ),
          findsOneWidget,
        );
        expect(store.cartCount, count);
        expect(store.checkoutLines.map((line) => line.key).toList(), selected);
      },
    );
  }

  for (final state in OrderState.values.where(
    (state) => state != OrderState.delivered,
  )) {
    testWidgets('detail $state keeps buy again unavailable', (tester) async {
      final store = LenlabStore(
        repository: MockLenlabRepository(latency: Duration.zero),
      )..signedIn = true;
      addTearDown(store.dispose);
      final order = store.orders.first..state = state;
      await tester.pumpWidget(
        app(store, ApiOrderActions(order: order, canReview: false)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mua lại'), findsNothing);
    });
  }

  for (final scale in [1.0, 1.5]) {
    testWidgets(
      'order buttons share dimensions and wrap at 320px scale $scale',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final store = LenlabStore(
          repository: MockLenlabRepository(latency: Duration.zero),
        )..signedIn = true;
        addTearDown(store.dispose);
        final order = store.orders.first..state = OrderState.delivered;
        await tester.pumpWidget(
          app(
            store,
            SingleChildScrollView(
              child: Column(
                children: [
                  OrderListCard(order: order, onDetails: () {}),
                  ApiOrderActions(order: order, canReview: true),
                ],
              ),
            ),
            scale: scale,
          ),
        );
        await tester.pumpAndSettle();
        for (final label in ['Mua lại', 'Đánh giá']) {
          final buttons = find.widgetWithText(OrderActionButton, label);
          expect(buttons, findsNWidgets(2));
          final rects = [
            tester.getRect(buttons.at(0)),
            tester.getRect(buttons.at(1)),
          ];
          expect(rects.first.height, greaterThanOrEqualTo(44));
          expect(rects.first.height, closeTo(rects.last.height, .1));
          expect(rects.first.width, closeTo(rects.last.width, .1));
        }
        expect(find.byIcon(Icons.headset_mic_outlined), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
