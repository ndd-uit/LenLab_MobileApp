import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/app/admin_session.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/auth/data/admin_auth_source.dart';

void main() {
  test(
    'admin session publishes the API token only for an active login',
    () async {
      final pending = Completer<http.Response>();
      final api = AdminApi(client: MockClient((_) => pending.future));
      final session = AdminSession(source: ApiAdminAuthSource(api), api: api);
      addTearDown(api.dispose);
      addTearDown(session.dispose);
      final login = session.signIn('admin@example.test', 'test-password');
      session.signOut();
      pending.complete(
        http.Response(
          jsonEncode({
            'accessToken': 'test-token',
            'user': {'role': 'admin', 'id': 'a1', 'fullName': 'Test Admin'},
          }),
          200,
        ),
      );
      await login;
      expect(session.signedIn, isFalse);
      expect(api.token, isNull);

      await session.signIn('admin@example.test', 'test-password');
      expect(session.signedIn, isTrue);
      expect(api.token, 'test-token');
      session.signOut();
      expect(api.token, isNull);
    },
  );

  test('customer login cannot create an admin session', () async {
    final api = AdminApi(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'accessToken': 'token',
            'user': {'role': 'customer', 'id': 'u1', 'fullName': 'Customer'},
          }),
          200,
        ),
      ),
    );
    await expectLater(
      api.login('customer@example.com', 'password'),
      throwsException,
    );
    expect(api.token, isNull);
    api.dispose();
  });
  test('late authenticated response is rejected after sign out', () async {
    final pending = Completer<http.Response>(), started = Completer<void>();
    final api = AdminApi(
      client: MockClient((_) async {
        started.complete();
        return pending.future;
      }),
    )..token = 'token';
    final result = api.request('/admin/manage/products');
    final check = expectLater(result, throwsException);
    await started.future;
    api.logout();
    pending.complete(http.Response('{}', 200));
    await check;
    api.dispose();
  });
  test(
    'resource reader fetches every page instead of silently truncating',
    () async {
      var requests = 0;
      final api = AdminApi(
        client: MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer token');
          requests++;
          return http.Response(
            jsonEncode({
              'data': [
                {'id': '$requests'},
              ],
              'total': 2,
            }),
            200,
          );
        }),
      )..token = 'token';
      final rows = await api.all('products');
      expect(rows.length, 2);
      expect(requests, 2);
      api.dispose();
    },
  );
}
