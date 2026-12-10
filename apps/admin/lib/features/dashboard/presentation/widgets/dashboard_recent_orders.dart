import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../../app/admin_order_navigation.dart';
import '../../../../data/admin_api.dart';
import '../../../orders/data/admin_order_summary.dart';
import '../../../orders/data/api_admin_orders_source.dart';
import 'dashboard_metrics.dart';

class DashboardRecentOrders extends StatefulWidget {
  const DashboardRecentOrders({
    super.key,
    required this.api,
    required this.refreshVersion,
  });

  final AdminApi api;
  final int refreshVersion;

  @override
  State<DashboardRecentOrders> createState() => _DashboardRecentOrdersState();
}

class _DashboardRecentOrdersState extends State<DashboardRecentOrders> {
  late var request = ApiAdminOrdersSource.loadRecent(widget.api);

  @override
  void didUpdateWidget(covariant DashboardRecentOrders oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion) {
      request = ApiAdminOrdersSource.loadRecent(widget.api);
    }
  }

  @override
  Widget build(BuildContext context) => DashboardCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Đơn hàng gần đây',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        FutureBuilder<
          List<({AdminOrderSummary summary, String? paymentStatus})>
        >(
          future: request,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator(
                semanticsLabel: 'Đang tải đơn hàng gần đây',
              );
            }
            if (snapshot.hasError) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Không tải được đơn hàng gần đây.'),
                  TextButton(
                    onPressed: () => setState(() {
                      request = ApiAdminOrdersSource.loadRecent(widget.api);
                    }),
                    child: const Text('Thử lại đơn hàng'),
                  ),
                ],
              );
            }
            final orders = snapshot.requireData;
            if (orders.isEmpty) return const Text('Chưa có đơn hàng.');
            return Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  for (final (summary: order, :paymentStatus) in orders)
                    ListTile(
                      title: Text(
                        '#${order.displayCode} · ${order.customerName}',
                      ),
                      subtitle: Text(
                        [
                          money(order.total),
                          order.status.label,
                          if (paymentStatus != null)
                            paymentStatus
                          else
                            order.payment.label,
                        ].join(' · '),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openAdminOrderDetail(context, order.id),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    ),
  );
}
