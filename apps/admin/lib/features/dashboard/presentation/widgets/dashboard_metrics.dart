import 'package:flutter/material.dart';

import '../../../../shared/layout/admin_styles.dart';
import '../../data/dashboard_source.dart';

class DashboardCard extends StatelessWidget {
  const DashboardCard({
    super.key,
    required this.child,
    this.padding = 20,
    this.onTap,
  });
  final Widget child;
  final double padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: const Color(0xFFF9FAFB)),
      borderRadius: BorderRadius.circular(16),
      boxShadow: const [
        BoxShadow(
          color: Color(0x08000000),
          offset: Offset(0, 2),
          blurRadius: 10,
        ),
      ],
    ),
    child: onTap == null
        ? Padding(padding: EdgeInsets.all(padding), child: child)
        : Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Padding(padding: EdgeInsets.all(padding), child: child),
            ),
          ),
  );
}

class DashboardMetrics extends StatelessWidget {
  const DashboardMetrics({
    super.key,
    required this.snapshot,
    this.live = false,
    this.onLowStockTap,
  });
  final DashboardSnapshot snapshot;
  final bool live;
  final VoidCallback? onLowStockTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = constraints.maxWidth >= 880 * scale
          ? 4
          : constraints.maxWidth >= 420 * scale
          ? 2
          : 1;
      final width = (constraints.maxWidth - (columns - 1) * 24) / columns;
      final cards = [
        _Metric(
          live ? 'Tổng doanh thu' : 'Tổng doanh số',
          snapshot.salesLabel,
          'imgBackground',
          live ? null : snapshot.salesChange ?? '—',
          const Color(0xFFF0FDF4),
          const Color(0xFF344D24),
          'imgContainer13',
        ),
        _Metric(
          live ? 'Đơn đang chờ hoặc đang thực hiện' : 'Đơn hàng mới',
          '${snapshot.newOrders}',
          'imgBackground1',
          live ? null : snapshot.ordersChange ?? '—',
          const Color(0xFFEFF6FF),
          const Color(0xFF244968),
          'imgContainer14',
        ),
        _Metric(
          live ? 'Tổng khách hàng' : 'Khách hàng mới',
          '${snapshot.newCustomers}',
          'imgBackground2',
          live ? null : snapshot.customersChange ?? '—',
          const Color(0xFFFFF7ED),
          adminActive,
          'imgContainer15',
        ),
        _Metric(
          live ? 'Biến thể tồn dưới 5' : 'Sắp hết kho',
          '${snapshot.lowStock}',
          'imgBackground3',
          live ? null : (snapshot.lowStock > 0 ? '!' : '—'),
          const Color(0xFFFEF2F2),
          adminActive,
          null,
          onTap: onLowStockTap,
        ),
      ];
      return Wrap(
        spacing: 24,
        runSpacing: 24,
        children: [
          for (final card in cards) SizedBox(width: width, child: card),
        ],
      );
    },
  );
}

class _Metric extends StatelessWidget {
  const _Metric(
    this.label,
    this.value,
    this.icon,
    this.change,
    this.badgeBackground,
    this.badgeColor,
    this.arrow, {
    this.onTap,
  });
  final String label, value, icon;
  final String? change;
  final Color badgeBackground, badgeColor;
  final String? arrow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 144),
    child: DashboardCard(
      padding: 16,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SizedBox(width: 35, height: 36, child: adminAsset(icon, 35, 36)),
              if (onTap != null)
                const Icon(Icons.chevron_right, color: adminActive),
              if (change case final badge?)
                Tooltip(
                  message: 'Chỉ số minh họa P2; chưa có kỳ đối chiếu thực tế.',
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBackground,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (arrow != null) ...[
                          adminAsset(arrow!, 8, 8),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          badge,
                          style: TextStyle(
                            fontSize: 12,
                            height: 16 / 12,
                            fontWeight: FontWeight.w600,
                            color: badgeColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(12) * 32 / 12,
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                height: 16 / 12,
                color: adminText,
              ),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(24) * 32 / 24,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 24,
                  height: 32 / 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
