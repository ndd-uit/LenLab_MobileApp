import 'package:flutter/material.dart';

import 'app.dart';
import 'live_admin_app.dart';

void main() => runApp(
  const bool.fromEnvironment('LENLAB_DEMO') ? AdminApp() : const LiveAdminApp(),
);
