import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/app.dart';
import 'package:lenlab_admin/app/admin_session.dart';
import 'package:lenlab_admin/features/products/data/admin_products_source.dart';
import 'package:lenlab_admin/features/orders/data/admin_orders_source.dart';
import 'package:lenlab_admin/features/coupons/data/admin_voucher_source.dart';

import 'support/admin_test_session.dart';

Future<AdminSession> mount(WidgetTester t, String route) async {
  t.view.physicalSize = const Size(1280, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final session = await createSession();
  await t.pumpWidget(AdminApp(session: session, initialRoute: route));
  await t.pumpAndSettle();
  return session;
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> productFields(WidgetTester t) async {
  for (final f in {
    'sku': 'UI-1',
    'name': 'UI Product',
    'price': '12000',
    'stock': '3',
  }.entries) {
    await t.enterText(find.byKey(ValueKey('product-${f.key}')), f.value);
  }
}

void main() {
  testWidgets(
    'confirmed cancellation updates mock status and keeps snapshot amounts',
    (t) async {
      final session = await mount(t, '/orders/detail?id=ORD-202501');
      final before = session.orders.orders.first;
      await tap(t, find.text('Hủy đơn'));
      await tap(t, find.text('Xác nhận hủy'));
      expect(session.orders.orders.first.status, AdminOrderStatus.cancelled);
      expect(session.orders.orders.first.total, before.total);
      expect(session.orders.orders.first.payment, before.payment);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Duyệt đơn'),
            )
            .onPressed,
        isNull,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'retained voucher save cannot recreate private data after reauthentication',
    (t) async {
      final session = await mount(t, '/vouchers/fixed');
      final old = t
          .widget<FilledButton>(find.byKey(const ValueKey('coupon-draft')))
          .onPressed!;
      session.signOut();
      await t.pumpAndSettle();
      await t.runAsync(() => session.signIn('new', 'test'));
      await t.pumpAndSettle();
      old();
      await t.pumpAndSettle();
      expect(session.vouchers.items, isEmpty);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'product form validates then adds edits hides deletes and preserves others',
    (t) async {
      final session = await mount(t, '/products');
      final original = session.products.products.last;
      await tap(t, find.text('Thêm mới'));
      await tap(t, find.byKey(const ValueKey('product-save')));
      expect(find.text('Trường bắt buộc'), findsNWidgets(4));
      expect(session.products.products.length, adminProductFixtures.length);
      await productFields(t);
      await tap(
        t,
        find.byWidgetPredicate(
          (widget) => widget is FormField<ProductCategory>,
        ),
      );
      await tap(t, find.text(ProductCategory.fashion.label).last);
      await tap(t, find.byKey(const ValueKey('product-save')));
      expect(session.products.products.first.category, ProductCategory.fashion);
      expect(find.text('UI Product'), findsOneWidget);
      await tap(t, find.byTooltip('Chỉnh sửa UI Product'));
      await t.enterText(find.byKey(const ValueKey('product-price')), '15000');
      await tap(t, find.byType(SwitchListTile));
      await tap(t, find.byKey(const ValueKey('product-save')));
      expect(session.products.products.first.price, 15000);
      expect(session.products.products.first.visible, isTrue);
      await tap(t, find.byTooltip('Xóa UI Product'));
      await tap(t, find.text('Hủy'));
      expect(session.products.products.first.sku, 'UI-1');
      await tap(t, find.byTooltip('Xóa UI Product'));
      await tap(t, find.widgetWithText(FilledButton, 'Xóa sản phẩm'));
      expect(find.text('UI Product'), findsNothing);
      expect(session.products.products.last, same(original));
      expect(session.orders.orders, orderedEquals(adminOrderFixtures));
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'product state survives navigation; old dialog cannot save after logout',
    (t) async {
      final session = await mount(t, '/products');
      await tap(t, find.text('Thêm mới'));
      await productFields(t);
      await tap(t, find.byKey(const ValueKey('product-save')));
      final nav = t.state<NavigatorState>(find.byType(Navigator));
      nav.pushNamed('/orders');
      await t.pumpAndSettle();
      nav.pushNamed('/products');
      await t.pumpAndSettle();
      expect(find.text('UI Product'), findsOneWidget);
      await tap(t, find.text('Thêm mới'));
      await productFields(t);
      final callback = t
          .widget<FilledButton>(find.byKey(const ValueKey('product-save')))
          .onPressed!;
      session.signOut();
      await t.pumpAndSettle();
      callback();
      await t.pumpAndSettle();
      expect(session.products.products.length, adminProductFixtures.length);
      expect(find.textContaining('Phiên quản trị đã thay đổi'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'order confirm delivered updates details and underlying list without payment mutation',
    (t) async {
      final session = await mount(t, '/orders/detail?id=ORD-202501');
      final before = session.orders.orders.first;
      await tap(t, find.text('Duyệt đơn'));
      expect(find.byType(SnackBar), findsNothing);
      expect(session.orders.orders.first.status, AdminOrderStatus.shipping);
      await tap(t, find.text('Xác nhận đã giao'));
      expect(session.orders.orders.first.status, AdminOrderStatus.delivered);
      expect(session.orders.orders.first.total, before.total);
      expect(session.orders.orders.first.payment, before.payment);
      final nav = t.state<NavigatorState>(find.byType(Navigator));
      nav.pushNamed('/orders');
      await t.pumpAndSettle();
      expect(find.text('Đã giao'), findsWidgets);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'order cancel confirmation can abort and logout makes retained confirmation harmless',
    (t) async {
      final session = await mount(t, '/orders/detail?id=ORD-202501');
      await tap(t, find.text('Hủy đơn'));
      await tap(t, find.text('Quay lại'));
      expect(session.orders.orders.first.status, AdminOrderStatus.pending);
      await tap(t, find.text('Hủy đơn'));
      session.signOut();
      await t.pumpAndSettle();
      await tap(t, find.text('Xác nhận hủy'));
      expect(session.orders.orders.first.status, AdminOrderStatus.pending);
      expect(t.takeException(), isNull);
    },
  );
  for (final fixed in [true, false]) {
    testWidgets(
      '${fixed ? 'Fixed' : 'Percentage'} saves edits publishes unpublishes and survives type navigation',
      (t) async {
        final session = await mount(
          t,
          fixed ? '/vouchers/fixed' : '/vouchers/percentage',
        );
        Future<void> field(String label, String value) async {
          final f = find.byKey(ValueKey('coupon-field-$label'));
          await t.ensureVisible(f);
          await t.enterText(f, value);
        }

        await field('Mã giảm giá', fixed ? 'FIXEDTEST' : 'PERCENTTEST');
        await field('Giá trị giảm *', fixed ? '10000' : '20');
        if (!fixed) await field('Giảm tối đa (nếu theo %)', '5000');
        await field('Giá trị đơn hàng tối thiểu', '0');
        await field('Giới hạn số lượng', '10');
        await field('NGÀY BẮT ĐẦU', '01/11/2026');
        await field('NGÀY HẾT HẠN', '05/11/2026');
        await tap(t, find.byKey(const ValueKey('coupon-draft')));
        expect(session.vouchers.items.length, 1);
        expect(find.byKey(const ValueKey('coupon-draft')), findsOneWidget);
        expect(find.byKey(const ValueKey('coupon-create')), findsNothing);
        expect(find.text('Tạo mã'), findsNothing);
        expect(
          session.vouchers.items.single.publication,
          AdminVoucherPublication.draft,
        );
        final id = session.vouchers.items.single.id;
        expect(
          t.getRect(find.byKey(ValueKey('saved-voucher-$id'))).top,
          greaterThan(
            t.getRect(find.byKey(const ValueKey('coupon-draft'))).bottom,
          ),
        );
        await tap(t, find.text('Sửa nháp'));
        await field('Giá trị giảm *', fixed ? '12000' : '25');
        await tap(t, find.byKey(const ValueKey('coupon-draft')));
        expect(session.vouchers.items.single.id, id);
        expect(session.vouchers.items.single.version, 2);
        await tap(t, find.text('Công bố'));
        expect(
          session.vouchers.items.single.publication,
          AdminVoucherPublication.published,
        );
        await tap(t, find.text('Ngừng công bố'));
        expect(
          session.vouchers.items.single.publication,
          AdminVoucherPublication.hidden,
        );
        await tap(t, find.text('Tạo bản nháp khác'));
        final codeField = find.byKey(
          const ValueKey('coupon-field-Mã giảm giá'),
        );
        expect(t.widget<TextFormField>(codeField).controller!.text, isEmpty);
        expect(t.getRect(codeField).top, greaterThanOrEqualTo(0));
        expect(t.getRect(codeField).bottom, lessThan(1200));
        t
            .state<NavigatorState>(find.byType(Navigator))
            .pushNamed(fixed ? '/vouchers/percentage' : '/vouchers/fixed');
        await t.pumpAndSettle();
        expect(find.byKey(ValueKey('saved-voucher-$id')), findsOneWidget);
        expect(find.text(fixed ? 'FIXEDTEST' : 'PERCENTTEST'), findsOneWidget);
        expect(session.vouchers.items.length, 1);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'voucher incomplete publish and invalid numeric form do not claim success',
    (t) async {
      final session = await mount(t, '/vouchers/fixed');
      await t.enterText(
        find.byKey(const ValueKey('coupon-field-Giá trị giảm *')),
        '-1',
      );
      await tap(t, find.byKey(const ValueKey('coupon-draft')));
      expect(session.vouchers.items, isEmpty);
      await t.enterText(
        find.byKey(const ValueKey('coupon-field-Giá trị giảm *')),
        '10000',
      );
      await tap(t, find.byKey(const ValueKey('coupon-draft')));
      await tap(t, find.text('Công bố'));
      expect(
        session.vouchers.items.single.publication,
        AdminVoucherPublication.draft,
      );
      expect(find.textContaining('trước publish'), findsOneWidget);
      session.signOut();
      await t.pumpAndSettle();
      expect(session.vouchers.items, isEmpty);
      expect(t.takeException(), isNull);
    },
  );
}
