import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/auth/presentation/password_page.dart';
import 'package:lenlab_customer/shared/data/customer_api.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class PasswordApi extends CustomerApi {
  PasswordApi(super.store);
  final pending = Completer<dynamic>();
  int calls = 0;
  Object? sent;
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
  }) {
    expect(path, '/auth/change-password');
    expect(method, 'POST');
    expect(authenticated, isTrue);
    calls++;
    sent = body;
    return pending.future;
  }
}

void main() {
  Future<(LenlabStore, PasswordApi)> host(WidgetTester tester) async {
    final store = LenlabStore()..signedIn = true;
    addTearDown(store.dispose);
    final api = PasswordApi(store);
    await tester.pumpWidget(
      CustomerScope(
        store: store,
        child: MaterialApp(
          theme: P2.theme(),
          home: PasswordPage(change: true, api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (store, api);
  }

  Finder field(int i) => find.byKey(ValueKey('change-password-$i'));
  Future<void> enter(WidgetTester tester, int i, String text) async {
    await tester.ensureVisible(field(i));
    await tester.enterText(field(i), text);
  }

  Future<void> submit(WidgetTester tester) async {
    final button = find.widgetWithText(ElevatedButton, 'Đổi mật khẩu');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pump();
  }

  testWidgets(
    'blank and mismatched passwords stay inline without an API request',
    (tester) async {
      final (_, api) = await host(tester);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(api.calls, 0);
      expect(find.text('Vui lòng nhập mật khẩu hiện tại.'), findsOneWidget);
      await enter(tester, 0, 'current');
      await enter(tester, 1, '123456');
      await enter(tester, 2, 'different');
      await submit(tester);
      await tester.pumpAndSettle();
      expect(api.calls, 0);
      expect(find.text('Mật khẩu xác nhận chưa trùng khớp.'), findsOneWidget);
    },
  );
  testWidgets(
    'visibility, keyboard submit, busy guard and success clear secrets',
    (tester) async {
      final (_, api) = await host(tester);
      await tester.tap(find.byTooltip('Hiện mật khẩu hiện tại'));
      await tester.pump();
      expect(
        tester
            .widget<TextField>(
              find.descendant(of: field(0), matching: find.byType(TextField)),
            )
            .obscureText,
        isFalse,
      );
      await enter(tester, 0, 'old-password');
      await enter(tester, 1, 'new-password');
      await enter(tester, 2, 'new-password');
      final send = tester
          .widget<TextField>(
            find.descendant(of: field(2), matching: find.byType(TextField)),
          )
          .onSubmitted!;
      send('new-password');
      send('new-password');
      await tester.pump();
      expect(api.calls, 1);
      expect(api.sent, {
        'currentPassword': 'old-password',
        'password': 'new-password',
      });
      api.pending.complete({'message': 'Đã đổi mật khẩu.'});
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        expect(
          tester.widget<TextFormField>(field(i)).controller!.text,
          isEmpty,
        );
      }
      expect(find.text('Đã đổi mật khẩu.'), findsOneWidget);
    },
  );
  testWidgets(
    'error keeps the draft and large text at 320px does not overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 850);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final (_, api) = await host(tester);
      await enter(tester, 0, 'incorrect');
      await enter(tester, 1, 'new-password');
      await enter(tester, 2, 'new-password');
      await submit(tester);
      api.pending.completeError(
        const RepositoryException('Mật khẩu hiện tại không đúng.'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mật khẩu hiện tại không đúng.'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(field(1)).controller!.text,
        'new-password',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
