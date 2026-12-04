import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class ApiOrderActions extends StatelessWidget {
  const ApiOrderActions({
    super.key,
    required this.order,
    required this.canReview,
    this.onOpenQr,
    this.onRefreshPayment,
    this.loadingQr = false,
  });
  final Order order;
  final bool canReview;
  final VoidCallback? onOpenQr;
  final VoidCallback? onRefreshPayment;
  final bool loadingQr;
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
          OutlinedButton.icon(
            onPressed: () => Navigator.pushNamed(context, '/live-support'),
            icon: const Icon(Icons.headset_mic_outlined, size: 18),
            label: const Text('Hỗ trợ'),
          ),
          if (onRefreshPayment != null)
            OutlinedButton(
              onPressed: loadingQr ? null : onRefreshPayment,
              child: const Text('Kiểm tra thanh toán'),
            ),
          if (onOpenQr != null)
            FilledButton(
              onPressed: loadingQr ? null : onOpenQr,
              child: Text(loadingQr ? 'Đang tải mã QR…' : 'Mở mã QR'),
            ),
          if (canReview)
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
