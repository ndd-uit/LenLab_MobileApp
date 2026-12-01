import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'app/customer_app.dart';
import 'features/auth/data/api_customer_auth_source.dart';
import 'features/catalog/data/api_lenlab_repository.dart';
import 'features/profile/data/avatar_picker_source.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  galleryAvatarPicker.startRecovery();
  final store = LenlabStore(repository: ApiLenlabRepository(), authSource: ApiCustomerAuthSource());
  await store.restoreSession();
  runApp(CustomerApp(store: store));
}
