import 'package:lenlab_customer/features/auth/presentation/auth_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/orders/presentation/order_detail_page.dart';
import 'package:lenlab_customer/features/orders/presentation/widgets/order_list_card.dart';
import 'package:lenlab_customer/features/orders/presentation/widgets/order_action_button.dart';
import 'package:lenlab_customer/features/orders/presentation/widgets/order_detail_information.dart';
import 'package:lenlab_customer/features/orders/presentation/widgets/order_detail_status.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

Widget app(LenlabStore store, {String? id, Key? key}) => CustomerScope(
  store: store,
  child: MaterialApp(
    theme: P2.theme(),
    home: OrderDetailPage(key: key, orderId: id),
  ),
);

void main() {
  for (final flat in [true, false]) {
    testWidgets(
      'recipient address ${flat ? 'API snapshot' : 'structured fields'} wraps without empty comma lines',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final address = flat
            ? const Address(
                name: 'Recipient',
                phone: '0901234567',
                street: 'Số 129, Yên Lãng, Hoằng Hóa, Thanh Hóa, , ',
                ward: '',
                district: '',
                city: '',
              )
            : const Address(
                name: 'Recipient',
                phone: '0901234567',
                street: 'Số 129',
                ward: 'Yên Lãng',
                district: 'Hoằng Hóa',
                city: 'Thanh Hóa',
              );
        final order = Order(
          id: 'address-ui',
          lines: [],
          address: address,
          payment: PaymentState.confirmed,
        );
        final total = order.total;
        await tester.pumpWidget(
          MaterialApp(
            theme: P2.theme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: OrderDetailInformation(order: order),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Recipient\n0901234567\nSố 129, Yên Lãng, Hoằng Hóa, Thanh Hóa',
          ),
          findsOneWidget,
        );
        expect(find.textContaining(',\n'), findsNothing);
        expect(order.address.street, address.street);
        expect(order.total, total);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'review action disappears in order detail and order list after purchase review',
    (tester) async {
      final store = LenlabStore(
        repository: MockLenlabRepository(latency: Duration.zero),
      )..signedIn = true;
      addTearDown(store.dispose);
      final order = store.orders.firstWhere((order) => order.lines.isNotEmpty);
      order.state = OrderState.delivered;
      await tester.pumpWidget(app(store, id: order.id));
      await tester.pumpAndSettle();
      expect(find.text('Đánh giá'), findsOneWidget);
      for (final id in order.lines.map((line) => line.product.id).toSet()) {
        await tester.runAsync(
          () => store.submitProductReview(
            orderId: order.id,
            productId: id,
            rating: 5,
          ),
        );
      }
      await tester.pumpAndSettle();
      expect(find.text('Đánh giá'), findsNothing);
      expect(find.widgetWithText(OrderActionButton, 'Hỗ trợ'), findsOneWidget);
      expect(find.widgetWithText(OrderActionButton, 'Mua lại'), findsOneWidget);
      await tester.pumpWidget(
        CustomerScope(
          store: store,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: OrderListCard(order: order, onDetails: () {}),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Đánh giá'), findsNothing);
      expect(find.text('Mua lại'), findsOneWidget);
    },
  );
  testWidgets('tapping an ordered product opens the catalog detail by ID', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = LenlabStore(
      repository: MockLenlabRepository(latency: Duration.zero),
    )..signedIn = true;
    addTearDown(store.dispose);
    final order = store.orders.first;
    final product = order.lines.first.product;
    Object? productId;
    await tester.pumpWidget(
      CustomerScope(
        store: store,
        child: MaterialApp(
          theme: P2.theme(),
          home: OrderDetailPage(orderId: order.id),
          routes: {
            '/product': (context) {
              productId = ModalRoute.of(context)?.settings.arguments;
              return const Scaffold(body: Text('Chi tiết sản phẩm'));
            },
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final item = find.text(product.name).first;
    await tester.ensureVisible(item);
    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(productId, product.id);
    expect(find.text('Chi tiết sản phẩm'), findsOneWidget);
  });
  testWidgets('review action only for delivered orders; guest must sign in', (
    tester,
  ) async {
    final store =
        LenlabStore(repository: MockLenlabRepository(latency: Duration.zero))
          ..signedIn = true
          ..coupon = 'LEN50';
    final order = store.orders.first;
    for (final state in OrderState.values) {
      order.state = state;
      await tester.pumpWidget(app(store, id: order.id, key: UniqueKey()));
      await tester.pumpAndSettle();
      expect(find.text('Hủy đơn hàng'), findsNothing);
      expect(
        find.text('Đánh giá'),
        state == OrderState.delivered ? findsOneWidget : findsNothing,
      );
    }
    order.state = OrderState.delivered;
    for (final signedIn in [false]) {
      store.signedIn = signedIn;
      await tester.pumpWidget(app(store, id: order.id, key: UniqueKey()));
      await tester.pumpAndSettle();
      expect(find.byType(AuthPage), findsOneWidget);
      expect(find.text('Đánh giá'), findsNothing);
      expect(order.state, OrderState.delivered);
      expect(store.orders, isEmpty);
      expect(store.cartCount, 0);
    }
    expect(tester.takeException(), isNull);
  });
  for (final width in [360.0, 390.0, 430.0]) {
    testWidgets(
      'order detail $width large text shows shipping order without cancel or review',
      (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final store =
            LenlabStore(
                repository: MockLenlabRepository(latency: Duration.zero),
              )
              ..signedIn = true
              ..coupon = 'LEN50';
        final order = store.orders.first;
        await tester.pumpWidget(app(store, id: order.id));
        await tester.pumpAndSettle();
        expect(find.text('#${order.id}'), findsOneWidget);
        expect(
          tester
              .widget<OrderDetailStatus>(find.byType(OrderDetailStatus))
              .order
              .state,
          OrderState.shipping,
        );
        expect(find.text('Số lượng: 2'), findsOneWidget);
        final info = find.byType(OrderDetailInformation);
        await tester.ensureVisible(info);
        await tester.pumpAndSettle();
        expect(
          tester.widget<OrderDetailInformation>(info).order.total,
          1880000,
        );
        expect(find.text('Hủy đơn hàng'), findsNothing);
        expect(find.text('Đánh giá'), findsNothing);
        expect(find.text('Hỗ trợ'), findsOneWidget);
        expect(find.byIcon(Icons.headset_mic_outlined), findsOneWidget);
        expect(order.state, OrderState.shipping);
        expect(order.payment, PaymentState.cod);
        expect(store.cartCount, 3);
        expect(store.orders.length, 4);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('order detail loading error retry does not show stale actions', (
    tester,
  ) async {
    final repo = MockLenlabRepository(
      latency: const Duration(milliseconds: 300),
    )..failNext('orderDetail');
    final store = LenlabStore(repository: repo)
      ..signedIn = true
      ..coupon = 'LEN50';
    await tester.pumpWidget(app(store, id: store.orders.first.id));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Hủy đơn hàng'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải chi tiết đơn hàng'), findsOneWidget);
    expect(find.text('Hủy đơn hàng'), findsNothing);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.byType(OrderDetailStatus), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('missing and unknown ids do not show the first seed order', (
    tester,
  ) async {
    final store =
        LenlabStore(repository: MockLenlabRepository(latency: Duration.zero))
          ..signedIn = true
          ..coupon = 'LEN50';
    await tester.pumpWidget(app(store));
    await tester.pumpAndSettle();
    expect(find.text('Không tìm thấy đơn hàng'), findsOneWidget);
    expect(find.text('Hủy đơn hàng'), findsNothing);
    await tester.pumpWidget(app(store, id: 'missing', key: UniqueKey()));
    await tester.pumpAndSettle();
    expect(find.text('Không tìm thấy đơn hàng'), findsOneWidget);
    expect(find.text('#WOOL-8823'), findsNothing);
    expect(store.orders.length, 4);
  });
  testWidgets('empty products and absent metadata show explicit fallback', (
    tester,
  ) async {
    final store =
        LenlabStore(repository: MockLenlabRepository(latency: Duration.zero))
          ..signedIn = true
          ..coupon = 'LEN50';
    store.orders.add(
      Order(
        ownerId: mockCustomerAId,
        id: 'EMPTY',
        lines: [],
        address: const Address(ownerId: mockCustomerAId),
        shipping: 0,
      ),
    );
    await tester.pumpWidget(app(store, id: 'EMPTY'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có thời gian đặt đơn'), findsOneWidget);
    expect(find.text('Chưa có lịch giao hàng'), findsOneWidget);
    expect(find.text('Đơn hàng chưa có sản phẩm'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'order updates reflect state payment and note without cart totals',
    (tester) async {
      final store =
          LenlabStore(repository: MockLenlabRepository(latency: Duration.zero))
            ..signedIn = true
            ..coupon = 'LEN50';
      final order = store.orders[2];
      await tester.pumpWidget(app(store, id: order.id));
      await tester.pumpAndSettle();
      order.state = OrderState.cancelled;
      order.payment = PaymentState.pendingConfirmation;
      order.note = 'Gói quà';
      store.changeQuantity(store.cart.first, 1);
      await tester.pumpAndSettle();
      expect(find.text('Đã hủy'), findsOneWidget);
      expect(find.text('Đã hủy đơn hàng'), findsOneWidget);
      expect(find.text('Giao hàng'), findsNothing);
      final info = tester.widget<OrderDetailInformation>(
        find.byType(OrderDetailInformation),
      );
      expect(info.order.total, order.total);
      expect(info.order.note, 'Gói quà');
      expect(info.order.payment, PaymentState.pendingConfirmation);
      expect(tester.takeException(), isNull);
    },
  );
}
