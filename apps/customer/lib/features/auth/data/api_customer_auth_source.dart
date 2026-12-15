import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class ApiCustomerAuthSource
    implements
        CustomerAuthSource,
        PersistentCustomerAuthSource,
        GoogleCustomerAuthSource {
  ApiCustomerAuthSource({
    http.Client? client,
    String? baseUrl,
    FlutterSecureStorage? storage,
  }) : _client = client ?? http.Client(),
       _storage = storage ?? const FlutterSecureStorage(),
       _baseUrl =
           baseUrl ??
           const String.fromEnvironment(
             'LENLAB_API_URL',
             defaultValue: 'http://10.0.2.2:3000/api',
           );

  final http.Client _client;
  final String _baseUrl;
  final FlutterSecureStorage _storage;
  Future<void> _writes = Future.value();
  static const _tokenKey = 'lenlab_access_token';
  Future<bool> recoveryEnabled() async {
    try {
      final response = await _client
          .get(Uri.parse('$_baseUrl/auth/capabilities'))
          .timeout(apiStartupTimeout);
      if (response.statusCode != 200) return false;
      final data = jsonDecode(response.body);
      return data is Map && data['passwordRecovery'] == true;
    } on Exception {
      return false;
    }
  }

  static Future<void>? _googleInit;

  @override
  Future<CustomerIdentity> signInWithGoogle() async {
    const clientId = String.fromEnvironment(
      'GOOGLE_WEB_CLIENT_ID',
      defaultValue: '483353839487-qlunc29uah801labr0kf2l9f34qjsh9s.apps.googleusercontent.com',
    );
    if (clientId.isEmpty)
      throw const RepositoryException(
        'Chưa cấu hình Google Client ID cho ứng dụng.',
      );
    try {
      final initialization = _googleInit ??= GoogleSignIn.instance.initialize(
        serverClientId: clientId,
      );
      try {
        await initialization;
      } catch (_) {
        if (identical(_googleInit, initialization)) _googleInit = null;
        rethrow;
      }
      final user = await GoogleSignIn.instance.authenticate();
      final token = user.authentication.idToken;
      if (token == null || token.isEmpty)
        throw const RepositoryException('Google không trả về ID token.');
      return await _authenticate('google', {'token': token});
    } on GoogleSignInException catch (e) {
      // Preserve the native failure reason for QA without logging credentials.
      final detail = (e.description ?? 'No native description').replaceAll(
        RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'),
        '[email]',
      );
      debugPrint(
        'LENLAB_GOOGLE_AUTH ${e.code.name}: ${detail.length > 500 ? detail.substring(0, 500) : detail}',
      );
      if (e.code == GoogleSignInExceptionCode.canceled)
        throw const RepositoryException('Đã hủy đăng nhập Google.');
      throw const RepositoryException(
        'Hiện chưa thể đăng nhập bằng Google. Bạn có thể thử lại hoặc đăng nhập bằng email và mật khẩu.',
      );
    }
  }

  Future<void> _queue(Future<void> Function() action) {
    final next = _writes.catchError((Object _) {}).then((_) => action());
    _writes = next;
    return next;
  }

  @override
  Future<void> saveSession(CustomerIdentity identity) => _queue(() async {
    final token = identity.accessToken;
    if (token == null || token.isEmpty)
      throw const RepositoryException('Phiên đăng nhập không hợp lệ.');
    await _storage.write(key: _tokenKey, value: token);
  });

  @override
  Future<void> clearSession() => _queue(() => _storage.delete(key: _tokenKey));

  @override
  Future<CustomerIdentity?> restore() async {
    await _writes;
    final token = await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) return null;
    final response = await _client
        .get(
          Uri.parse('$_baseUrl/users/me'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(apiStartupTimeout);
    if (response.statusCode == 401 || response.statusCode == 403) {
      await clearSession();
      return null;
    }
    if (response.statusCode != 200)
      throw const RepositoryException('Không thể khôi phục phiên.');
    final user = jsonDecode(utf8.decode(response.bodyBytes));
    if (user is! Map ||
        user['id'] is! String ||
        user['name'] is! String ||
        user['role'] != 'customer') {
      await clearSession();
      return null;
    }
    return CustomerIdentity(
      id: user['id'] as String,
      name: user['name'] as String,
      email: user['email'] as String? ?? '',
      phone: user['phone'] as String? ?? '',
      hasPassword: user['hasPassword'] != false,
      accessToken: token,
    );
  }

  @override
  Future<CustomerIdentity> signIn({
    required String identity,
    required String password,
  }) =>
      _authenticate('login', {'email': identity.trim(), 'password': password});

  @override
  Future<CustomerIdentity> register({
    required String name,
    required String identity,
    required String password,
  }) {
    if (!identity.contains('@')) {
      throw const RepositoryException('Đăng ký cần dùng địa chỉ email.');
    }
    return _authenticate('register', {
      'fullName': name.trim(),
      'email': identity.trim(),
      'password': password,
    });
  }

  Future<CustomerIdentity> _authenticate(
    String endpoint,
    Map<String, String> body,
  ) async {
    try {
      final response = await _client
          .post(
            Uri.parse('$_baseUrl/auth/$endpoint'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(apiStartupTimeout);
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = decoded is Map ? decoded['error'] : null;
        final message = error is Map ? error['message'] : null;
        throw RepositoryException(
          message is String
              ? message
              : message is List && message.isNotEmpty
              ? message.first.toString()
              : 'Không thể xác thực. Vui lòng thử lại.',
        );
      }
      final user = decoded is Map ? decoded['user'] : null;
      final token = decoded is Map ? decoded['accessToken'] : null;
      if (user is! Map ||
          user['id'] is! String ||
          user['fullName'] is! String ||
          user['role'] != 'customer' ||
          token is! String ||
          token.isEmpty) {
        throw const RepositoryException(
          'Tài khoản không hợp lệ cho ứng dụng khách hàng.',
        );
      }
      return CustomerIdentity(
        id: user['id'] as String,
        name: user['fullName'] as String,
        email: user['email'] as String? ?? '',
        phone: user['phone'] as String? ?? '',
        hasPassword: user['hasPassword'] as bool? ?? (endpoint != 'google'),
        accessToken: token,
      );
    } on RepositoryException {
      rethrow;
    } on TimeoutException {
      throw const RepositoryException(
        'Kết nối quá thời gian. Kiểm tra backend và thử lại.',
      );
    } on FormatException {
      throw const RepositoryException('Phản hồi từ backend không hợp lệ.');
    } on http.ClientException {
      throw const RepositoryException(
        'Không kết nối được backend. Kiểm tra server đã chạy.',
      );
    }
  }
}
