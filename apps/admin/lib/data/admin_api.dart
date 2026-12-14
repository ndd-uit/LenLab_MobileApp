import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:file_selector/file_selector.dart';

class AdminApi extends ChangeNotifier {
  // Allow the backend to wake up during login or session restoration.
  static const _startupTimeout = Duration(seconds: 75);

  AdminApi({
    http.Client? client,
    this.baseUrl = const String.fromEnvironment(
      'LENLAB_API_URL',
      defaultValue: 'http://localhost:3000/api',
    ),
  }) : client = client ?? http.Client();
  final http.Client client;
  final String baseUrl;
  String? token, userId;
  String name = '';
  int _sessionRevision = 0;
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
  }) async {
    final timeout = path.startsWith('/admin/manage/excel/')
        ? const Duration(minutes: 3)
        : path == '/auth/login'
        ? _startupTimeout
        : const Duration(seconds: 40);
    final captured = token;
    final revision = _sessionRevision;
    if (authenticated && captured == null)
      throw Exception('Vui lòng đăng nhập quản trị.');
    try {
      final req = http.Request(method, Uri.parse('$baseUrl$path'))
        ..headers.addAll({
          'Content-Type': 'application/json',
          if (authenticated) 'Authorization': 'Bearer $captured',
        });
      if (body != null) req.body = jsonEncode(body);
      final response = await http.Response.fromStream(
        await client.send(req).timeout(timeout),
      ).timeout(timeout);
      if (authenticated) {
        if (captured != token || revision != _sessionRevision) {
          throw Exception('Phiên đăng nhập đã thay đổi.');
        }
        if (response.statusCode == 401) {
          logout();
          throw Exception(
            'Phiên quản trị hết hiệu lực. Vui lòng đăng nhập lại.',
          );
        }
      }
      final data = response.body.isEmpty
          ? null
          : jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = data is Map ? data['error'] : null;
        final message = data is Map
            ? data['message'] ?? (error is Map ? error['message'] : null)
            : null;
        throw Exception(
          message is List
              ? message.join('\n')
              : message is String
              ? message
              : 'Không thực hiện được yêu cầu (${response.statusCode}).',
        );
      }
      return data;
    } on TimeoutException {
      throw Exception(
        'Kết nối quá thời gian. Hãy tải lại để kiểm tra kết quả.',
      );
    } on http.ClientException {
      throw Exception('Không kết nối được backend.');
    } on FormatException {
      throw Exception('Dữ liệu backend không hợp lệ.');
    }
  }

  Future<({String token, String id, String name})> authenticate(
    String email,
    String password,
  ) async {
    final result = await request(
      '/auth/login',
      method: 'POST',
      authenticated: false,
      body: {'email': email.trim(), 'password': password},
    );
    final user = result is Map ? result['user'] : null;
    if (user is! Map || user['role'] != 'admin') {
      throw Exception('Tài khoản này không có quyền quản trị.');
    }
    final accessToken = result['accessToken'];
    final id = user['id'];
    final fullName = user['fullName'];
    if (accessToken is! String ||
        accessToken.isEmpty ||
        id is! String ||
        id.isEmpty) {
      throw Exception('Dữ liệu đăng nhập không hợp lệ.');
    }
    return (
      token: accessToken,
      id: id,
      name: fullName is String ? fullName : 'Quản trị viên',
    );
  }

  Future<void> login(String email, String password) async {
    final account = await authenticate(email, password);
    setSession(account.token, account.id, account.name);
  }

  Future<({String id, String name, String email})?> restoreAccount(
    String accessToken,
  ) async {
    final response = await client
        .get(
          Uri.parse('$baseUrl/users/me'),
          headers: {'Authorization': 'Bearer $accessToken'},
        )
        .timeout(_startupTimeout);
    if ([401, 403, 404].contains(response.statusCode)) return null;
    if (response.statusCode != 200) {
      throw Exception('Không thể kiểm tra phiên đăng nhập.');
    }
    final user = jsonDecode(utf8.decode(response.bodyBytes));
    if (user is! Map || user['role'] != 'admin') return null;
    final id = user['id'];
    if (id is! String || id.isEmpty) return null;
    return (
      id: id,
      name: user['name'] as String? ?? 'Quản trị viên',
      email: user['email'] as String? ?? '',
    );
  }

  void setSession(String accessToken, String id, String fullName) {
    _sessionRevision++;
    token = accessToken;
    userId = id;
    name = fullName;
    notifyListeners();
  }

  void logout() {
    _sessionRevision++;
    token = null;
    userId = null;
    name = '';
    notifyListeners();
  }

  Future<List<dynamic>> all(String resource) async {
    final rows = <dynamic>[];
    var page = 1;
    while (true) {
      final result = await request('/admin/manage/$resource?page=$page');
      rows.addAll(result['data'] as List);
      if (rows.length >= (result['total'] as num) ||
          (result['data'] as List).isEmpty)
        break;
      page++;
    }
    return rows;
  }

  Future<String?> pickAndUpload({
    required bool digital,
    bool banner = false,
    ValueChanged<Uint8List>? onFileReady,
  }) async {
    final captured = token;
    if (captured == null) throw Exception('Vui lòng đăng nhập quản trị.');
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          label: digital ? 'Tài liệu PDF hoặc video' : 'Ảnh',
          extensions: digital ? ['pdf', 'mp4'] : ['jpg', 'jpeg', 'png', 'webp'],
        ),
      ],
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (captured != token) throw Exception('Phiên đăng nhập đã thay đổi.');
    final max = digital ? 50 * 1024 * 1024 : 5 * 1024 * 1024;
    if (bytes.isEmpty || bytes.length > max)
      throw Exception(digital ? 'Tệp tối đa 50 MB.' : 'Ảnh tối đa 5 MB.');
    onFileReady?.call(bytes);
    final extension = file.name.split('.').last.toLowerCase();
    final mime = switch (extension) {
      'pdf' => 'application/pdf',
      'mp4' => 'video/mp4',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    final data = await request(
      '/media',
      method: 'POST',
      body: {
        'purpose': digital ? 'digital' : (banner ? 'banner' : 'catalog'),
        'mime': mime,
        'name': file.name,
        'data': base64Encode(bytes),
      },
    );
    return data['url'] as String;
  }

  bool acceptsImageUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty)
      return false;
    if (uri.scheme == 'https') return true;
    const loopback = {'127.0.0.1', 'localhost'};
    return uri.scheme == 'http' &&
        loopback.contains(Uri.tryParse(baseUrl)?.host) &&
        loopback.contains(uri.host) &&
        uri.path.startsWith('/storage/v1/object/public/lenlab-images/');
  }

  @override
  void dispose() {
    client.close();
    super.dispose();
  }
}
