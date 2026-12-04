import 'package:flutter/material.dart';

import 'app.dart';
import 'data/admin_api.dart';

void main() => runApp(
  AdminApp(api: const bool.fromEnvironment('LENLAB_API') ? AdminApi() : null),
);
