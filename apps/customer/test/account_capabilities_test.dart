import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/auth/presentation/password_page.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/features/auth/data/api_customer_auth_source.dart';
import 'package:lenlab_customer/shared/widgets/app_version_label.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  for (final hasPassword in [true, false]) {
    testWidgets('password form follows account capability $hasPassword', (
      tester,
    ) async {
      FlutterSecureStorage.setMockInitialValues({});
      final source = ApiCustomerAuthSource(
        client: MockClient(
          (req) async => http.Response(
            req.method == 'GET'
                ? '{"id":"a","role":"customer","name":"Test","hasPassword":$hasPassword}'
                : '{"accessToken":"test","user":{"id":"a","role":"customer","fullName":"Test","hasPassword":$hasPassword}}',
            200,
          ),
        ),
      );
      final store = LenlabStore(authSource: source);
      addTearDown(store.dispose);
      await store.signIn(identity: 'test@example.invalid', password: 'pass123');
      expect((await source.restore())?.hasPassword, hasPassword);
      await tester.pumpWidget(
        CustomerScope(
          store: store,
          child: MaterialApp(
            theme: P2.theme(),
            home: const PasswordPage(change: true),
          ),
        ),
      );
      expect(
        find.byType(TextField),
        hasPassword ? findsNWidgets(3) : findsNothing,
      );
      expect(
        find.textContaining('Tài khoản Google'),
        hasPassword ? findsNothing : findsOneWidget,
      );
    });
  }

  test('recovery needs explicit confirmation from the server', () async {
    for (final entry in [
      (200, '{"passwordRecovery":true}', true),
      (200, '{"passwordRecovery":false}', false),
      (404, '{}', false),
      (503, 'unavailable', false),
      (200, 'invalid', false),
    ]) {
      final api = ApiCustomerAuthSource(
        client: MockClient((req) async {
          expect(req.url.path, '/api/auth/capabilities');
          return http.Response(entry.$2, entry.$1);
        }),
      );
      expect(await api.recoveryEnabled(), entry.$3);
    }
  });

  testWidgets('displays the installed package version and build', (
    tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'LENLAB',
      packageName: 'vn.lenlab.lenlab_customer',
      version: '1.2.3',
      buildNumber: '1042',
      buildSignature: '',
    );
    await tester.pumpWidget(
      const MaterialApp(home: AppVersionLabel(style: TextStyle())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Phiên bản 1.2.3 (Build 1042)'), findsOneWidget);
  });
}
