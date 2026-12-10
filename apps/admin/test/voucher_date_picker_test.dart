import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/app.dart';
import 'package:lenlab_admin/features/coupons/data/admin_fixed_coupon_source.dart';
import 'package:lenlab_admin/features/coupons/data/admin_voucher_source.dart';

import 'support/admin_test_session.dart';

void main() {
  test(
    'accepts one or two digit days/months without accepting invalid dates',
    () {
      expect(
        MockAdminVoucherSource.date('7/12/2026'),
        DateTime.utc(2026, 12, 7),
      );
      expect(
        MockAdminVoucherSource.date('07/12/2026'),
        DateTime.utc(2026, 12, 7),
      );
      expect(
        MockAdminVoucherSource.date(' 7/2/2026 '),
        DateTime.utc(2026, 2, 7),
      );
      expect(MockAdminVoucherSource.date('31/2/2026'), isNull);
      expect(MockAdminVoucherSource.date('29/2/2026'), isNull);
      expect(
        MockAdminVoucherSource.date('29/2/2028'),
        DateTime.utc(2028, 2, 29),
      );
      expect(MockAdminVoucherSource.date('7/13/2026'), isNull);
      expect(MockAdminVoucherSource.date('2026-12-07'), isNull);
      const valid = AdminFixedCoupon(
        startDateLabel: '7/12/2026',
        expiryDateLabel: '31/12/2026',
      );
      expect(() => MockAdminVoucherSource.validate(valid), returnsNormally);
      for (final end in ['6/12/2026', '7/12/2026', '31/2/2026']) {
        expect(
          () => MockAdminVoucherSource.validate(
            AdminFixedCoupon(startDateLabel: '7/12/2026', expiryDateLabel: end),
          ),
          throwsArgumentError,
        );
      }
    },
  );

  for (final type in ['fixed', 'percentage']) {
    testWidgets(
      '$type opens Vietnamese calendars for both fields and preserves cancellation',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final session = await createSession();
        await tester.pumpWidget(
          AdminApp(session: session, initialRoute: '/vouchers/$type'),
        );
        await tester.pumpAndSettle();
        final start = find.byKey(const ValueKey('coupon-field-NGÀY BẮT ĐẦU'));
        final end = find.byKey(const ValueKey('coupon-field-NGÀY HẾT HẠN'));
        await tester.ensureVisible(start);
        await tester.enterText(start, '7/12/2026');
        await tester.tap(find.byTooltip('Chọn ngày bắt đầu'));
        await tester.pumpAndSettle();
        expect(find.byType(DatePickerDialog), findsOneWidget);
        expect(
          tester
              .widget<CalendarDatePicker>(find.byType(CalendarDatePicker))
              .initialDate,
          DateTime(2026, 12, 7),
        );
        await tester.tap(find.text('15').last);
        await tester.tap(find.text('Chọn'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextFormField>(start).controller!.text,
          '15/12/2026',
        );

        await tester.enterText(end, '31/12/2026');
        await tester.tap(end);
        await tester.pumpAndSettle();
        expect(find.byType(DatePickerDialog), findsOneWidget);
        expect(find.text('Chọn ngày hết hạn'), findsOneWidget);
        await tester.tap(find.text('Hủy'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextFormField>(end).controller!.text,
          '31/12/2026',
        );

        await tester.tap(find.byTooltip('Chọn ngày hết hạn'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('20').last);
        await tester.tap(find.text('Chọn'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextFormField>(end).controller!.text,
          '20/12/2026',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
