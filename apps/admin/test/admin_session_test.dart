import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/app.dart';
import 'package:lenlab_admin/app/admin_session.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/auth/data/admin_auth_source.dart';
import 'package:lenlab_admin/features/auth/presentation/admin_login_page.dart';
import 'package:lenlab_admin/features/orders/data/api_admin_orders_source.dart';
import 'package:lenlab_admin/features/orders/presentation/admin_orders_content.dart';

class DeferredAuth implements AdminAuthSource {
  final gate = Completer<AdminUser>();
  int calls = 0;
  @override
  Future<AdminUser> signIn(String email, String password) {
    calls++;
    return gate.future;
  }
}

void main() {
  testWidgets(
    'expired API session closes dialogs and preserves the order route',
    (tester) async {
      final api = AdminApi(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/auth/login')) {
            return http.Response(
              '{"accessToken":"admin-token","user":{"role":"admin","id":"admin"}}',
              200,
            );
          }
          if (request.url.path.endsWith('/expired')) {
            return http.Response('unauthorized', 401);
          }
          if (request.url.path.endsWith('/unread-count')) {
            return http.Response('{"count":0}', 200);
          }
          if (request.url.path.endsWith('/admin/orders')) {
            return http.Response('{"page":1,"total":0,"data":[]}', 200);
          }
          return http.Response('[]', 200);
        }),
      );
      addTearDown(api.dispose);
      String? saved;
      final session = AdminSession(
        source: ApiAdminAuthSource(api),
        api: api,
        tokenStorage: (read: (_) => saved, write: (_, value) => saved = value),
      );
      addTearDown(session.dispose);
      final orders = ApiAdminOrdersSource(api);
      addTearDown(orders.dispose);
      await session.signIn('admin@example.test', 'test-password');
      await tester.pumpWidget(
        AdminApp(
          session: session,
          initialRoute: '/orders',
          ordersSource: orders,
        ),
      );
      await tester.pumpAndSettle();
      final page = find.byType(AdminOrdersContent);
      unawaited(
        showDialog<void>(
          context: tester.element(page),
          builder: (_) => const AlertDialog(title: Text('Đơn đang sửa')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Đơn đang sửa'), findsOneWidget);
      await expectLater(api.request('/expired'), throwsException);
      await tester.pumpAndSettle();
      expect(saved, isNull);
      expect(api.token, isNull);
      expect(find.text('Đơn đang sửa'), findsNothing);
      expect(find.byType(AdminLoginPage), findsOneWidget);
      expect(
        find.textContaining('Phiên quản trị hết hiệu lực'),
        findsOneWidget,
      );
      await session.signIn('admin@example.test', 'test-password');
      await tester.pumpAndSettle();
      expect(page, findsOneWidget);
      expect(find.byType(AdminLoginPage), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'a late 401 cannot end a new session even if the token matches',
    () async {
      final delayed = Completer<http.Response>();
      final api = AdminApi(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/expired')) return delayed.future;
          if (request.url.path.endsWith('/forbidden'))
            return http.Response('{}', 403);
          return http.Response(
            '{"accessToken":"same-token","user":{"role":"admin","id":"admin"}}',
            200,
          );
        }),
      );
      addTearDown(api.dispose);
      final session = AdminSession(source: ApiAdminAuthSource(api), api: api);
      addTearDown(session.dispose);
      await session.signIn('admin@example.test', 'test-password');
      final late = expectLater(api.request('/expired'), throwsException);
      session.signOut();
      await session.signIn('admin@example.test', 'test-password');
      delayed.complete(http.Response('{}', 401));
      await late;
      await expectLater(api.request('/forbidden'), throwsException);
      expect(session.signedIn, isTrue);
      expect(session.expired, isFalse);
      expect(api.token, 'same-token');
    },
  );

  test('restores a saved token after reload and clears it on logout', () async {
    final api = AdminApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/auth/login')) {
          return http.Response(
            jsonEncode({
              'accessToken': 'test-access',
              'user': {
                'id': 'admin-1',
                'fullName': 'Test Admin',
                'role': 'admin',
              },
            }),
            200,
          );
        }
        expect(request.url.path, '/api/users/me');
        expect(request.headers['authorization'], 'Bearer test-access');
        return http.Response(
          jsonEncode({
            'id': 'admin-1',
            'name': 'Test Admin',
            'email': 'admin@example.test',
            'role': 'admin',
          }),
          200,
        );
      }),
    );
    addTearDown(api.dispose);
    String? token;
    AdminSession newSession() => AdminSession(
      source: ApiAdminAuthSource(api),
      api: api,
      tokenStorage: (read: (_) => token, write: (_, value) => token = value),
    );
    final first = newSession();
    await first.signIn('admin@example.test', 'test-password');
    expect(token, 'test-access');
    first.dispose();
    expect(api.token, isNull);
    final reloaded = newSession();
    addTearDown(reloaded.dispose);
    await reloaded.restore();
    expect(reloaded.user?.id, 'admin-1');
    expect(api.token, 'test-access');
    reloaded.signOut();
    expect(token, isNull);
    expect(api.token, isNull);
  });

  test(
    'rejects expired or non-admin sessions and ignores late restore',
    () async {
      final pending = Completer<http.Response>();
      var status = 401;
      final api = AdminApi(
        client: MockClient(
          (_) async => switch (status) {
            401 => http.Response('{}', 401),
            200 => http.Response('{"id":"buyer","role":"customer"}', 200),
            _ => await pending.future,
          },
        ),
      );
      addTearDown(api.dispose);
      String? token = 'cached';
      final session = AdminSession(
        source: ApiAdminAuthSource(api),
        api: api,
        tokenStorage: (read: (_) => token, write: (_, value) => token = value),
      );
      addTearDown(session.dispose);
      for (final code in [401, 200]) {
        status = code;
        token = 'cached';
        await session.restore();
        expect(session.signedIn, isFalse);
        expect(token, isNull);
      }
      status = 0;
      token = 'cached';
      final restore = session.restore();
      expect(session.restoring, isTrue);
      session.signOut();
      pending.complete(http.Response('{"id":"admin-1","role":"admin"}', 200));
      await restore;
      expect(session.signedIn, isFalse);
      expect(token, isNull);
    },
  );
  test(
    'Demo account validates credentials and permits retry after failure',
    () async {
      final source = MockAdminAuthSource(latency: Duration.zero);
      final session = AdminSession(source: source);
      addTearDown(session.dispose);
      await expectLater(
        session.signIn('any@example.com', 'any'),
        throwsA(isA<AdminAuthException>()),
      );
      expect(session.signedIn, isFalse);
      expect(session.busy, isFalse);
      source.failNext = true;
      await expectLater(
        session.signIn(
          MockAdminAuthSource.demoEmail,
          MockAdminAuthSource.demoPassword,
        ),
        throwsA(isA<AdminAuthException>()),
      );
      expect(session.signedIn, isFalse);
      await session.signIn(
        MockAdminAuthSource.demoEmail,
        MockAdminAuthSource.demoPassword,
      );
      expect(session.user!.email, MockAdminAuthSource.demoEmail);
      session.signOut();
      expect(session.signedIn, isFalse);
      final fresh = AdminSession(source: source);
      addTearDown(fresh.dispose);
      expect(fresh.signedIn, isFalse);
    },
  );
  test(
    'Duplicate submit is blocked and logout prevents a late login result',
    () async {
      final source = DeferredAuth();
      final active = AdminSession(source: source);
      addTearDown(active.dispose);
      final request = active.signIn('demo', 'demo');
      await active.signIn('demo', 'demo');
      expect(source.calls, 1);
      expect(active.busy, isTrue);
      active.signOut();
      source.gate.complete(
        const AdminUser(id: 'demo', name: 'Demo', email: 'demo@example.com'),
      );
      await request;
      expect(active.signedIn, isFalse);
      expect(active.busy, isFalse);
    },
  );
  test('Disposing a pending session ignores a late result', () async {
    final source = DeferredAuth();
    final session = AdminSession(source: source);
    final request = session.signIn('demo', 'demo');
    session.dispose();
    source.gate.complete(
      const AdminUser(id: 'demo', name: 'Demo', email: 'demo@example.com'),
    );
    await request;
    expect(session.signedIn, isFalse);
  });
}
