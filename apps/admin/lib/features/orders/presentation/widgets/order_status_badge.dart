import '../../../../shared/widgets/admin_list_styles.dart';

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../data/admin_order_summary.dart';

class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge({super.key, required this.status});
  final AdminOrderStatus status;
  @override
  Widget build(BuildContext context) {
    final (background, foreground) = OrderStatusPalette.of(switch (status) {
      AdminOrderStatus.pending => OrderState.pending,
      AdminOrderStatus.processing => OrderState.processing,
      AdminOrderStatus.shipping => OrderState.shipping,
      AdminOrderStatus.delivered => OrderState.delivered,
      AdminOrderStatus.cancelled => OrderState.cancelled,
    });
    return Container(
      padding: adminBadgePadding,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(adminBadgeRadius),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: 12,
          height: 16 / 12,
          fontWeight: FontWeight.w500,
          color: foreground,
        ),
      ),
    );
  }
}
