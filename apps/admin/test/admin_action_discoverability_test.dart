import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/app.dart';
import 'package:lenlab_admin/features/products/data/admin_products_source.dart';
import 'package:lenlab_admin/shared/widgets/unavailable_bulk_checkbox.dart';

import 'support/admin_test_session.dart';

void main() {
  testWidgets(
    'product actions share the final column and remain reachable on narrow screens',
    (t) async {
      t.view.physicalSize = const Size(390, 1200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final session = await createSession();
      await t.pumpWidget(AdminApp(initialRoute: '/products', session: session));
      await t.pumpAndSettle();
      final edit = find.byKey(
        ValueKey('product-edit-${session.products.products.first.sku}'),
      );
      expect(find.text('THAO TÁC'), findsOneWidget);
      expect(
        find.byIcon(Icons.edit_outlined),
        findsNWidgets(AdminProductsQuery.pageSize),
      );
      expect(
        find.textContaining('Chưa hỗ trợ chọn/xóa hàng loạt'),
        findsOneWidget,
      );
      await t.ensureVisible(edit);
      await t.pumpAndSettle();
      expect(t.getRect(edit).right, lessThanOrEqualTo(390));
      expect(edit.hitTestable(), findsOneWidget);
      await t.tap(edit);
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await t.enterText(
        find.byKey(const ValueKey('product-name')),
        'Edited from visible action',
      );
      await t.ensureVisible(find.byKey(const ValueKey('product-save')));
      await t.tap(find.byKey(const ValueKey('product-save')));
      await t.pumpAndSettle();
      expect(
        session.products.products.first.name,
        'Edited from visible action',
      );
      expect(t.takeException(), isNull);
    },
  );
  for (final route in ['/products', '/orders', '/customers']) {
    testWidgets('$route bulk controls explicitly disabled with reason', (
      t,
    ) async {
      final session = await createSession();
      await t.pumpWidget(AdminApp(initialRoute: route, session: session));
      await t.pumpAndSettle();
      expect(find.byType(UnavailableBulkCheckbox), findsWidgets);
      for (final c in t.widgetList<Checkbox>(find.byType(Checkbox))) {
        expect(c.onChanged, isNull);
        expect(c.semanticLabel, 'Chọn hàng loạt chưa hỗ trợ');
      }
      expect(
        find.byTooltip(
          'Chưa hỗ trợ chọn hàng loạt. Dùng thao tác của từng dòng.',
        ),
        findsWidgets,
      );
      if (route == '/orders') {
        expect(
          find.text(
            'Dữ liệu mock trong RAM • Mở Chi tiết để cập nhật trạng thái. Chưa hỗ trợ chọn hàng loạt.',
          ),
          findsOneWidget,
        );
        expect(
          find.text('Dữ liệu mock • Chỉ đọc • Chưa kết nối backend'),
          findsNothing,
        );
      }
    });
  }
}
