import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class CartSummary extends StatelessWidget {
  const CartSummary({
    super.key,
    required this.subtotal,
    required this.discount,
    this.quote,
    this.useQuote = false,
  });
  final int subtotal, discount;
  final CheckoutQuote? quote;
  final bool useQuote;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(color: Color(0x0DFFFFFF), height: 1),
      const SizedBox(height: 16),
      _row(
        'Tiền hàng',
        useQuote && quote == null ? 'Đang tính…' : money(subtotal),
      ),
      const SizedBox(height: 12),
      _row(
        'Tiền giảm giá',
        useQuote && quote?.itemsDiscountVnd == null
            ? 'Chưa xác định'
            : '${discount > 0 ? '-' : ''}${money(discount)}',
      ),
      const SizedBox(height: 12),
      _row(
        useQuote && quote?.grandTotalVnd != null
            ? 'Tổng thanh toán'
            : 'Tiền hàng sau giảm',
        useQuote
            ? (quote?.grandTotalVnd == null
                  ? 'Chưa xác định'
                  : money(quote!.grandTotalVnd!))
            : money(subtotal - discount),
      ),
      if (!useQuote)
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text(
            'Phí vận chuyển được tính ở bước thanh toán.',
            style: TextStyle(fontSize: 12, color: P2.brown),
          ),
        ),
      if (useQuote && quote?.grandTotalVnd == null) ...[
        const SizedBox(height: 8),
        Text(
          _quoteMessage,
          key: const ValueKey('cart-quote-status'),
          style: const TextStyle(fontSize: 14, height: 1.5, color: P2.brown),
        ),
      ],
    ],
  );
  String get _quoteMessage {
    if (quote == null || quote!.status == CheckoutQuoteStatus.loading) {
      return 'Đang tính ưu đãi và phí vận chuyển…';
    }
    return switch (quote!.reason) {
      'ADDRESS_REQUIRED' =>
        'Nhập địa chỉ ở bước Thanh toán để tính phí vận chuyển.',
      'SHIPPING_CONTEXT_REQUIRED' =>
        'Cần xác định phí vận chuyển cho địa chỉ nhận hàng ở bước Thanh toán.',
      'EMPTY_SELECTION' => 'Chọn ít nhất một sản phẩm để tính tiền.',
      'CONFIG_INCOMPLETE' => 'Ưu đãi chưa đủ cấu hình. Chọn ưu đãi khác hoặc Không dùng voucher trong Ví.',
      'LEGACY_COUPON_CONFLICT' =>
        'Không thể cộng dồn mã giảm giá. Kiểm tra lựa chọn trong Ví voucher.',
      _ =>
        quote!.status == CheckoutQuoteStatus.stale
            ? 'Thông tin tính tiền đã thay đổi. Kiểm tra lại ở bước Thanh toán.'
            : 'Chưa tính được tổng tiền. Kiểm tra lại ở bước Thanh toán hoặc bỏ voucher trong Ví.',
    };
  }

  Widget _row(String label, String value) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Text(
          label,
          style: P2
              .serif(14, color: P2.brown)
              .copyWith(height: 1.5, letterSpacing: 0),
        ),
      ),
      const SizedBox(width: 8),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.right,
          style: P2
              .serif(14, color: const Color(0xFF0F0F0F))
              .copyWith(height: 20 / 14, letterSpacing: 0),
        ),
      ),
    ],
  );
}
