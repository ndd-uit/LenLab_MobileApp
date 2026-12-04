import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/features/auth/data/api_customer_auth_source.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('registration sends email and maps backend identity', () async {
    final source = ApiCustomerAuthSource(baseUrl: 'http://example.test/api', client: MockClient((request) async {
      expect(request.url.path, '/api/auth/register');
      expect(jsonDecode(request.body)['email'], 'test@example.com');
      return http.Response(jsonEncode({'accessToken': 'test-token', 'user': {'id': 'u1', 'fullName': 'Test', 'email': 'test@example.com', 'role': 'customer'}}), 201);
    }));
    final user = await source.register(name: 'Test', identity: 'test@example.com', password: '123456');
    expect(user.id, 'u1');
    expect(user.accessToken, 'test-token');
  });

  test('login displays backend validation error', () async {
    final source = ApiCustomerAuthSource(baseUrl: 'http://example.test/api', client: MockClient((_) async =>
      http.Response(jsonEncode({'error': {'message': 'Sai mật khẩu'}}), 401,
        headers: {'content-type': 'application/json; charset=utf-8'})));
    expect(() => source.signIn(identity: 'x@example.com', password: 'wrong'),
      throwsA(isA<RepositoryException>().having((e) => e.message, 'message', 'Sai mật khẩu')));
  });

  test('secure session restores from verified profile and clears on logout', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final source = ApiCustomerAuthSource(baseUrl: 'http://example.test/api', client: MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer test-token');
      return http.Response(jsonEncode({'id': 'u1', 'name': 'Test', 'email': 'test@example.com', 'role': 'customer'}), 200);
    }));
    await source.saveSession(const CustomerIdentity(id: 'u1', name: 'Test', accessToken: 'test-token'));
    expect((await source.restore())?.id, 'u1');
    await source.clearSession();
    expect(await source.restore(), isNull);
  });
}
