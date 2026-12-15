import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:lenlab_customer/features/auth/data/api_customer_auth_source.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';

void main() {
  testWidgets(
    'slow server startup preserves customer login and session without replay',
    (tester) async {
      final calls = <String>[];
      final client = MockClient((request) async {
        calls.add(request.url.path);
        await Future<void>.delayed(const Duration(seconds: 55));
        if (request.url.path.endsWith('/products')) {
          return http.Response('{"data":[],"total":0}', 200);
        }
        return http.Response(
          request.method == 'GET'
              ? '{"id":"a","name":"Test","role":"customer"}'
              : '{"accessToken":"test","user":{"id":"a","fullName":"Test","role":"customer"}}',
          200,
        );
      });
      addTearDown(client.close);
      FlutterSecureStorage.setMockInitialValues({
        'lenlab_access_token': 'test',
      });
      final api = ApiCustomerAuthSource(client: client);
      final login = api.signIn(
        identity: 'test@example.invalid',
        password: 'test',
      );
      final restore = api.restore();
      final products = ApiLenlabRepository(client: client).products();
      await tester.pump();
      await tester.pump(const Duration(seconds: 56));
      expect((await login).id, 'a');
      expect((await restore)?.id, 'a');
      expect(await products, isEmpty);
      expect(
        calls,
        unorderedEquals(['/api/auth/login', '/api/users/me', '/api/products']),
      );
    },
  );
}
