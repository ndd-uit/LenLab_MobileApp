import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:lenlab_shared/lenlab_shared.dart';

class ApiOrders {
  ApiOrders(this.store, {http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl =
          baseUrl ??
          const String.fromEnvironment(
            'LENLAB_API_URL',
            defaultValue: 'http://10.0.2.2:3000/api',
          );
  final LenlabStore store;
  final http.Client _client;
  final String _baseUrl;

  Future<dynamic> get(String path) async {
    final stamp = store.captureSession();
    final token = store.requireCustomer().accessToken;
    if (token == null || token.isEmpty)
      throw const RepositoryException('Vui lòng đăng nhập lại.');
    try {
      final response = await _client
          .get(
            Uri.parse('$_baseUrl$path'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 15));
      store.requireSession(stamp);
      if (response.statusCode != 200)
        throw const RepositoryException('Không thể tải đơn hàng.');
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on TimeoutException {
      throw const RepositoryException('Kết nối quá thời gian.');
    } on http.ClientException {
      throw const RepositoryException('Không kết nối được backend.');
    } on FormatException {
      throw const RepositoryException('Dữ liệu đơn hàng không hợp lệ.');
    }
  }

  Order mapOrder(Map<dynamic, dynamic> data) {
    final owner = store.requireCustomer().id;
    final lines = ((data['order_items'] as List?) ?? []).map((item) {
      final p = item['products'] is Map ? item['products'] as Map : const {};
      final images = p['product_images'] is List
          ? p['product_images'] as List
          : const [];
      final snapshot = item['variant_snapshot'];
      final parts = snapshot is Map
          ? [
              snapshot['color'],
              snapshot['size'],
            ].whereType<String>().where((v) => v.isNotEmpty).join(' · ')
          : '';
      final product = Product(
        id: item['product_id'] as String? ?? '',
        name: p['name'] as String? ?? 'Sản phẩm',
        price: (item['unit_price'] as num).round(),
        image:
            item['image_snapshot'] as String? ??
            (images.isNotEmpty ? images.first['url'] as String? ?? '' : ''),
        category: '',
      );
      return CartLine(
        product,
        quantity: (item['quantity'] as num).toInt(),
        variant: parts.isNotEmpty
            ? parts
            : item['variant'] as String? ?? 'Tiêu chuẩn',
      );
    }).toList();
    final status = switch (data['status']) {
      'processing' || 'confirmed' => OrderState.processing,
      'shipping' => OrderState.shipping,
      'delivered' || 'completed' => OrderState.delivered,
      'cancelled' => OrderState.cancelled,
      _ => OrderState.pending,
    };
    final payment = switch (data['payment_status']) {
      'cod' => PaymentState.cod,
      'confirmed' || 'paid' || 'vnpay_paid' => PaymentState.confirmed,
      'failed' || 'vnpay_failed' => PaymentState.failed,
      _ => PaymentState.pending,
    };
    return Order(
      ownerId: owner,
      id: data['id'] as String,
      orderCode: data['order_code'] as String?,
      displayOrderCode: data['display_code'] as String?,
      reviewedProductIds: {
        for (final review in (data['own_reviews'] as List? ?? const []))
          if (review['product_id'] case final String id) id,
      },
      paymentMethod: switch (data['payment_method']) {
        'bankTransfer' => CheckoutPaymentMethod.bankTransfer,
        'cod' => CheckoutPaymentMethod.cod,
        _ => null,
      },
      lines: lines,
      address: Address(
        ownerId: owner,
        name: data['recipient_name'] as String? ?? '',
        phone: data['phone'] as String? ?? '',
        street: data['address'] as String? ?? '',
        city: '',
        district: '',
        ward: '',
      ),
      state: status,
      payment: payment,
      shipping: (data['shipping_fee'] as num?)?.round() ?? 0,
      discount: (data['discount'] as num?)?.round() ?? 0,
      note: data['note'] as String? ?? '',
      createdAt: DateTime.tryParse(data['created_at'] as String? ?? ''),
      paymentExpiresAt: DateTime.tryParse(
        data['payment_expires_at'] as String? ?? '',
      ),
      paymentServerTime: DateTime.tryParse(
        data['server_time'] as String? ?? '',
      ),
      paymentReviewRequired: data['payment_review_required'] == true,
      cancelReason: data['cancel_reason'] as String?,
    );
  }
}

class ApiOrderListSource implements OrderListSource {
  ApiOrderListSource(this.api);
  final ApiOrders api;
  @override
  Future<List<Order>> load({OrderState? state}) async {
    final data = await api.get('/orders');
    if (data is! List)
      throw const RepositoryException('Dữ liệu đơn hàng không hợp lệ.');
    final orders = data.map((e) => api.mapOrder(e as Map)).toList();
    for (final order in orders) {
      api.store.cacheOrder(order);
    }
    return orders.where((o) => state == null || o.state == state).toList();
  }
}

class ApiOrderDetailSource implements OrderDetailSource {
  ApiOrderDetailSource(this.api);
  final ApiOrders api;
  @override
  Future<Order?> load(String id) async {
    final data = await api.get('/orders/${Uri.encodeComponent(id)}');
    if (data is! Map)
      throw const RepositoryException('Dữ liệu đơn hàng không hợp lệ.');
    final order = api.mapOrder(data);
    api.store.cacheOrder(order);
    return order;
  }
}
