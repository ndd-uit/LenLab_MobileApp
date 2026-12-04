import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/app.dart';
import 'package:lenlab_admin/features/auth/presentation/admin_login_page.dart';
import 'package:lenlab_admin/features/conversations/presentation/admin_conversations_page.dart';

import 'support/admin_test_session.dart';

void main() {
  const oldPath = '/conversations/chatbot';

  testWidgets('retired scenario URL still requires admin login', (
    tester,
  ) async {
    await tester.pumpWidget(const AdminApp(initialRoute: oldPath));
    await tester.pumpAndSettle();

    expect(find.byType(AdminLoginPage), findsOneWidget);
    expect(find.byType(AdminConversationsPage), findsNothing);
  });

  testWidgets('retired scenario URL opens the customer inbox', (tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = await createSession();
    await tester.pumpWidget(AdminApp(initialRoute: oldPath, session: session));
    await tester.pumpAndSettle();

    final inbox = find.byType(AdminConversationsPage);
    expect(inbox, findsOneWidget);
    expect(
      ModalRoute.of(tester.element(inbox))?.settings.name,
      '/conversations',
    );
    expect(find.text('Tin nhắn khách hàng'), findsOneWidget);
    expect(find.text('Kịch bản Chatbot'), findsNothing);
    expect(
      find.byKey(const ValueKey('admin-nav-conversations')),
      findsOneWidget,
    );
  });
}
