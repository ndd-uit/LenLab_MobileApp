import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:file_selector/file_selector.dart';

class AdminApi extends ChangeNotifier {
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
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
  }) async {
    final captured = token;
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
        await client.send(req).timeout(const Duration(seconds: 40)),
      ).timeout(const Duration(seconds: 40));
      if (authenticated && captured != token)
        throw Exception('Phiên đăng nhập đã thay đổi.');
      final data = response.body.isEmpty
          ? null
          : jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = data is Map ? data['message'] : null;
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

  Future<void> login(String email, String password) async {
    final result = await request(
      '/auth/login',
      method: 'POST',
      authenticated: false,
      body: {'email': email.trim(), 'password': password},
    );
    final user = result['user'];
    if (user['role'] != 'admin')
      throw Exception('Tài khoản này không có quyền quản trị.');
    token = result['accessToken'] as String;
    userId = user['id'] as String;
    name = user['fullName'] as String? ?? 'Quản trị viên';
    notifyListeners();
  }

  void logout() {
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

  Future<String?> pickAndUpload({required bool digital}) async {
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
    final max = digital ? 50 * 1024 * 1024 : 5 * 1024 * 1024;
    if (bytes.isEmpty || bytes.length > max)
      throw Exception(digital ? 'Tệp tối đa 50 MB.' : 'Ảnh tối đa 5 MB.');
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
        'purpose': digital ? 'digital' : 'catalog',
        'mime': mime,
        'name': file.name,
        'data': base64Encode(bytes),
      },
    );
    return data['url'] as String;
  }

  @override
  void dispose() {
    client.close();
    super.dispose();
  }
}
