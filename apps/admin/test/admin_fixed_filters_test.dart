import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/app.dart';
import 'package:lenlab_admin/shared/layout/admin_sidebar.dart';
import 'package:lenlab_admin/shared/widgets/admin_filtered_list.dart';

import 'support/admin_test_session.dart';

void main() {
  testWidgets('Desktop filters stay fixed when results scroll', (tester) async {
    tester.view.physicalSize = const Size(1440, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(AdminApp(session: await createSession()));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AdminSidebar),
        matching: find.byIcon(Icons.person_outline),
      ),
      findsOneWidget,
    );
    for (final name in ['products', 'orders', 'customers']) {
      final nav = find.byKey(ValueKey('admin-nav-$name'));
      await tester.ensureVisible(nav);
      await tester.tap(nav);
      await tester.pumpAndSettle();
      final panel = find.byType(AdminFilteredList);
      final bar = find.byWidget(
        tester.widget<AdminFilteredList>(panel).filters,
      );
      final origin = tester.getTopLeft(bar);
      final scroll = find
          .descendant(
            of: panel,
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            ),
          )
          .first;
      final position = tester.state<ScrollableState>(scroll).position;
      await tester.drag(scroll, const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(0), reason: name);
      expect(tester.getTopLeft(bar), origin, reason: name);
      expect(tester.takeException(), isNull);
    }
  });
}
