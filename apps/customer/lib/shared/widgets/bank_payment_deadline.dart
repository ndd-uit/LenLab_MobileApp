import 'dart:async';

import 'package:flutter/material.dart';

/// The server owns expiry. Timer ticks render its remaining duration.
class BankPaymentDeadline extends StatefulWidget {
  const BankPaymentDeadline({
    super.key,
    required this.expiresAt,
    this.serverTime,
    required this.builder,
  });
  final DateTime expiresAt;
  final DateTime? serverTime;
  final Widget Function(BuildContext, Duration) builder;
  @override
  State<BankPaymentDeadline> createState() => _BankPaymentDeadlineState();
}

class _BankPaymentDeadlineState extends State<BankPaymentDeadline> {
  Timer? timer;
  late Duration initialRemaining;

  void start() {
    timer?.cancel();
    initialRemaining = widget.expiresAt.difference(
      widget.serverTime ?? DateTime.now(),
    );
    timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (Duration(seconds: timer.tick) >= initialRemaining) timer.cancel();
      setState(() {});
    });
  }

  @override
  void initState() {
    super.initState();
    start();
  }

  @override
  void didUpdateWidget(covariant BankPaymentDeadline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expiresAt != widget.expiresAt ||
        oldWidget.serverTime != widget.serverTime) {
      start();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remaining = initialRemaining - Duration(seconds: timer?.tick ?? 0);
    return widget.builder(
      context,
      remaining.isNegative ? Duration.zero : remaining,
    );
  }
}

String bankPaymentRemainingLabel(Duration remaining) {
  if (remaining <= Duration.zero) return 'Đã hết thời gian thanh toán';
  final seconds = (remaining.inMilliseconds / 1000).ceil();
  final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
  return 'Thanh toán trong $minutes:${(seconds % 60).toString().padLeft(2, '0')}';
}
