import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/auth/presentation/password_page.dart';
import 'package:lenlab_customer/features/community/presentation/chat_page.dart';
import 'package:lenlab_customer/features/help/presentation/size_guide_page.dart';
import 'package:lenlab_customer/features/orders/presentation/widgets/order_detail_information.dart';
import 'package:lenlab_customer/shared/data/customer_api.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class ChatApi extends CustomerApi {
  ChatApi(super.store);
  final rows = <Map<String, dynamic>>[
    for (var i = 0; i < 35; i++)
      {
        'id': 'm$i',
        'sender_type': 'admin',
        'message': 'Message $i',
        'created_at': '2026-12-09T02:30:00Z',
      },
  ];
  int sends = 0;
  Completer<dynamic>? pending;
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
  }) async {
    expect(path, '/support');
    if (method == 'POST') {
      sends++;
      if (pending != null) await pending!.future;
      rows.add({
        'id': 'sent-$sends',
        'sender_type': 'user',
        'message': (body as Map)['message'],
        'created_at': '2026-12-09T02:31:00Z',
      });
      return {};
    }
    return List<Map<String, dynamic>>.of(rows);
  }
}

class RecoveryApi extends CustomerApi {
  RecoveryApi(super.store);
  final sent = Completer<dynamic>(), reset = Completer<dynamic>();
  int sends = 0, resets = 0;
  Object? resetBody;
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
  }) {
    expect(authenticated, isFalse);
    expect(method, 'POST');
    if (path == '/auth/forgot-password') {
      sends++;
      return sent.future;
    }
    expect(path, '/auth/reset-password');
    resets++;
    resetBody = body;
    return reset.future;
  }
}

Widget host(LenlabStore store, Widget child) => CustomerScope(
  store: store,
  child: MaterialApp(
    theme: P2.theme(),
    home: child,
    onGenerateRoute: (settings) => MaterialPageRoute<void>(
      settings: settings,
      builder: (_) => Scaffold(body: Text('Route ${settings.name}')),
    ),
  ),
);

