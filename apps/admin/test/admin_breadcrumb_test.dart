import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/app.dart';
import 'package:lenlab_admin/app/admin_order_navigation.dart';
import 'package:lenlab_admin/app/admin_customer_navigation.dart';
import 'package:lenlab_admin/shared/widgets/admin_breadcrumb.dart';

import 'support/admin_test_session.dart';

void main() {
  testWidgets('breadcrumb wraps at 320 text150 and only parent activates', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminBreadcrumb(
            parent: 'Khách hàng',
            current: 'Khách hàng có tên dài trên màn hình nhỏ',
            onParent: () => taps++,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Khách hàng có tên dài trên màn hình nhỏ'));
    expect(taps, 0);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(taps, 1);
    expect(t.takeException(), isNull);
  });

  for (final kind in ['orders', 'customers']) {
    testWidgets(
      '$kind parent preserves list route or falls back from dashboard',
      (t) async {
        for (final fromList in [true, false]) {
          final origin = fromList ? '/$kind' : '/';
          final navigator = GlobalKey<NavigatorState>();
          await t.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              navigatorKey: navigator,
              initialRoute: origin,
              onGenerateRoute: (settings) => MaterialPageRoute<void>(
                settings: settings,
                builder: (context) => Scaffold(
                  body: settings.name!.contains('/detail')
                      ? TextButton(
                          onPressed: () => kind == 'orders'
                              ? backToAdminOrders(context)
                              : backToAdminCustomers(context),
                          child: const Text('parent'),
                        )
                      : TextButton(
                          onPressed: () => kind == 'orders'
                              ? openAdminOrderDetail(context, 'test-id')
                              : openAdminCustomerDetail(context, 'test-id'),
                          child: const Text('open'),
                        ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          final original = ModalRoute.of(t.element(find.text('open')));
          await t.tap(find.text('open'));
          await t.pumpAndSettle();
          await t.tap(find.text('parent'));
          await t.pumpAndSettle();
          final current = ModalRoute.of(t.element(find.text('open')));
          expect(current!.settings.name, '/$kind');
          if (fromList) expect(current, same(original));
          expect(t.takeException(), isNull);
        }
      },
    );
  }

  for (final action in ['cancel', 'back']) {
    testWidgets(
      'dirty voucher $action asks before leaving and retains draft on cancel',
      (t) async {
        t.view.physicalSize = const Size(1280, 1500);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        await t.pumpWidget(
          AdminApp(
            session: await createSession(),
            initialRoute: '/vouchers/fixed',
          ),
        );
        await t.pumpAndSettle();
        final field = find.byType(TextField).first;
        await t.enterText(field, 'DRAFTONLY');
        Future<void> leave() async {
          if (action == 'back') {
            await t.binding.handlePopRoute();
          } else {
            final target = find.byKey(
              ValueKey(
                action == 'breadcrumb'
                    ? 'coupon-parent-breadcrumb'
                    : 'coupon-cancel',
              ),
            );
            await t.ensureVisible(target);
            await t.tap(target);
          }
          await t.pumpAndSettle();
        }

        await leave();
        expect(find.text('Bỏ thay đổi chưa lưu?'), findsOneWidget);
        await t.tap(find.text('Tiếp tục chỉnh sửa'));
        await t.pumpAndSettle();
        expect(t.widget<TextField>(field).controller!.text, 'DRAFTONLY');
        await leave();
        await t.tap(find.text('Bỏ thay đổi'));
        await t.pumpAndSettle();
        expect(find.text('Tổng quan').last, findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(t.takeException(), isNull);
      },
    );
  }
}
