import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class ApiOrderActions extends StatelessWidget {
  const ApiOrderActions({super.key, required this.order});
  final Order order;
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
            onPressed: () => Navigator.pushNamed(context, '/live-support'),
            child: const Text('Nhắn nhân viên'),
          ),
          if (order.state == OrderState.delivered)
            FilledButton(
              onPressed: () => Navigator.pushNamed(
                context,
                '/write-review',
                arguments: order.id,
              ),
              child: const Text('Đánh giá'),
            ),
        ],
      ),
    ),
  );
}