void main() {
  testWidgets('variable-height history still reaches the final message', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 650));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = LenlabStore()..signedIn = true;
    addTearDown(store.dispose);
    final api = ChatApi(store);
    api.rows.clear();
    for (var i = 0; i < 70; i++) {
      api.rows.add({
        'id': 'v$i',
        'sender_type': 'admin',
        'message': i == 69
            ? 'Final variable message'
            : ('Message $i ' + ('Long paragraph ' * (i % 8) * 8)),
      });
    }
    await tester.pumpWidget(host(store, ChatPage(support: true, api: api)));
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byKey(const ValueKey('customer-chat-messages')),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    expect(position.extentAfter, lessThan(2));
    expect(find.text('Final variable message'), findsOneWidget);
  });
  testWidgets(
    'late chat send cannot clear a new-session draft or reload its history',
    (tester) async {
      final store = LenlabStore()..signedIn = true;
      addTearDown(store.dispose);
      final api = ChatApi(store)..pending = Completer<dynamic>();
      await tester.pumpWidget(host(store, ChatPage(support: true, api: api)));
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Old request');
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi'));
      await tester.pump();
      expect(api.sends, 1);
      await tester.enterText(find.byType(TextField), 'New draft');
      store.logout();
      api.pending!.complete();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'New draft',
      );
      expect(find.text('Old request'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  for (final outcome in ['session', 'dispose']) {
    testWidgets('recovery ignores completion after $outcome', (tester) async {
      final store = LenlabStore();
      addTearDown(store.dispose);
      final api = RecoveryApi(store);
      await tester.pumpWidget(host(store, PasswordPage(api: api)));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('recovery-email')),
        'buyer@example.test',
      );
      await tester.tap(find.byKey(const ValueKey('recovery-submit')));
      await tester.pump();
      expect(api.sends, 1);
      if (outcome == 'dispose')
        await tester.pumpWidget(const SizedBox.shrink());
      else
        store.signedIn = true;
      api.sent.complete({'message': 'Old response'});
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('recovery-token')), findsNothing);
      expect(find.text('Old response'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  for (final method in CheckoutPaymentMethod.values) {
    for (final payment in [
      PaymentState.pending,
      PaymentState.confirmed,
      PaymentState.failed,
    ]) {
      testWidgets('$method label is independent of $payment', (tester) async {
        final store = LenlabStore()..signedIn = true;
        addTearDown(store.dispose);
        final seed = store.orders.first;
        final order = Order(
          id: 'payment',
          lines: seed.lines,
          address: seed.address,
          paymentMethod: method,
          payment: payment,
        );
        final total = order.total;
        await tester.pumpWidget(
          host(
            store,
            Scaffold(
              body: SingleChildScrollView(
                child: OrderDetailInformation(order: order),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final bank = find.textContaining('Chuyển khoản ngân hàng');
        final cod = find.textContaining('Thanh toán khi nhận hàng (COD)');
        expect(
          bank,
          method == CheckoutPaymentMethod.bankTransfer
              ? findsOneWidget
              : findsNothing,
        );
        expect(
          cod,
          method == CheckoutPaymentMethod.cod ? findsOneWidget : findsNothing,
        );
        expect(order.total, total);
        expect(order.payment, payment);
      });
    }
  }
  test('chat timestamp uses Vietnam time, crosses date boundary and ignores absent values', () {
    expect(chatMessageTime('2026-12-09T23:30:00Z'), '06:30 · 10/12/2026');
    expect(chatMessageTime(null), isNull);
    expect(chatMessageTime('invalid'), isNull);
  });
  testWidgets(
    'long chat opens at latest and incoming polling preserves reading position',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 650));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LenlabStore()..signedIn = true;
      addTearDown(store.dispose);
      final api = ChatApi(store);
      await tester.pumpWidget(host(store, ChatPage(support: true, api: api)));
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      await tester.pumpAndSettle();
      final list = find.byKey(const ValueKey('customer-chat-messages'));
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          )
          .position;
      expect(position.extentAfter, lessThan(2));
      expect(find.text('Message 34'), findsOneWidget);
      expect(find.text('09:30 · 09/12/2026'), findsWidgets);
      final send = find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == 'Gửi',
      );
      expect(tester.widget<IconButton>(send).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(tester.widget<IconButton>(send).onPressed, isNull);
      await tester.drag(list, const Offset(0, 700));
      await tester.pumpAndSettle();
      final offset = position.pixels;
      api.rows.add({
        'id': 'incoming',
        'message': 'Latest from staff',
        'sender_type': 'admin',
        'created_at': '2026-12-09T02:32:00Z',
      });
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(position.pixels, closeTo(offset, 1));
      expect(find.text('Tin nhắn mới'), findsOneWidget);
      await tester.tap(find.text('Tin nhắn mới'));
      await tester.pumpAndSettle();
      expect(position.extentAfter, lessThan(2));
      expect(find.text('Latest from staff'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'send from older history follows the reply, double submit stays guarded and error preserves draft',
    (tester) async {
      final store = LenlabStore()..signedIn = true;
      addTearDown(store.dispose);
      final api = ChatApi(store)..pending = Completer<dynamic>();
      await tester.pumpWidget(host(store, ChatPage(support: true, api: api)));
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      await tester.pumpAndSettle();
      final list = find.byKey(const ValueKey('customer-chat-messages'));
      await tester.drag(list, const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'My new message');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      expect(api.sends, 1);
      api.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('My new message'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      api.pending = Completer<dynamic>();
      await tester.enterText(find.byType(TextField), 'Keep draft');
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi'));
      await tester.pump();
      expect(api.sends, 2);
      api.pending!.completeError(
        const RepositoryException('Không gửi được tin'),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Keep draft',
      );
      expect(find.text('Không gửi được tin'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'recovery shows separate steps, guards duplicate requests and clears secrets on success',
    (tester) async {
      final store = LenlabStore();
      addTearDown(store.dispose);
      final api = RecoveryApi(store);
      await tester.pumpWidget(host(store, PasswordPage(api: api)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('recovery-token')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('recovery-submit')));
      await tester.pumpAndSettle();
      expect(api.sends, 0);
      expect(find.text('Nhập email hợp lệ.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('recovery-email')),
        'buyer@example.test',
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      expect(api.sends, 1);
      api.sent.complete({
        'message': 'Nếu tài khoản tồn tại, hướng dẫn sẽ được gửi.',
      });
      await tester.pumpAndSettle();
      final token = find.byKey(const ValueKey('recovery-token'));
      await tester.ensureVisible(token);
      await tester.enterText(token, 'a' * 64);
      for (final index in [1, 2]) {
        final field = find.byKey(ValueKey('reset-password-$index'));
        await tester.ensureVisible(field);
        await tester.enterText(field, 'new-password');
      }
      await tester.tap(find.byTooltip('Hiện mật khẩu mới'));
      await tester.pump();
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const ValueKey('reset-password-1')),
                matching: find.byType(TextField),
              ),
            )
            .obscureText,
        isFalse,
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      expect(api.resets, 1);
      expect(api.resetBody, {'token': 'a' * 64, 'password': 'new-password'});
      api.reset.complete({'message': 'Đã cập nhật mật khẩu.'});
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('recovery-token')), findsNothing);
      expect(find.byKey(const ValueKey('reset-password-1')), findsNothing);
      await tester.ensureVisible(find.text('Về đăng nhập'));
      await tester.tap(find.text('Về đăng nhập'));
      await tester.pumpAndSettle();
      expect(find.text('Route /login'), findsOneWidget);
    },
  );
  testWidgets(
    'recovery error keeps draft and change email clears the previous token at 320px text150',
    (tester) async {
      tester.view.physicalSize = const Size(320, 850);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final store = LenlabStore();
      addTearDown(store.dispose);
      final api = RecoveryApi(store);
      await tester.pumpWidget(host(store, PasswordPage(api: api)));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('recovery-email')),
        'buyer@example.test',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('recovery-submit')));
      await tester.tap(find.byKey(const ValueKey('recovery-submit')));
      await tester.pump();
      api.sent.complete({});
      await tester.pumpAndSettle();
      for (final pair in [
        ('recovery-token', 'b' * 64),
        ('reset-password-1', 'new-password'),
        ('reset-password-2', 'new-password'),
      ]) {
        final field = find.byKey(ValueKey(pair.$1));
        await tester.ensureVisible(field);
        await tester.enterText(field, pair.$2);
      }
      await tester.ensureVisible(find.byKey(const ValueKey('recovery-submit')));
      await tester.tap(find.byKey(const ValueKey('recovery-submit')));
      await tester.pump();
      api.reset.completeError(const RepositoryException('Mã không hợp lệ'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('recovery-token')))
            .controller!
            .text,
        'b' * 64,
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const ValueKey('reset-password-1')),
            )
            .controller!
            .text,
        'new-password',
      );
      await tester.ensureVisible(find.text('Đổi email'));
      await tester.tap(find.text('Đổi email'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('recovery-email')), findsOneWidget);
      expect(find.byKey(const ValueKey('recovery-token')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'size guide keeps fixed support CTA and opens existing route on small large-text screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 850);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final store = LenlabStore();
      addTearDown(store.dispose);
      await tester.pumpWidget(host(store, const SizeGuidePage()));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Quay lại'), findsOneWidget);
      expect(find.byIcon(Icons.headset_mic_outlined), findsOneWidget);
      expect(
        tester.getRect(find.text('Liên hệ hỗ trợ')).bottom,
        lessThanOrEqualTo(850),
      );
      await tester.tap(find.text('Liên hệ hỗ trợ'));
      await tester.pumpAndSettle();
      expect(find.text('Route /live-support'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
