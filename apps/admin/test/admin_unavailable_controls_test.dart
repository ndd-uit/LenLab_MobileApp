import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/app.dart';
import 'package:lenlab_admin/shared/layout/admin_styles.dart';

import 'support/admin_test_session.dart';

void main() {
  for (final scenario in [
    ('/', 'Tạo đơn hàng mới', 'chưa hỗ trợ tạo đơn trực tiếp'),
    ('/orders', 'Tạo đơn hàng', 'Chưa hỗ trợ tạo đơn trực tiếp'),
    ('/customers', 'Thêm người dùng', 'chưa hỗ trợ thêm, sửa hoặc khóa'),
    ('/settings', 'Lưu thay đổi', 'chưa hỗ trợ thay đổi hoặc lưu'),
    ('/conversations', 'Gửi phản hồi', 'chưa hỗ trợ gửi phản hồi'),
    ('/conversations/chatbot', 'Lưu kịch bản', 'chưa hỗ trợ chỉnh sửa, lưu'),
    ('/reviews', 'Duyệt', 'chưa hỗ trợ duyệt, ẩn hoặc phản hồi'),
  ]) {
    testWidgets(
      '${scenario.$1}: unavailable actions are visibly disabled with an explanation',
      (t) async {
        t.view.physicalSize = const Size(390, 1500);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = 1.2;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final session = await createSession();
        await t.pumpWidget(
          AdminApp(session: session, initialRoute: scenario.$1),
        );
        await t.pumpAndSettle();
        expect(find.textContaining(scenario.$3), findsWidgets);
        final buttons = find.byWidgetPredicate(
          (w) =>
              w is ButtonStyleButton &&
              w.child is Text &&
              (w.child as Text).data == scenario.$2,
        );
        // Icon buttons wrap their label in an internal row: include their ancestry.
        final action = buttons.evaluate().isNotEmpty
            ? buttons.first
            : find
                  .ancestor(
                    of: find.text(scenario.$2).first,
                    matching: find.byWidgetPredicate(
                      (w) => w is ButtonStyleButton,
                    ),
                  )
                  .first;
        final button = t.widget<ButtonStyleButton>(action);
        expect(button.onPressed, isNull);
        expect(
          button.style!.backgroundColor!.resolve({WidgetState.disabled}),
          adminDisabledBackground,
        );
        expect(
          button.style!.foregroundColor!.resolve({WidgetState.disabled}),
          adminDisabledForeground,
        );
        await t.ensureVisible(action);
        await t.tap(action);
        await t.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(session.signedIn, isTrue);
        expect(t.takeException(), isNull);
      },
    );
  }
}
