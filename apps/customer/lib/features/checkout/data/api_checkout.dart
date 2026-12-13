import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../cart/data/api_cart.dart';

class CheckoutRejected extends RepositoryException {
  const CheckoutRejected(super.message);
}

class ApiCheckout {
  ApiCheckout(this.store, {this.client});
  final LenlabStore store;
  final http.Client? client;
  static const base = String.fromEnvironment(
    'LENLAB_API_URL',
    defaultValue: 'http://10.0.2.2:3000/api',
  );
  static String requestId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final h = bytes.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  Future<Map<String, dynamic>> submit(
    String requestId,
    String paymentMethod, {
    CartLine? direct,
    String orderNote = '',
    String? directCode,
    int directDiscount = 0,
  }) async {
    final actor = store.captureSession();
    final token = store.requireCustomer().accessToken;
    final address = store.deliveryAddress;
    if (token == null ||
        token.isEmpty ||
        address == null ||
        (direct == null && store.checkoutLines.isEmpty)) {
      throw const RepositoryException(
        'Vui lòng kiểm tra đăng nhập, giỏ hàng và địa chỉ.',
      );
    }
    if (direct == null && store.apiVoucherStale)
      throw const RepositoryException(
        'Giỏ hàng đã đổi. Vui lòng chọn lại voucher.',
      );
    final items = direct == null ? ApiCart.of(store).selectedItems() : null;
    final variantId = direct?.product.variants
        .where((v) => v.name == direct.variant)
        .firstOrNull
        ?.id;
    if (direct != null && (variantId == null || variantId.isEmpty))
      throw const RepositoryException('Vui lòng tải lại sản phẩm.');

    try {
      final response = await (client?.post ?? http.post)(
        Uri.parse('$base/orders'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'requestId': requestId,
          if (items != null) 'items': items,
          if (direct != null)
            'direct': {
              'id': variantId,
              'quantity': direct.quantity,
              'unitPrice': direct.product.price,
            },
          'expectedDiscount': direct == null
              ? store.checkoutDiscount
              : directDiscount,
          if (direct != null && directCode != null) 'voucherCode': directCode,
          'recipientName': address.name,
          'phone': address.phone,
          'address': address.full,
          'paymentMethod': paymentMethod,
          if (direct == null && store.coupon.isNotEmpty)
            'voucherCode': store.coupon,
          'note': orderNote,
        }),
      ).timeout(const Duration(seconds: 20));
      store.requireSession(actor);
      final result = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode != 201) {
        final message = result is Map && result['message'] is String
            ? result['message'] as String
            : 'Không thể tạo đơn hàng.';
        if (response.statusCode == 400 || response.statusCode == 422) {
          throw CheckoutRejected(message);
        }
        throw RepositoryException(message);
      }
      if (result is! Map<String, dynamic> || result['order'] is! Map)
        throw const RepositoryException('Kết quả đơn hàng không hợp lệ.');
      return result;
    } on TimeoutException {
      throw const RepositoryException(
        'Chưa nhận được kết quả. Hãy bấm thử lại để kiểm tra cùng đơn hàng.',
      );
    } on http.ClientException {
      throw const RepositoryException(
        'Mất kết nối. Hãy bấm thử lại để kiểm tra cùng đơn hàng.',
      );
    } on FormatException {
      throw const RepositoryException('Kết quả đơn hàng không hợp lệ.');
    }
  }
}
