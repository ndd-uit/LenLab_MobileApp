import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'app/customer_app.dart';
import 'features/auth/data/api_customer_auth_source.dart';
import 'features/catalog/data/api_lenlab_repository.dart';
import 'features/profile/data/avatar_picker_source.dart';
import 'features/vouchers/data/voucher_demo_environment.dart';

/// Normal startup for the current mock MVP. No auto-login or coupon assignment.
CustomerApp createCustomerApp() =>
    CustomerApp(voucherServices: VoucherDemoEnvironment().services);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  galleryAvatarPicker.startRecovery();
  final store = LenlabStore(
    repository: ApiLenlabRepository(),
    authSource: ApiCustomerAuthSource(),
  );
  runApp(
    FutureBuilder<void>(
      future: store.restoreSession(),
      builder: (_, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          return CustomerApp(store: store);
        }
        return const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            backgroundColor: Color(0xFFF7F1E9),
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Color(0xFF714B39)),
                  SizedBox(height: 20),
                  Text('Đang kết nối với LENLAB…'),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
