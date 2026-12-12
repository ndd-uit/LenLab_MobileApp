import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:lenlab_shared/lenlab_shared.dart';

import 'profile_source.dart';
import 'profile_editor_source.dart';
import '../../../shared/data/customer_api.dart';

class ApiProfileSource implements ProfileEditorSource {
  ApiProfileSource(this.store);
  final LenlabStore store;
  static const base = String.fromEnvironment(
    'LENLAB_API_URL',
    defaultValue: 'http://10.0.2.2:3000/api',
  );

  Future<Map<String, dynamic>> request({Map<String, dynamic>? update}) async {
    final actor = store.captureSession();
    final token = store.requireCustomer().accessToken;
    if (token == null || token.isEmpty)
      throw const RepositoryException('Vui lòng đăng nhập lại.');
    try {
      final uri = Uri.parse('$base/users/me');
      final headers = {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };
      final response = update == null
          ? await http
                .get(uri, headers: headers)
                .timeout(const Duration(seconds: 15))
          : await http
                .patch(uri, headers: headers, body: jsonEncode(update))
                .timeout(const Duration(seconds: 15));
      store.requireSession(actor);
      if (response.statusCode != 200)
        throw const RepositoryException('Không thể cập nhật hoặc tải hồ sơ.');
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map<String, dynamic>)
        throw const RepositoryException('Dữ liệu hồ sơ không hợp lệ.');
      final profile = store.profile;
      profile.name = data['name'] as String? ?? profile.name;
      profile.email = data['email'] as String? ?? profile.email;
      profile.phone = data['phone'] as String? ?? '';
      profile.avatar = data['avatar'] as String?;
      // The uploaded URL is authoritative across profile and navigation.
      profile.avatarBytes = null;
      store.changed();
      return data;
    } on TimeoutException {
      throw const RepositoryException('Kết nối quá thời gian.');
    } on http.ClientException {
      throw const RepositoryException('Không kết nối được backend.');
    } on FormatException {
      throw const RepositoryException('Dữ liệu hồ sơ không hợp lệ.');
    }
  }

  Future<ProfileSummary> summary() async {
    final data = await request();
    return ProfileSummary(
      name: data['name'] as String? ?? '',
      email: data['email'] as String? ?? '',
      avatar: data['avatar'] as String?,
    );
  }

  @override
  Future<ProfileDraft> load() async {
    final data = await request();
    final date = DateTime.tryParse(data['birthday'] as String? ?? '');
    final birthday = date == null
        ? ''
        : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year.toString().padLeft(4, '0')}';
    return ProfileDraft(
      name: data['name'] as String? ?? '',
      phone: data['phone'] as String? ?? '',
      email: data['email'] as String? ?? '',
      gender: data['gender'] as String? ?? '',
      birthday: birthday,
      avatar: data['avatar'] as String?,
    );
  }

  @override
  Future<void> save({
    required String name,
    required String phone,
    required String gender,
    required String birthday,
    Uint8List? avatarBytes,
  }) async {
    final phoneError = profilePhoneError(phone);
    if (phoneError != null) throw RepositoryException(phoneError);
    final avatar = avatarBytes == null
        ? null
        : await CustomerApi(store).upload(
            avatarBytes,
            'avatar',
            mime: avatarBytes[0] == 137 ? 'image/png' : 'image/jpeg',
          );
    final date = birthday.trim().isEmpty ? null : parseBirthday(birthday);
    if (birthday.trim().isNotEmpty && date == null)
      throw const RepositoryException('Ngày sinh chưa hợp lệ.');
    await request(
      update: {
        'name': name.trim(),
        'phone': normalizedProfilePhone(phone),
        'gender': gender,
        if (avatar != null) 'avatar': avatar,
        'birthday': date == null
            ? null
            : '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
      },
    );
  }
}

class ApiProfileSummarySource implements ProfileSource {
  ApiProfileSummarySource(this.store);
  final LenlabStore store;
  @override
  Future<ProfileSummary> load() => ApiProfileSource(store).summary();
}
