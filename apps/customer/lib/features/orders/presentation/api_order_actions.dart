import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../app/customer_scope.dart';
import '../../../shared/data/customer_api.dart';

class ApiOrderActions extends StatefulWidget {
  const ApiOrderActions({super.key, required this.order, required this.reload});
  final Order order;
  final VoidCallback reload;
  @override
  State<ApiOrderActions> createState() => _ApiOrderActionsState();
}

class _ApiOrderActionsState extends State<ApiOrderActions> {
  bool busy = false;
  Future<void> cancel() async {
    if (busy) return;
    final reason = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hủy đơn hàng?'),
        content: TextField(
          controller: reason,
          maxLength: 500,
          decoration: const InputDecoration(
            labelText: 'Lý do hủy (không bắt buộc)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ đơn'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hủy đơn'),
          ),
        ],
      ),
    );
    final text = reason.text.trim();
    reason.dispose();
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    try {
      await CustomerApi(CustomerScope.of(context)).request(
        '/orders/${widget.order.id}/cancel',
        method: 'POST',
        body: {'reason': text.isEmpty ? 'Khách yêu cầu hủy' : text},
      );
      if (mounted) {
        widget.reload();
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Đã hủy đơn hàng.')));
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Material(
    color: P2.rose,
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.all(12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          OutlinedButton(
            onPressed: busy
                ? null
                : () => Navigator.pushNamed(context, '/live-support'),
            child: const Text('Nhắn nhân viên'),
          ),
          if (widget.order.state == OrderState.pending)
            OutlinedButton(
              onPressed: busy ? null : cancel,
              child: Text(busy ? 'Đang xử lý…' : 'Hủy đơn'),
            ),
          if (widget.order.state == OrderState.delivered)
            FilledButton(
              onPressed: () => Navigator.pushNamed(
                context,
                '/write-review',
                arguments: widget.order.id,
              ),
              child: const Text('Đánh giá'),
            ),
          if (widget.order.state == OrderState.delivered)
            OutlinedButton(
              onPressed: () => Navigator.pushNamed(
                context,
                '/returns',
                arguments: widget.order.id,
              ),
              child: const Text('Đổi/trả'),
            ),
        ],
      ),
    ),
  );
}
