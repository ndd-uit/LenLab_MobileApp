import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/voucher_source.dart';

String voucherExpiryLabel(String raw) {
  final parts = raw.trim().split('/');
  if (parts.length != 3 || parts.last.length < 2) return raw;
  final day = parts.first.padLeft(2, '0');
  final month = parts[1].padLeft(2, '0');
  final year = parts.last.substring(parts.last.length - 2);
  return 'HSD: $day/$month/$year';
}

/// Measure each ticket's content; a long campaign must not stretch its peers.
class VoucherCardLayout {
  const VoucherCardLayout(
    this.titleHeight,
    this.descriptionHeight,
    this.buttonWidth,
    this.stackFooter, [
    this.horizontalPadding = 16,
  ]);
  final double titleHeight, descriptionHeight, buttonWidth;
  final bool stackFooter;
  final double horizontalPadding;

  factory VoucherCardLayout.measure(
    WalletVoucher voucher,
    double width,
    TextScaler scaler,
    TextDirection direction,
  ) {
    double measure(
      String text,
      double size,
      double height,
      FontWeight weight, {
      double? maxWidth,
    }) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'packages/lenlab_shared/BeVietnamPro',
            fontSize: size,
            height: height,
            fontWeight: weight,
            letterSpacing: .25,
          ),
        ),
        textScaler: scaler,
        textDirection: direction,
      )..layout(maxWidth: maxWidth ?? double.infinity);
      final result = maxWidth == null ? painter.width : painter.height;
      painter.dispose();
      return result;
    }

    final horizontalPadding = width < 320 ? 8.0 : 16.0;
    final contentWidth = width * .7 - horizontalPadding * 2;
    var title = scaler.scale(20), description = 0.0;
    final badgeWidth = voucher.isNew
        ? measure('Mới', 10, 1.5, FontWeight.w700) + 24
        : 0;
    title = math.max(
      title,
      measure(
        voucher.title,
        16,
        1.25,
        FontWeight.w700,
        maxWidth: contentWidth - badgeWidth,
      ),
    );
    description = math.max(
      description,
      measure(
        voucher.description,
        12,
        16 / 12,
        FontWeight.w400,
        maxWidth: contentWidth,
      ),
    );
    final expiry = measure(
      voucherExpiryLabel(voucher.expiry),
      horizontalPadding == 8 ? 11 : 12,
      16 / 12,
      FontWeight.w500,
    );
    final label = switch (voucher.status) {
      WalletVoucherStatus.expired => 'Hết hạn',
      WalletVoucherStatus.used => 'Đã dùng',
      WalletVoucherStatus.customerLimitReached => 'Đã hết lượt của bạn',
      WalletVoucherStatus.available =>
        voucher.kind == WalletVoucherKind.cash ? 'Sao chép' : 'Dùng ngay',
    };
    final button =
        measure(label, 12, 16 / 12, FontWeight.w700) +
        32 +
        (voucher.kind == WalletVoucherKind.cash ? 13.917 : 0);
    return VoucherCardLayout(
      title,
      description,
      button.ceilToDouble(),
      expiry + button + 4 > contentWidth,
      horizontalPadding,
    );
  }
}
