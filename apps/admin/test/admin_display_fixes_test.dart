import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/features/dashboard/data/dashboard_source.dart';
import 'package:lenlab_admin/features/dashboard/presentation/widgets/dashboard_metrics.dart';
import 'package:lenlab_admin/features/orders/data/admin_orders_source.dart';
import 'package:lenlab_admin/features/orders/data/admin_order_detail.dart';
import 'package:lenlab_admin/features/orders/presentation/widgets/order_detail_cards.dart';
import 'package:lenlab_admin/features/orders/presentation/widgets/orders_table.dart';

void main() {
  testWidgets('overview metric cards remain equal height when a label wraps', (
    t,
  ) async {
    t.view.physicalSize = const Size(1000, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardMetrics(
            live: true,
            snapshot: DashboardSnapshot(
              salesLabel: '2.500.000đ',
              newOrders: 3,
              newCustomers: 11,
              lowStock: 4,
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final heights = t
        .widgetList(find.byType(DashboardCard))
        .indexed
        .map((e) => t.getSize(find.byType(DashboardCard).at(e.$1)).height)
        .toSet();
    expect(heights.length, 1);
    expect(t.takeException(), isNull);
  });
  for (final note in <String?>[null, '', '   ']) {
    testWidgets('empty customer note $note shows an explicit message', (
      t,
    ) async {
      final summary = AdminOrderSummary(
        id: 'LEN-000001',
        customerName: 'Buyer',
        phone: '0123456789',
        placedAt: null,
        total: 100,
        payment: AdminOrderPayment.cod,
        status: AdminOrderStatus.pending,
        note: note,
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrderCustomerCard(detail: AdminOrderDetail(summary: summary)),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Không có ghi chú'), findsOneWidget);
    });
  }
  testWidgets('short order codes stay on a single line in the table', (
    t,
  ) async {
    t.view.physicalSize = const Size(1000, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrdersTable(
            orders: [
              const AdminOrderSummary(
                id: 'LEN-000001',
                customerName: 'Buyer',
                phone: '0123456789',
                placedAt: null,
                total: 100,
                payment: AdminOrderPayment.cod,
                status: AdminOrderStatus.pending,
              ),
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.text('#LEN-000001')).maxLines, 1);
    expect(t.takeException(), isNull);
  });
}
