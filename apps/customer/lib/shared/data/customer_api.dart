import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:lenlab_shared/lenlab_shared.dart';

/// Shared transport for customer features. Rejects responses from an old session.
class CustomerApi {
  CustomerApi(
    this.store, {
    http.Client? client,
    this.baseUrl = const String.fromEnvironment(
      'LENLAB_API_URL',
      defaultValue: 'http://10.0.2.2:3000/api',
    ),
  }) : client = client ?? _sharedClient;
  static final _sharedClient = http.Client();
  final LenlabStore store;
  final http.Client client;
  final String baseUrl;
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
  }) async {
    final actor = store.captureSession();
    final token = authenticated ? store.requireCustomer().accessToken : null;
    if (authenticated && (token == null || token.isEmpty))
      throw const RepositoryException('Vui lòng đăng nhập lại.');
    try {
      final req = http.Request(method, Uri.parse('$baseUrl$path'));
      req.headers.addAll({
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      });
      if (body != null) req.body = jsonEncode(body);
      final response = await http.Response.fromStream(
        await client.send(req).timeout(
          method == 'GET' ? apiStartupTimeout : const Duration(seconds: 30),
        ),
      ).timeout(const Duration(seconds: 30));
      if (authenticated) {
        store.requireSession(actor);
      } else if (!store.isCurrentSession(actor)) {
        throw const RepositoryException(
          'Phiên đăng nhập đã thay đổi. Vui lòng mở lại thao tác.',
        );
      }
      final result = response.body.isEmpty
          ? null
          : jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final nested = result is Map ? result['error'] : null;
        final message = result is Map
            ? (nested is Map ? nested['message'] : null) ?? result['message']
            : null;
        throw RepositoryException(
          message is String
              ? message
              : message is List
              ? message.join('\n')
              : 'Không thực hiện được yêu cầu (${response.statusCode}).',
        );
      }
      return result;
    } on TimeoutException {
      throw const RepositoryException(
        'Kết nối quá thời gian. Vui lòng thử lại.',
      );
    } on http.ClientException {
      throw const RepositoryException('Không kết nối được backend.');
    } on FormatException {
      throw const RepositoryException('Dữ liệu máy chủ không hợp lệ.');
    }
  }

  Future<String> upload(
    Uint8List bytes,
    String purpose, {
    String mime = 'image/jpeg',
    String name = 'image.jpg',
  }) async {
    final result = await request(
      '/media',
      method: 'POST',
      body: {
        'purpose': purpose,
        'mime': mime,
        'name': name,
        'data': base64Encode(bytes),
      },
    );
    return result['url'] as String;
  }
}
