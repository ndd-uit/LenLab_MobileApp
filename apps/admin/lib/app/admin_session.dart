import 'package:flutter/foundation.dart';

import '../data/admin_api.dart';
import '../features/auth/data/admin_auth_source.dart';
import '../features/products/data/admin_products_source.dart';
import '../features/products/data/api_admin_products_source.dart';
import '../features/orders/data/admin_orders_source.dart';
import '../features/coupons/data/admin_voucher_source.dart';
import '../features/coupons/data/api_admin_voucher_source.dart';
import '../features/customers/data/api_admin_customers_source.dart';
import '../features/dashboard/data/api_dashboard_source.dart';
import '../features/reviews/data/api_admin_reviews_source.dart';

typedef AdminSessionTokenStorage = ({
  String? Function(String apiUrl) read,
  void Function(String apiUrl, String? token) write,
});

class AdminSession extends ChangeNotifier {
  AdminSession({required this.source, this.api, this.tokenStorage}) {
    api?.addListener(_onApiSessionChanged);
  }
  final AdminAuthSource source;
  final AdminApi? api;
  final AdminSessionTokenStorage? tokenStorage;
  final products = MockAdminProductsSource();
  late final _apiProducts = api == null ? null : ApiAdminProductsSource(api!);
  AdminProductsSource get productsSource => _apiProducts ?? products;
  late final apiCustomers = api == null ? null : ApiAdminCustomersSource(api!);
  late final apiDashboard = api == null
      ? null
      : ApiDashboardSource(api!, productsSource);
  late final apiReviews = api == null ? null : ApiAdminReviewsSource(api!);
  final orders = MockAdminOrdersSource();
  final vouchers = MockAdminVoucherSource();
  late final _apiVouchers = api == null ? null : ApiAdminVoucherSource(api!);
  AdminVoucherSource get voucherSource => _apiVouchers ?? vouchers;
  int get generation => _generation;
  AdminUser? _user;
  AdminUser? get user => _user;
  bool get signedIn => _user != null;
  bool _busy = false;
  bool get busy => _busy;
  bool _restoring = false;
  bool get restoring => _restoring;
  bool _expired = false;
  bool get expired => _expired;
  int _generation = 0;
  bool _disposed = false;

  Future<void> restore() async {
    final backend = api;
    final storage = tokenStorage;
    if (_disposed || _busy || signedIn || backend == null || storage == null) {
      return;
    }
    final token = storage.read(backend.baseUrl);
    if (token == null || token.isEmpty) return;
    final generation = ++_generation;
    _busy = _restoring = true;
    notifyListeners();
    try {
      final account = await backend.restoreAccount(token);
      if (_disposed || generation != _generation) return;
      if (account == null) {
        storage.write(backend.baseUrl, null);
        _expired = true;
        return;
      }
      _setUser(
        AdminUser(
          id: account.id,
          name: account.name,
          email: account.email,
          accessToken: token,
        ),
      );
    } catch (_) {
      // A temporary backend failure should not discard a saved token.
    } finally {
      if (!_disposed && generation == _generation) {
        _busy = _restoring = false;
        notifyListeners();
      }
    }
  }

  void _setUser(AdminUser user) {
    _user = user;
    _expired = false;
    final backend = api;
    if (user.accessToken case final String token when backend != null) {
      backend.setSession(token, user.id, user.name);
      tokenStorage?.write(backend.baseUrl, token);
    }
  }

  Future<void> signIn(String email, String password) async {
    if (_busy) return;
    final generation = ++_generation;
    _busy = true;
    notifyListeners();
    try {
      final user = await source.signIn(email, password);
      if (!_disposed && generation == _generation) {
        products.reset();
        orders.reset();
        vouchers.reset();
        _setUser(user);
      }
    } finally {
      if (!_disposed && generation == _generation) {
        _busy = false;
        notifyListeners();
      }
    }
  }

  void _onApiSessionChanged() {
    if (signedIn && api?.token == null) _clearSession(expired: true);
  }

  void signOut() => _clearSession();

  void _clearSession({bool expired = false}) {
    _generation++;
    _user = null;
    _expired = expired;
    _busy = _restoring = false;
    if (api case final AdminApi backend) {
      tokenStorage?.write(backend.baseUrl, null);
      if (backend.token != null) backend.logout();
    }
    products.reset();
    orders.reset();
    vouchers.reset();
    _apiVouchers?.reset();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    api?.removeListener(_onApiSessionChanged);
    api?.logout();
    _apiProducts?.dispose();
    _apiVouchers?.dispose();
    products.dispose();
    orders.dispose();
    vouchers.dispose();
    super.dispose();
  }
}
