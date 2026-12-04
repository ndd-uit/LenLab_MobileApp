import 'admin_customer.dart';

class AdminCustomerDetail {
  const AdminCustomerDetail({
    required this.customer,
    this.joinedAt,
    this.totalSpent,
    this.membership,
    this.defaultAddress,
    this.orders,
  });
  final AdminCustomer customer;
  final DateTime? joinedAt;
  final int? totalSpent;
  final String? membership, defaultAddress;
  final List<AdminCustomerOrder>? orders;
}

class AdminCustomerOrder {
  const AdminCustomerOrder(this.code, this.total, this.status);
  final String code, status;
  final int total;
}
