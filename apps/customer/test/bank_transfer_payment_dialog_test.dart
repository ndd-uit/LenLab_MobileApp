import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/features/checkout/presentation/widgets/bank_transfer_payment_dialog.dart';

void main() {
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
