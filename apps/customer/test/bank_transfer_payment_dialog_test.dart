import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/features/checkout/presentation/widgets/bank_transfer_payment_dialog.dart';

void main() {
  for (final width in [320.0, 400.0]) {
    testWidgets('success action is centered at width $width and large text', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.5)),
            child: child!,
          ),
          home: const Scaffold(body: BankPaymentSuccessDialog(amount: 35000)),
        ),
      );
      await tester.pumpAndSettle();
      final button = tester.getRect(
        find.widgetWithText(FilledButton, 'Xem đơn hàng'),
      );
      final dialog = tester.getRect(find.byType(AlertDialog));
      expect(button.center.dx, closeTo(dialog.center.dx, 1));
      expect(button.height, greaterThanOrEqualTo(48));
      expect(button.left, greaterThan(dialog.left));
      expect(button.right, lessThan(dialog.right));
      expect(tester.takeException(), isNull);
    });
  }

  Future<void> openMonitored(
    WidgetTester tester,
    Future<bool> Function() check,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => BankTransferPaymentDialog(
                  qrUrl: Uri.parse('data:image/png;base64,'),
                  bank: 'Test',
                  holder: 'Test',
                  account: '000',
                  amount: 35000,
                  reference: 'LEN000008',
                  checkPayment: check,
                ),
              ),
              child: const Text('Mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'checkout QR confirms only after server confirmation and stops polling',
    (tester) async {
      var calls = 0;
      await openMonitored(tester, () async => ++calls >= 2);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Thanh toán thành công!'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Thanh toán thành công!'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      await tester.pump(const Duration(seconds: 15));
      expect(calls, 2);
      await tester.tap(find.text('Xem đơn hàng'));
      await tester.pumpAndSettle();
      expect(find.byType(BankTransferPaymentDialog), findsNothing);
    },
  );

  testWidgets(
    'checkout QR retries errors and checks immediately on foreground resume',
    (tester) async {
      var calls = 0;
      await openMonitored(tester, () async {
        if (++calls == 1) throw Exception('offline');
        return true;
      });
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Thanh toán thành công!'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump(const Duration(seconds: 15));
      expect(calls, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Thanh toán thành công!'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'checkout QR deduplicates pending checks and ignores completion after dismissal',
    (tester) async {
      final response = Completer<bool>();
      var calls = 0;
      await openMonitored(tester, () {
        calls++;
        return response.future;
      });
      await tester.pump(const Duration(seconds: 5));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 10));
      expect(calls, 1);
      await tester.tap(find.text('Về đơn hàng'));
      await tester.pumpAndSettle();
      response.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('Thanh toán thành công!'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'uses server time and hides payment details when the countdown expires',
    (tester) async {
      final serverTime = DateTime.utc(2040, 1, 1);
      final deadline = serverTime.add(const Duration(seconds: 2));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BankTransferPaymentDialog(
              qrUrl: Uri.parse('data:image/png;base64,'),
              bank: 'Test',
              holder: 'Test',
              account: '000',
              amount: 10000,
              reference: 'LEN000123',
              serverTime: serverTime,
              expiresAt: deadline,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Thanh toán trong 00:02'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Đã hết thời gian thanh toán'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(find.text('LEN000123'), findsNothing);
      expect(find.textContaining('Nếu đã chuyển tiền'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Transfer dialog stays usable at 320px and copies exact values', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 560));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const reference = 'LL0123456789ABCDEF0123456789ABCDEF';
    final copied = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.4)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => BankTransferPaymentDialog(
                  qrUrl: Uri.parse('data:image/png;base64,'),
                  bank: 'Ngân hàng mẫu',
                  holder: 'CHU TAI KHOAN MAU',
                  account: '0000000000',
                  amount: 210000,
                  reference: reference,
                ),
              ),
              child: const Text('Mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();
    expect(find.text('Đơn đang chờ xác nhận thanh toán.'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Lưu QR')).dy,
      lessThan(tester.getCenter(find.text('Ngân hàng mẫu')).dy),
    );
    expect(find.text('Mở ngân hàng'), findsNothing);
    expect(find.text('Lưu QR'), findsOneWidget);
    final qrImage = tester.widget<Image>(find.byType(Image));
    expect(qrImage.width, inInclusiveRange(240, 260));
    expect(qrImage.height, qrImage.width);
    expect(tester.getRect(find.text('Về đơn hàng')).bottom, lessThan(560));

    for (final label in ['số tài khoản', 'nội dung chuyển khoản']) {
      final button = find.byTooltip('Sao chép $label');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Đã sao chép $label.'), findsOneWidget);
    }
    expect(copied, ['0000000000', reference]);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Về đơn hàng'));
    await tester.pumpAndSettle();
    expect(find.byType(BankTransferPaymentDialog), findsNothing);
  });
}
