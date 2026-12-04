import '../../../data/admin_api.dart';
import 'admin_customer_detail.dart';
import 'admin_customers_source.dart';

class ApiAdminCustomersSource
    implements AdminCustomersSource, AdminCustomerStatusCommands {
  ApiAdminCustomersSource(this.api);
  final AdminApi api;

  @override
  Future<void> setStatus(String id, AdminCustomerStatus status) async {
    await api.request(
      '/admin/users/${Uri.encodeComponent(id)}/status',
      method: 'PATCH',
      body: {
        'status': status == AdminCustomerStatus.blocked ? 'inactive' : 'active',
      },
    );
  }

  @override
  Future<AdminCustomersResult> fetch(AdminCustomersQuery query) async {
    final params = Uri(
      queryParameters: {
        'page': '${query.page}',
        if (query.search.trim().isNotEmpty) 'q': query.search.trim(),
        if (query.role case final role?) 'role': role.name,
        if (query.status case final status?)
          'status': status == AdminCustomerStatus.blocked
              ? 'inactive'
              : 'active',
      },
    ).query;
    final response = await api.request('/admin/users?$params') as Map;
    return AdminCustomersResult(
      items: (response['data'] as List).cast<Map>().map(_customer).toList(),
      page: (response['page'] as num).toInt(),
      total: (response['total'] as num).toInt(),
    );
  }

  @override
  Future<AdminCustomerDetail?> detail(String id) async {
    final token = api.token;
    final target = Uri.encodeComponent(id);
    final row = await api.request('/admin/users/$target') as Map?;
    if (row == null) return null;
    if (row['id'] != id) {
      throw const FormatException('Dữ liệu không khớp người dùng.');
    }
    if (token != api.token) throw StateError('Phiên đăng nhập đã thay đổi.');
    final customer = _customer(row);
    final results = await Future.wait([
      api.request('/admin/users/$target/orders'),
      if (customer.role == AdminCustomerRole.customer)
        api.request('/admin/erp/customers/$target'),
    ]);
    final orders = (results.first as List).cast<Map>();
    String? defaultAddress;
    if (results.length > 1) {
      final profile = results[1] as Map;
      if (profile['id'] != id) {
        throw const FormatException('Dữ liệu địa chỉ không khớp người dùng.');
      }
      final address = (profile['addresses'] as List)
          .whereType<Map>()
          .where((row) => row['is_default'] == true)
          .firstOrNull;
      if (address != null) {
        final parts =
            [
                  address['address_detail'],
                  address['ward'],
                  address['district'],
                  address['province'],
                ]
                .whereType<String>()
                .map((value) => value.trim())
                .where((value) => value.isNotEmpty)
                .toSet();
        if (parts.isNotEmpty) defaultAddress = parts.join(', ');
      }
    }
    return AdminCustomerDetail(
      customer: customer,
      joinedAt: DateTime.tryParse(row['created_at'] as String? ?? '')
          ?.toLocal(),
      defaultAddress: defaultAddress,
      totalSpent: orders
          .where(_countsAsSpending)
          .fold<int>(
            0,
            (total, order) => total + (order['total_amount'] as num).toInt(),
          ),
      orders: List.unmodifiable(
        orders.map(
          (order) => AdminCustomerOrder(
            (order['display_code'] ?? order['order_code']) as String,
            (order['total_amount'] as num).toInt(),
            switch (order['status']) {
              'pending' => 'Chờ duyệt',
              'confirmed' || 'processing' => 'Đang xử lý',
              'shipping' => 'Đang giao',
              'delivered' || 'completed' => 'Đã giao',
              'cancelled' => 'Đã hủy',
              _ => 'Chưa rõ trạng thái',
            },
          ),
        ),
      ),
    );
  }

  // Uses the same paid / delivered COD criteria as dashboard revenue.
  bool _countsAsSpending(Map order) =>
      order['status'] != 'cancelled' &&
      (const {
            'paid',
            'confirmed',
            'vnpay_paid',
          }.contains(order['payment_status']) ||
          (order['payment_method'] == 'cod' &&
              const {'delivered', 'completed'}.contains(order['status'])));

  AdminCustomer _customer(Map row) {
    final name = row['full_name'] as String;
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty);
    final role = switch (row['role']) {
      'admin' => AdminCustomerRole.admin,
      'staff' => AdminCustomerRole.staff,
      'customer' => AdminCustomerRole.customer,
      _ => throw const FormatException('Vai trò người dùng không hợp lệ.'),
    };
    final orders = row['orders'];
    final orderSummary = orders is List
        ? orders.whereType<Map>().firstOrNull
        : null;
    final status = switch (row['status']) {
      'active' => AdminCustomerStatus.active,
      'inactive' => AdminCustomerStatus.blocked,
      _ => throw const FormatException('Trạng thái người dùng không hợp lệ.'),
    };
    return AdminCustomer(
      id: row['id'] as String,
      name: name,
      email: row['email'] as String? ?? 'Chưa có email',
      phone: row['phone'] as String? ?? 'Chưa có SĐT',
      role: role,
      status: status,
      initials: words
          .take(2)
          .map((part) => String.fromCharCode(part.runes.first))
          .join()
          .toUpperCase(),
      orderCount: ((row['order_count'] ?? orderSummary?['count']) as num?)
          ?.toInt(),
    );
  }
}
