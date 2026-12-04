import 'package:flutter/foundation.dart';

import '../../../data/admin_api.dart';
import 'admin_order_detail.dart';
import 'admin_orders_source.dart';

typedef AdminOrderEvent = ({String label, DateTime? at});

class ApiAdminOrdersSource extends ChangeNotifier
    implements AdminOrdersSource, AdminOrderCommands {
  ApiAdminOrdersSource(this.api);
  final AdminApi api;
  bool _disposed = false;

  Future<List<AdminOrderEvent>> loadHistory(String orderCode) async {
    final rows = await api.request(
      '/admin/orders/by-code/${Uri.encodeComponent(orderCode)}/history',
    ) as List;
    return [
      for (final row in rows)
        (
          label: switch (row['type']) {
            'placed' => 'Đơn hàng đã đặt',
            'sepay_confirmed' => 'SePay đã xác nhận thanh toán',
            'status_changed' => 'Chuyển sang ${_status(row['to']).label}',
            _ => 'Cập nhật đơn hàng',
          },
          at: DateTime.tryParse(row['at'] as String? ?? '')?.toLocal(),
        ),
    ];
  }

  static Future<List<({AdminOrderSummary summary, String? paymentStatus})>>
  loadRecent(AdminApi api) async {
    final rows = (await api.request('/admin/orders/recent') as List)
        .cast<Map<String, dynamic>>();
    return [
      for (final row in rows)
        (summary: _summary(row), paymentStatus: _paymentStatus(row)),
    ];
  }

  @override
  Future<AdminOrdersResult> fetch(AdminOrdersQuery query) async {
    final params = Uri(
      queryParameters: {
        'page': '${query.page}',
        if (query.search.trim().isNotEmpty) 'q': query.search.trim(),
        if (query.status case final status?) 'status': status.name,
        if (query.payment case final payment?) 'payment': payment.name,
      },
    ).query;
    final response = await api.request('/admin/orders?$params') as Map;
    return AdminOrdersResult(
      items: (response['data'] as List)
          .cast<Map<String, dynamic>>()
          .map(_summary)
          .toList(),
      page: (response['page'] as num).toInt(),
      total: (response['total'] as num).toInt(),
    );
  }

  Future<Map<String, dynamic>?> _find(String code) async =>
      await api.request('/admin/orders/by-code/${Uri.encodeComponent(code)}')
          as Map<String, dynamic>?;

  @override
  Future<AdminOrderDetail?> detail(String id) async {
    final row = await _find(id);
    if (row == null) return null;
    return AdminOrderDetail(
      summary: _summary(row),
      apiId: row['id'] as String?,
      canEditRecipient: row['status'] == 'pending',
      updatedAt: row['updated_at'] as String?,
      address: row['address'] as String?,
      shipping: (row['shipping_fee'] as num?)?.toInt(),
      discount: (row['discount'] as num?)?.toInt(),
      nextStatus: _nextStatus(row),
      paymentStatusLabel: _paymentStatus(row),
      lines: [
        for (final line in (row['order_items'] as List? ?? const []))
          AdminOrderLine(
            sku: line['products']?['sku'] as String? ?? '',
            name: line['products']?['name'] as String? ?? 'Sản phẩm',
            variant: line['variant'] as String,
            quantity: (line['quantity'] as num).toInt(),
            unitPrice: (line['unit_price'] as num).toInt(),
          ),
      ],
    );
  }

  Future<void> updateRecipient(
    AdminOrderDetail detail, {
    required String name,
    required String phone,
  }) async {
    final id = detail.apiId;
    if (_disposed || id == null || !detail.canEditRecipient) {
      throw StateError('Chỉ có thể sửa người nhận khi đơn còn Chờ duyệt.');
    }
    await api.request(
      '/admin/erp/orders/${Uri.encodeComponent(id)}/recipient',
      method: 'PATCH',
      body: {
        'recipientName': name,
        'phone': phone,
        'expectedUpdatedAt': detail.updatedAt,
      },
    );
    if (!_disposed) notifyListeners();
  }

  static String? _paymentStatus(Map<String, dynamic> row) =>
      switch (row['payment_status']) {
        'confirmed' || 'paid' || 'vnpay_paid' => 'Đã xác nhận',
        'cod' => 'Thu khi nhận hàng',
        'pending' when row['payment_method'] == 'cod' => 'Thu khi nhận hàng',
        'pending' || 'verifying' || 'vnpay_pending' => 'Chờ xác nhận',
        'refunded' => 'Đã hoàn tiền',
        'vnpay_failed' => 'Thanh toán thất bại',
        _ => null,
      };

  @override
  Future<void> transition(
    String id,
    AdminOrderStatus expected,
    AdminOrderStatus next,
  ) async {
    await _transition(id, expected, next, api.token);
    if (!_disposed) notifyListeners();
  }

  Future<({int updated, List<String> unconfirmed})> transitionSelection(
    List<AdminOrderSummary> orders,
    AdminOrderStatus next,
  ) async {
    final token = api.token;
    final unconfirmed = <String>[];
    var updated = 0;
    for (final order in orders) {
      try {
        await _transition(order.id, order.status, next, token);
        updated++;
      } catch (_) {
        unconfirmed.add(order.displayCode);
      }
    }
    if (!_disposed && token == api.token) notifyListeners();
    return (updated: updated, unconfirmed: unconfirmed);
  }

  Future<void> _transition(
    String id,
    AdminOrderStatus expected,
    AdminOrderStatus next,
    String? token,
  ) async {
    if (_disposed || token == null || token != api.token) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }
    final row = await _find(id);
    if (_disposed || token != api.token) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }
    if (row == null ||
        _status(row['status']) != expected ||
        _nextStatus(row) != next) {
      throw StateError('Đơn hàng đã thay đổi hoặc chưa thể xử lý.');
    }
    final serverId = Uri.encodeComponent(row['id'] as String);
    await api.request(
      '/admin/erp/orders/$serverId/status',
      method: 'PATCH',
      body: {'status': next.name, 'expectedStatus': row['status']},
    );
  }

  static AdminOrderSummary _summary(Map<String, dynamic> row) =>
      AdminOrderSummary(
        id: row['order_code'] as String,
        publicCode: row['display_code'] as String?,
        customerName: row['recipient_name'] as String? ?? '',
        phone: row['phone'] as String? ?? '',
        placedAt: DateTime.tryParse(row['created_at'] as String? ?? '')
            ?.toLocal(),
        total: (row['total_amount'] as num).toInt(),
        payment: row['payment_method'] == 'cod'
            ? AdminOrderPayment.cod
            : AdminOrderPayment.bankTransfer,
        status: _status(row['status']),
        note: row['note'] as String?,
        nextStatus: _nextStatus(row),
        paymentStatusLabel: _paymentStatus(row),
      );

  static AdminOrderStatus _status(Object? value) => switch (value) {
    'pending' || 'confirmed' => AdminOrderStatus.pending,
    'processing' => AdminOrderStatus.processing,
    'shipping' => AdminOrderStatus.shipping,
    'delivered' || 'completed' => AdminOrderStatus.delivered,
    'cancelled' => AdminOrderStatus.cancelled,
    _ => throw const FormatException('Trạng thái đơn hàng không hợp lệ.'),
  };

  static AdminOrderStatus? _nextStatus(Map<String, dynamic> row) {
    if (row['payment_method'] != 'cod' &&
        row['payment_status'] != 'confirmed') {
      return null;
    }
    return switch (row['status']) {
      'pending' || 'confirmed' => AdminOrderStatus.processing,
      'processing' => AdminOrderStatus.shipping,
      'shipping' => AdminOrderStatus.delivered,
      _ => null,
    };
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
