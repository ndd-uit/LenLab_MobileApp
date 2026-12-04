import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/navigation.dart';

import '../../../../app/customer_scope.dart';

import '../../../reviews/presentation/review_navigation.dart';

import '../order_detail_styles.dart';

class OrderDetailActions extends StatelessWidget {
  const OrderDetailActions({super.key, required this.order, this.canAct});
  final Order order;
  final bool Function()? canAct;
  @override
  Widget build(BuildContext context) => Material(
    color: P2.rose,
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: _Action(
              label: 'Hỗ trợ',
              icon: Icons.headset_mic_outlined,
              onPressed: () {
                if (canAct?.call() ?? context.mounted) {
                  go(context, '/support', order.id);
                }
              },
            ),
          ),
          if (CustomerScope.of(context).canReviewOrder(order)) ...[
            const SizedBox(width: 12),
            Expanded(
              child: _Action(
                label: 'Đánh giá',
                onPressed: () {
                  if (canAct?.call() ?? context.mounted) {
                    openOrderReview(context, order.id);
                  }
                },
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class _Action extends StatelessWidget {
  const _Action({required this.label, required this.onPressed, this.icon});
  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: P2.rose,
      borderRadius: BorderRadius.circular(24),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .25),
          offset: const Offset(0, 4),
          blurRadius: 4,
        ),
      ],
    ),
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: P2.rose,
        foregroundColor: P2.ink,
        minimumSize: const Size(44, 52),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        side: const BorderSide(color: Color(0xFFE8DDD0)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        textStyle: orderDetailType(
          14,
          weight: FontWeight.w600,
          height: 20 / 14,
        ),
      ),
      child: icon == null
          ? Text(label, textAlign: TextAlign.center)
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18),
                const SizedBox(width: 6),
                Flexible(child: Text(label, textAlign: TextAlign.center)),
              ],
            ),
    ),
  );
}
