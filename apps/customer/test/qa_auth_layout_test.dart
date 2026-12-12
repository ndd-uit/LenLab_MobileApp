import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/app/customer_app.dart';
import 'package:lenlab_customer/features/auth/data/api_customer_auth_source.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  testWidgets('login fits one phone viewport without keyboard', (tester) async {
    tester.view.physicalSize = const Size(390, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(CustomerApp(initialRoute: '/login'));
    await tester.pumpAndSettle();
    final scroll = find
        .descendant(
          of: find.byType(SingleChildScrollView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    expect(tester.state<ScrollableState>(scroll).position.maxScrollExtent, 0);
  });

  testWidgets(
    'API registration activates a session and reaches home without a null assertion',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      var requests = 0;
      final auth = ApiCustomerAuthSource(
        client: MockClient((request) async {
          requests++;
          expect(request.url.path, '/api/auth/register');
          return http.Response(
            jsonEncode({
              'accessToken': 'test-token',
              'user': {
                'id': 'new-customer',
                'fullName': 'Khách thử',
                'email': 'qa@example.test',
                'role': 'customer',
              },
            }),
              201,
              headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      final store = LenlabStore(
        repository: MockLenlabRepository(latency: Duration.zero),
        authSource: auth,
      );
      addTearDown(store.dispose);
      await tester.pumpWidget(
        CustomerApp(store: store, initialRoute: '/register'),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      final values = [
        'Khách thử',
        'qa@example.test',
        'LenlabTest123!',
        'LenlabTest123!',
      ];
      for (var i = 0; i < values.length; i++) {
        await tester.ensureVisible(fields.at(i));
        await tester.enterText(fields.at(i), values[i]);
      }
      final button = find.widgetWithText(ElevatedButton, 'Đăng ký');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(store.currentUser?.id, 'new-customer');
      expect(find.text('Tạo tài khoản mới'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
