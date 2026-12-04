import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/app/admin_scope.dart';
import 'package:lenlab_admin/app/admin_session.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/widgets/admin_notes_button.dart';

import 'support/admin_test_session.dart';

void main() {
  for (final target in AdminNoteTarget.values) {
    testWidgets('adds, flags and resolves a ${target.name} note', (
      tester,
    ) async {
      final path = '/api/admin/erp/notes/${target.name}/entity';
      final rows = <Map<String, dynamic>>[];
      final writes = <String>[];
      final api = AdminApi(
        baseUrl: 'https://example.test/api',
        client: MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer test-token');
          if (request.method == 'GET') {
            expect(request.url.path, path);
            return http.Response.bytes(utf8.encode(jsonEncode(rows)), 200);
          }
          writes.add(request.method);
          if (request.method == 'POST') {
            expect(request.url.path, path);
            expect(jsonDecode(request.body), {
              'body': 'Đã gọi xác nhận',
              'flagged': true,
            });
            rows.add({
              'id': 'note-1',
              'body': 'Đã gọi xác nhận',
              'flagged': true,
              'status': 'open',
              'author': {'full_name': 'Admin'},
            });
            return http.Response('{}', 201);
          }
          expect(request.url.path, '/api/admin/erp/notes/note-1/resolve');
          rows.single['status'] = 'resolved';
          return http.Response('{}', 200);
        }),
      );
      final session = AdminSession(source: ImmediateTestAuth(), api: api);
      addTearDown(api.dispose);
      addTearDown(session.dispose);
      await session.signIn('admin', 'test');
      api.setSession('test-token', 'admin', 'Admin');
      await tester.pumpWidget(
        AdminScope(
          session: session,
          child: MaterialApp(
            home: Scaffold(
              body: AdminNotesButton(target: target, id: 'entity'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ghi chú nội bộ'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có ghi chú.'), findsOneWidget);
      await tester.tap(find.text('Lưu ghi chú'));
      await tester.pumpAndSettle();
      expect(find.text('Nhập nội dung ghi chú.'), findsOneWidget);
      expect(writes, isEmpty);
      await tester.enterText(find.byType(TextFormField), ' Đã gọi xác nhận ');
      await tester.tap(find.text('Cần theo dõi'));
      await tester.tap(find.text('Lưu ghi chú'));
      await tester.pumpAndSettle();
      expect(find.text('Đã gọi xác nhận'), findsOneWidget);
      expect(find.textContaining('· Cần theo dõi'), findsOneWidget);
      await tester.tap(find.text('Đánh dấu đã xử lý'));
      await tester.pumpAndSettle();
      expect(find.textContaining('· Đã xử lý'), findsOneWidget);
      expect(find.text('Đánh dấu đã xử lý'), findsNothing);
      expect(writes, ['POST', 'PATCH']);
    });
  }
}
