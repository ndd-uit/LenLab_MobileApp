import 'package:flutter/material.dart';

import '../domain/models.dart';

/// Shared by Customer and Admin; labels and order transitions remain app-owned.
abstract final class OrderStatusPalette {
  static const waitingBackground = Color(0xFFFEF9C3);
  static const waitingForeground = Color(0xFF854D0E);
  static const shippingBackground = Color(0xFFDBEAFE);
  static const shippingForeground = Color(0xFF1E40AF);
  static const deliveredBackground = Color(0xFFDCFCE7);
  static const deliveredForeground = Color(0xFF166534);
  static const cancelledBackground = Color(0xFFFEE2E2);
  static const cancelledForeground = Color(0xFF991B1B);

  static (Color background, Color foreground) of(OrderState state) =>
      switch (state) {
        OrderState.pending ||
        OrderState.processing => (waitingBackground, waitingForeground),
        OrderState.shipping => (shippingBackground, shippingForeground),
        OrderState.delivered => (deliveredBackground, deliveredForeground),
        OrderState.cancelled => (cancelledBackground, cancelledForeground),
      };
}
