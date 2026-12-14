import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/data/admin_api.dart';

void main() {
  testWidgets(
    'slow server startup preserves admin login and session without replay',
    (tester) async {
      final calls = <String>[];
      final client = MockClient((request) async {
        calls.add(request.url.path);
        await Future<void>.delayed(const Duration(seconds: 55));
        if (request.url.path.endsWith('/products')) {
          return http.Response('{"data":[],"total":0}', 200);
        }
        return http.Response(
          request.method == 'GET' ? '{"id":"a","name":"Test","role":"admin"}' : '{"accessToken":"test","user":{"id":"a","fullName":"Test","role":"admin"}}',
          200,
        );
      });
      addTearDown(client.close);
      final api = AdminApi(client: client);
      addTearDown(api.dispose);
      final login = api.authenticate('test@example.invalid', 'test');
      final restore = api.restoreAccount('test');
      await tester.pump();
      await tester.pump(const Duration(seconds: 56));
      expect((await login).id, 'a');
      expect((await restore)?.id, 'a');

      expect(calls, unorderedEquals(['/api/auth/login', '/api/users/me']));
    },
  );
}
