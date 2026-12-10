import 'package:flutter/material.dart';

class AdminOrderDetailOrigin {
  const AdminOrderDetailOrigin({this.fromList = true});
  final bool fromList;
}

Future<void> openAdminOrderDetail(BuildContext context, String id) =>
    Navigator.of(context).pushNamed<void>(
      Uri(path: '/orders/detail', queryParameters: {'id': id}).toString(),
      arguments: AdminOrderDetailOrigin(
        fromList:
            Uri.tryParse(ModalRoute.of(context)?.settings.name ?? '')?.path ==
            '/orders',
      ),
    );

void backToAdminOrders(BuildContext context) {
  final navigator = Navigator.of(context);
  if (ModalRoute.of(context)?.settings.arguments
      case AdminOrderDetailOrigin(fromList: true) when navigator.canPop()) {
    navigator.pop();
  } else {
    navigator.pushReplacementNamed('/orders');
  }
}
