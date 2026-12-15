import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/community/presentation/chat_page.dart';
import 'package:lenlab_customer/shared/data/customer_api.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class _SupportAuth implements CustomerAuthSource {
  @override
  Future<CustomerIdentity> signIn({
    required String identity,
    required String password,
  }) async =>
      const CustomerIdentity(id: 'u1', name: 'Khách', accessToken: 'test');

  @override
  Future<CustomerIdentity> register({
    required String name,
    required String identity,
    required String password,
  }) => signIn(identity: identity, password: password);
}

void main() {
  testWidgets(
    'support composer aligns the controls and submits once on Enter',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LenlabStore(authSource: _SupportAuth());
      addTearDown(store.dispose);
      await store.signIn(identity: 'customer', password: 'test');
      final response = Completer<http.Response>();
      var sends = 0;
      final client = MockClient((request) async {
        expect(request.url.path, '/api/support');
        if (request.method == 'GET') return http.Response('[]', 200);
        expect(request.method, 'POST');
        expect(jsonDecode(request.body), {'message': 'Chào shop'});
        sends++;
        return response.future;
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        CustomerScope(
          store: store,
          child: MaterialApp(
            home: ChatPage(
              support: true,
              orderCode: 'LEN-000012',
              api: CustomerApi(store, client: client),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Trung tâm hỗ trợ'), findsOneWidget);
      expect(find.byIcon(Icons.headset_mic_outlined), findsOneWidget);
      final input = find.byType(TextField);
      expect(
        tester.widget<TextField>(input).controller!.text,
        contains('LEN-000012'),
      );
      expect(sends, 0);
      final send = find.byTooltip('Gửi');
      expect(tester.getCenter(input).dy, closeTo(tester.getCenter(send).dy, 1));
      expect(
        tester.widget<TextField>(input).textInputAction,
        TextInputAction.send,
      );
      await tester.enterText(input, 'Chào shop');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(sends, 1);
      response.complete(http.Response('{}', 201));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
