import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/navigation.dart';

import '../../../../app/customer_scope.dart';
import '../../../reviews/presentation/review_navigation.dart';
import '../buy_again_dialog.dart';
import 'order_action_button.dart';

class OrderDetailActions extends StatefulWidget {
  const OrderDetailActions({
    super.key,
    required this.order,
    this.canAct,
    this.canReview,
    this.onOpenQr,
    this.loadingQr = false,
    this.onCancel,
    this.cancelling = false,
    this.supportRoute = '/support',
  });
  final Order order;
  final bool Function()? canAct;
  final bool? canReview;
  final VoidCallback? onOpenQr;
  final bool loadingQr;
  final VoidCallback? onCancel;
  final bool cancelling;
  final String supportRoute;
  @override
  State<OrderDetailActions> createState() => _OrderDetailActionsState();
}

class _OrderDetailActionsState extends State<OrderDetailActions> {
  bool buyingAgain = false;
  bool get allowed =>
      mounted &&
      (widget.canAct?.call() ??
          (CustomerScope.of(context).ownsOrder(widget.order) &&
              ModalRoute.of(context)?.isCurrent == true));

  Future<void> buyAgain() async {
    if (!allowed || buyingAgain) return;
    setState(() => buyingAgain = true);
    try {
      await openBuyAgain(context, widget.order);
    } finally {
      if (mounted) setState(() => buyingAgain = false);
    }
  }

  @override
  Widget build(BuildContext context) => Material(
    color: P2.rose,
    child: SizedBox(
      width: double.infinity,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            if (widget.onCancel != null)
              OrderActionButton(
                widget.cancelling ? 'Đang hủy…' : 'Hủy đơn',
                outline: true,
                onPressed: widget.cancelling ? null : widget.onCancel,
              ),
            OrderActionButton(
              'Hỗ trợ',
              outline: true,
              icon: Icons.headset_mic_outlined,
              onPressed: () {
                if (allowed) {
                  go(
                    context,
                    widget.supportRoute,
                    widget.supportRoute == '/live-support'
                        ? widget.order.displayCode
                        : widget.order.id,
                  );
                }
              },
            ),
            if (widget.order.state == OrderState.delivered)
              OrderActionButton(
                'Mua lại',
                outline: true,
                onPressed: buyingAgain ? null : buyAgain,
              ),
            if (widget.canReview ??
                CustomerScope.of(context).canReviewOrder(widget.order))
              OrderActionButton(
                'Đánh giá',
                onPressed: () {
                  if (allowed) openOrderReview(context, widget.order.id);
                },
              ),
            if (widget.onOpenQr != null)
              OrderActionButton(
                widget.loadingQr ? 'Đang tải mã QR…' : 'Mở mã QR',
                primary: true,
                onPressed: widget.loadingQr
                    ? null
                    : () {
                        if (allowed) widget.onOpenQr!();
                      },
              ),
          ],
        ),
      ),
    ),
  );
}
