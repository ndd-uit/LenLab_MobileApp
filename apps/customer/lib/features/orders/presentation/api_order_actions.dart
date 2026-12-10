import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'widgets/order_detail_actions.dart';
import '../../../app/customer_scope.dart';
import '../../../shared/data/customer_api.dart';

class ApiOrderActions extends StatefulWidget {
  const ApiOrderActions({
    super.key,
    required this.order,
    required this.canReview,
    this.onOpenQr,
    this.loadingQr = false,
    this.canAct,
    this.onCancelled,
    this.api,
  });
  final Order order;
  final bool canReview;
  final VoidCallback? onOpenQr;
  final bool loadingQr;
  final bool Function()? canAct;
  final VoidCallback? onCancelled;
  final CustomerApi? api;
  @override
  State<ApiOrderActions> createState() => _ApiOrderActionsState();
}

class _ApiOrderActionsState extends State<ApiOrderActions> {
  bool cancelling = false;
  bool get eligible =>
      widget.order.state == OrderState.pending &&
      [
        CheckoutPaymentMethod.cod,
        CheckoutPaymentMethod.bankTransfer,
      ].contains(widget.order.paymentMethod) &&
      [
        PaymentState.cod,
        PaymentState.pending,
        PaymentState.failed,
      ].contains(widget.order.payment) &&
      !widget.order.paymentReviewRequired;

  Future<void> cancel() async {
    if (cancelling || !eligible || widget.onCancelled == null) return;
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    final id = widget.order.id;
    bool current() =>
        mounted &&
        store.isCurrentSession(actor) &&
        widget.order.id == id &&
        widget.order.ownerId == actor.userId &&
        (widget.canAct?.call() ?? true) &&
        ModalRoute.of(context)?.isCurrent == true;
    if (!current()) return;
    setState(() => cancelling = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Hủy đơn hàng?'),
          content: Text(
            'Bạn muốn hủy đơn #${widget.order.displayCode}? Thao tác chỉ thực hiện khi đơn còn chờ xác nhận và chưa thanh toán.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Giữ đơn'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xác nhận hủy'),
            ),
          ],
        ),
      );
      if (confirmed != true || !current() || !eligible) return;
      final response = await (widget.api ?? CustomerApi(store)).request(
        '/orders/${Uri.encodeComponent(id)}/cancel',
        method: 'POST',
      );
      if (!current()) return;
      if (response is! Map ||
          response['id'] != id ||
          response['user_id'] != actor.userId ||
          response['status'] != 'cancelled') {
        throw const RepositoryException(
          'Chưa xác nhận được kết quả hủy. Vui lòng tải lại đơn hàng.',
        );
      }
      widget.onCancelled!();
    } catch (error) {
      if (current()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is RepositoryException
                  ? error.message
                  : 'Không thể hủy đơn. Vui lòng tải lại để kiểm tra.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) => OrderDetailActions(
    order: widget.order,
    canReview: widget.canReview,
    onOpenQr: widget.onOpenQr,
    loadingQr: widget.loadingQr,
    canAct: () =>
        !cancelling &&
        (widget.canAct?.call() ??
            (CustomerScope.of(context).ownsOrder(widget.order) &&
                ModalRoute.of(context)?.isCurrent == true)),
    onCancel: eligible && widget.onCancelled != null ? cancel : null,
    cancelling: cancelling,
    supportRoute: '/live-support',
  );
}
