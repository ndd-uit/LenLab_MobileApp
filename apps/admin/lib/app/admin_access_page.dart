import 'package:flutter/material.dart';

import '../features/auth/presentation/admin_login_page.dart';
import '../shared/layout/admin_shell.dart';
import 'admin_scope.dart';
import 'admin_destination.dart';
import '../features/orders/data/admin_orders_source.dart';
import '../features/customers/data/admin_customers_source.dart';
import '../features/conversations/data/admin_conversations_source.dart';
import '../features/coupons/data/admin_percentage_coupon_source.dart';
import '../features/coupons/data/admin_fixed_coupon_source.dart';

class AdminAccessPage extends StatelessWidget {
  const AdminAccessPage({
    super.key,
    required this.path,
    this.ordersSource,
    this.customersSource,
    this.conversationsSource,
    this.percentageCouponSource,
    this.fixedCouponSource,
  });
  final AdminCustomersSource? customersSource;
  final AdminConversationsSource? conversationsSource;
  final AdminPercentageCouponSource? percentageCouponSource;
  final AdminFixedCouponSource? fixedCouponSource;
  final AdminOrdersSource? ordersSource;
  final String path;
  @override
  Widget build(BuildContext context) {
    final session = AdminScope.of(context);
    if (session.restoring) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(
            semanticsLabel: 'Đang khôi phục phiên đăng nhập',
          ),
        ),
      );
    }
    if (!session.signedIn) return const AdminLoginPage();
    final uri = Uri.tryParse(path);
    final detail = uri?.path == '/orders/detail';
    final customerDetail = uri?.path == '/customers/detail';
    return KeyedSubtree(
      key: ValueKey((session.user?.id, session.generation)),
      child: AdminShell(
        destination: detail
            ? AdminDestination.orders
            : customerDetail
            ? AdminDestination.customers
            : AdminDestination.fromPath(path == '/login' ? '/' : path),
        ordersSource: ordersSource,
        orderDetail: detail,
        orderId: uri?.queryParameters['id'],
        customersSource: customersSource,
        customerDetail: customerDetail,
        customerId: uri?.queryParameters['id'],
        conversationsSource: conversationsSource,
        percentageCouponSource: percentageCouponSource,
        fixedCouponSource: fixedCouponSource,
      ),
    );
  }
}
