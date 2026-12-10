import 'package:flutter/material.dart';

class AdminCustomerDetailOrigin {
  const AdminCustomerDetailOrigin({this.fromList = true});
  final bool fromList;
}

Future<void> openAdminCustomerDetail(BuildContext context, String id) =>
    Navigator.of(context).pushNamed<void>(
      Uri(path: '/customers/detail', queryParameters: {'id': id}).toString(),
      arguments: AdminCustomerDetailOrigin(
        fromList:
            Uri.tryParse(ModalRoute.of(context)?.settings.name ?? '')?.path ==
            '/customers',
      ),
    );

void backToAdminCustomers(BuildContext context) {
  final navigator = Navigator.of(context);
  if (ModalRoute.of(context)?.settings.arguments
      case AdminCustomerDetailOrigin(fromList: true) when navigator.canPop()) {
    navigator.pop();
  } else {
    navigator.pushReplacementNamed('/customers');
  }
}
