import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'app/admin_access_page.dart';
import 'app/admin_scope.dart';
import 'app/admin_session.dart';
import 'data/admin_api.dart';
import 'data/admin_session_token_stub.dart'
    if (dart.library.js_interop) 'data/admin_session_token_web.dart';
import 'features/auth/data/admin_auth_source.dart';
import 'features/orders/data/admin_orders_source.dart';
import 'features/orders/data/api_admin_orders_source.dart';
import 'features/customers/data/admin_customers_source.dart';
import 'shared/layout/admin_styles.dart';
import 'features/conversations/data/admin_conversations_source.dart';
import 'features/conversations/data/api_admin_conversations_source.dart';
import 'app/admin_destination.dart';
import 'features/coupons/data/admin_percentage_coupon_source.dart';
import 'features/coupons/data/admin_fixed_coupon_source.dart';

class AdminApp extends StatefulWidget {
  const AdminApp({
    super.key,
    this.initialRoute,
    this.session,
    this.api,
    this.ordersSource,
    this.customersSource,
    this.conversationsSource,
    this.percentageCouponSource,
    this.fixedCouponSource,
  });
  final AdminOrdersSource? ordersSource;
  final AdminCustomersSource? customersSource;
  final AdminConversationsSource? conversationsSource;
  final AdminPercentageCouponSource? percentageCouponSource;
  final AdminFixedCouponSource? fixedCouponSource;
  final String? initialRoute;
  final AdminSession? session;
  final AdminApi? api;
  @override
  State<AdminApp> createState() => _AdminAppState();
}

class _AdminAppState extends State<AdminApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final _apiOrders = widget.api == null
      ? null
      : ApiAdminOrdersSource(widget.api!);
  late final ordersSource = widget.ordersSource ?? _apiOrders ?? session.orders;
  late final customersSource =
      widget.customersSource ??
      session.apiCustomers ??
      MockAdminCustomersSource();
  late final session =
      widget.session ??
      AdminSession(
        source: switch (widget.api) {
          final AdminApi api => ApiAdminAuthSource(api),
          null => MockAdminAuthSource(),
        },
        api: widget.api,
        tokenStorage: (
          read: readAdminSessionToken,
          write: writeAdminSessionToken,
        ),
      );
  late final conversationsSource =
      widget.conversationsSource ??
      switch (session.api) {
        final AdminApi api => ApiAdminConversationsSource(api),
        null => MockAdminConversationsSource(),
      };
  late final percentageCouponSource =
      widget.percentageCouponSource ?? MockAdminPercentageCouponSource();
  late final fixedCouponSource =
      widget.fixedCouponSource ?? MockAdminFixedCouponSource();

  @override
  void initState() {
    super.initState();
    session.addListener(_closeExpiredDialogs);
    unawaited(session.restore());
  }

  void _closeExpiredDialogs() {
    if (!session.expired) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && session.expired) {
        _navigator.currentState?.popUntil((route) => route is! PopupRoute);
      }
    });
  }

  @override
  void dispose() {
    session.removeListener(_closeExpiredDialogs);
    _apiOrders?.dispose();
    if (widget.session == null) session.dispose();
    widget.api?.dispose();
    super.dispose();
  }

  static const _legacyScenarioPath = '/conversations/chatbot';

  bool _isMockSettingsRoute(String? name) =>
      session.api != null &&
      name != null &&
      Uri.tryParse(name)?.path == AdminDestination.settings.path;

  Route<void> route(RouteSettings requested) {
    final settings = switch (requested.name) {
      _legacyScenarioPath => RouteSettings(
        name: AdminDestination.conversations.path,
        arguments: requested.arguments,
      ),
      final name when _isMockSettingsRoute(name) => const RouteSettings(
        name: '/',
      ),
      _ => requested,
    };
    return PageRouteBuilder<void>(
      settings: settings,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, animation, secondaryAnimation) => AdminAccessPage(
        path: settings.name ?? '/',
        ordersSource: ordersSource,
        customersSource: customersSource,
        conversationsSource: conversationsSource,
        percentageCouponSource: percentageCouponSource,
        fixedCouponSource: fixedCouponSource,
      ),
    );
  }

  String? get initialRoute {
    final requested =
        widget.initialRoute ??
        WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    return _isMockSettingsRoute(requested) ? '/' : widget.initialRoute;
  }

  bool get needsExplicitInitialRoutes =>
      const [
        '/vouchers/percentage',
        '/vouchers/fixed',
        _legacyScenarioPath,
      ].contains(
        widget.initialRoute ??
            WidgetsBinding.instance.platformDispatcher.defaultRouteName,
      );

  @override
  Widget build(BuildContext context) => AdminScope(
    session: session,
    child: MaterialApp(
      navigatorKey: _navigator,
      title: 'LENLAB Admin',
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('en'), Locale('vi')],
      debugShowCheckedModeBanner: false,
      theme: P2
          .theme(admin: true)
          .copyWith(scaffoldBackgroundColor: adminCanvas),
      initialRoute: initialRoute,
      // Skip intermediate paths for voucher links and the retired scenario URL.
      onGenerateInitialRoutes: needsExplicitInitialRoutes
          ? (name) => [
              route(const RouteSettings(name: '/')),
              route(RouteSettings(name: name)),
            ]
          : null,
      // Admin sections switch in place; do not animate the entire web shell.
      onGenerateRoute: route,
    ),
  );
}
