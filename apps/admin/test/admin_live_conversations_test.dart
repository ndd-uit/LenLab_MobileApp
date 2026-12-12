import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/conversations/data/admin_conversations_source.dart';
import 'package:lenlab_admin/features/conversations/data/api_admin_conversations_source.dart';
import 'package:lenlab_admin/features/conversations/presentation/admin_conversations_page.dart';
import 'package:lenlab_admin/shared/layout/admin_sidebar.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class _ConversationSource implements LiveAdminConversationsSource {
  final pending = Completer<AdminConversationMessage>();
  final sent = <(String, String)>[];
  final opened = <String>[];
  final newMessages = <AdminConversationMessage>[];
  Completer<List<AdminConversationMessage>>? delayedHistory;
  bool hasNewInboxEntry = false;
  bool failInbox = false;
  int inboxRequests = 0;

  @override
  Future<List<AdminConversation>> fetch() async {
    inboxRequests++;
    if (failInbox) throw StateError('offline');
    return [
      if (hasNewInboxEntry)
        AdminConversation(id: 'c', name: 'Khách C', preview: 'Tin từ C'),
      AdminConversation(id: 'a', name: 'Khách A', preview: 'Tin từ A'),
      AdminConversation(id: 'b', name: 'Khách B', preview: 'Tin từ B'),
    ];
  }

  @override
  Future<List<AdminConversationMessage>> history(String userId) async {
    opened.add(userId);
    final delayed = delayedHistory;
    delayedHistory = null;
    if (delayed != null) return delayed.future;
    return [
      AdminConversationMessage(text: 'Lịch sử $userId', caption: 'Khách hàng'),
      ...newMessages,
    ];
  }

  @override
  Future<AdminConversationMessage> reply(String userId, String text) {
    sent.add((userId, text));
    return pending.future;
  }
}

void main() {
  testWidgets(
    'API inbox fetches only the selected page and searches across pages',
    (tester) async {
      final requests = <(String, String)>[];
      var moved = false;
      final api = AdminApi(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/support')) {
            final params = request.url.queryParameters;
            expect(params['paged'], 'true');
            final page = params['page']!;
            final search = params['q'] ?? '';
            requests.add((page, search));
            final id = search.isNotEmpty
                ? 'match'
                : page == '1'
                ? 'first'
                : moved
                ? 'new'
                : 'second';
            return http.Response(
              jsonEncode({
                'page': int.parse(page),
                'total': search.isEmpty ? 21 : 1,
                'data': [
                  {'id': id, 'full_name': id, 'preview': 'Preview $id'},
                ],
              }),
              200,
            );
          }
          final id = request.url.pathSegments.last;
          return http.Response(
            jsonEncode([
              {'message': 'History $id', 'sender_type': 'user'},
            ]),
            200,
          );
        }),
      )..token = 'test-token';
      addTearDown(api.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminConversationsPage(
              source: ApiAdminConversationsSource(api),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(requests, [('1', '')]);
      final next = find.byTooltip('Trang hội thoại sau');
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(requests, [('1', ''), ('2', '')]);
      expect(find.text('History second'), findsOneWidget);
      moved = true;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(requests, [('1', ''), ('2', ''), ('2', '')]);
      expect(find.text('History second'), findsOneWidget);
      final search = find.byKey(const ValueKey('conversation-search'));
      await tester.ensureVisible(search);
      await tester.enterText(search, 'khách ở trang khác');
      await tester.pump(const Duration(milliseconds: 251));
      await tester.pumpAndSettle();
      expect(requests.last, ('1', 'khách ở trang khác'));
      expect(find.text('History match'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'resolves the selected conversation and reopens for new messages',
    (tester) async {
      final resolved = <String>{};
      var newest = 'm1';
      var inboxRequests = 0;
      var historyRequests = 0;
      final api = AdminApi(
        client: MockClient((request) async {
          const inbox = '/api/admin/manage/support';
          final path = request.url.path;
          if (request.method == 'PATCH') {
            expect(path, '$inbox/a/resolve/$newest');
            resolved.add(newest);
            return http.Response('{"success":true}', 200);
          }
          if (path == inbox) {
            inboxRequests++;
            expect(request.url.queryParameters['paged'], 'true');
          } else {
            historyRequests++;
          }
          final data = path == inbox
              ? {
                  'total': 1,
                  'page': 1,
                  'data': [
                    {
                      'id': 'a',
                      'full_name': 'Khách A',
                      'preview': 'Phản hồi từ nhân viên',
                      'resolved': resolved.contains(newest),
                    },
                  ],
                }
              : [
                  {
                    'id': newest,
                    'message': 'Tin $newest',
                    'sender_type': 'user',
                    'admin_resolved_at': resolved.contains(newest)
                        ? '2026-12-04'
                        : null,
                  },
                  {
                    'id': 'staff',
                    'message': 'Phản hồi',
                    'sender_type': 'admin',
                  },
                ];
          return http.Response.bytes(utf8.encode(jsonEncode(data)), 200);
        }),
      )..token = 'test-token';
      addTearDown(api.dispose);
      final source = ApiAdminConversationsSource(api);
      Widget page() => MaterialApp(
        home: Scaffold(body: AdminConversationsPage(source: source)),
      );
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('conversation-resolve'));
      final inboxBadge = find.byTooltip('Hội thoại đã xử lý');
      expect(inboxBadge, findsNothing);
      expect(tester.widget<IconButton>(button).tooltip, 'Đánh dấu đã xử lý');
      final refresh = find.byTooltip('Tải lại hội thoại');
      expect(find.byTooltip('Tải lại danh sách hội thoại'), findsNothing);
      expect(tester.getCenter(button).dy, tester.getCenter(refresh).dy);
      expect(
        tester.getCenter(button).dx,
        lessThan(tester.getCenter(refresh).dx),
      );
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(resolved, {'m1'});
      expect(find.byTooltip('Đã xử lý'), findsOneWidget);
      expect(inboxBadge, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      expect(find.byTooltip('Đã xử lý'), findsOneWidget);
      expect(inboxBadge, findsOneWidget);
      newest = 'm2';
      final beforeRefresh = (inboxRequests, historyRequests);
      await tester.tap(refresh);
      await tester.pumpAndSettle();
      expect(
        (inboxRequests, historyRequests),
        (beforeRefresh.$1 + 1, beforeRefresh.$2 + 1),
      );
      expect(find.byTooltip('Đã xử lý'), findsNothing);
      expect(inboxBadge, findsNothing);
      expect(button, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'opening an API conversation marks only unread customer messages',
    (tester) async {
      final marked = <String>[];
      final client = MockClient((request) async {
        const inbox = '/api/admin/manage/support';
        final path = request.url.path;
        if (path == '$inbox/a/read') {
          expect(request.method, 'PATCH');
          marked.addAll(
            List<String>.from((jsonDecode(request.body) as Map)['ids'] as List),
          );
          return http.Response('{"success":true}', 200);
        }
        final Object data = path == inbox
            ? {
                'total': 1,
                'page': 1,
                'data': [
                  {'id': 'a', 'full_name': 'Khách A', 'preview': 'Tin mới'},
                ],
              }
            : [
                {
                  'id': 'new',
                  'message': 'Tin mới',
                  'sender_type': 'user',
                  'admin_read_at': null,
                },
                {
                  'id': 'old',
                  'message': 'Tin cũ',
                  'sender_type': 'user',
                  'admin_read_at': '2026-12-03',
                },
                {
                  'id': 'staff',
                  'message': 'Phản hồi',
                  'sender_type': 'admin',
                  'admin_read_at': null,
                },
              ];
        return http.Response(
          jsonEncode(data),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final api = AdminApi(client: client, baseUrl: 'https://test.invalid/api')
        ..setSession('admin-test', 'admin-id', 'Admin');
      addTearDown(api.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminConversationsPage(
              source: ApiAdminConversationsSource(api),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tin mới'), findsWidgets);
      expect(marked, ['new']);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('sidebar caps unread counts above 100 and hides zero', (
    tester,
  ) async {
    var count = 100;
    final client = MockClient((request) async {
      expect(request.url.path, '/api/admin/manage/support/unread-count');
      return http.Response(jsonEncode({'count': count}), 200);
    });
    final api = AdminApi(client: client, baseUrl: 'https://test.invalid/api')
      ..setSession('admin-test', 'admin-id', 'Admin');
    addTearDown(api.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SupportUnreadBadge(api: api)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('100'), findsOneWidget);
    count = 101;
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('99+'), findsOneWidget);
    count = 0;
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('99+'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'API source pages inbox, orders previews, and uses the selected user',
    () async {
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add('${request.method} ${request.url.path}?${request.url.query}');
        expect(request.headers['authorization'], 'Bearer admin-test');
        final path = request.url.path;
        final users = {
          'a': '2026-12-01T09:00:00Z',
          'b': '2026-12-02T09:00:00Z',
        };
        final page = request.url.queryParameters['page'];
        final id = page == '1' ? 'a' : 'b';
        final data = path == '/api/admin/manage/support'
            ? {
                'total': 2,
                'data': [
                  {
                    'id': id,
                    'full_name': id,
                    'last': [
                      {'message': 'Preview $id', 'created_at': users[id]},
                    ],
                  },
                ],
              }
            : request.method == 'POST'
            ? {
                'message': (jsonDecode(request.body) as Map)['message'],
                'sender_type': 'admin',
              }
            : [
                {'message': 'Help', 'sender_type': 'user'},
              ];
        return http.Response(jsonEncode(data), 200);
      });
      final api = AdminApi(client: client, baseUrl: 'https://test.invalid/api')
        ..setSession('admin-test', 'admin-id', 'Admin');
      addTearDown(api.dispose);
      final source = ApiAdminConversationsSource(api);
      expect((await source.fetch()).map((x) => x.id), ['b', 'a']);
      expect((await source.history('b')).single.text, 'Help');
      final reply = await source.reply('b', 'Answer');
      expect(reply.text, 'Answer');
      expect(reply.fromAdmin, true);
      expect(paths, [
        'GET /api/admin/manage/support?page=1',
        'GET /api/admin/manage/support?page=2',
        'GET /api/admin/manage/support/b?',
        'POST /api/admin/manage/support/b?',
      ]);
    },
  );

  testWidgets('reply stays on selected conversation while sending', (
    tester,
  ) async {
    final source = _ConversationSource();
    await tester.pumpWidget(
      MaterialApp(
        theme: P2.theme(admin: true),
        home: Scaffold(body: AdminConversationsPage(source: source)),
      ),
    );
    await tester.pumpAndSettle();
    final reply = find.byKey(const ValueKey('conversation-reply'));
    final send = find.byKey(const ValueKey('conversation-send'));
    expect(find.text('Lịch sử a'), findsOneWidget);
    await tester.ensureVisible(reply);
    await tester.enterText(reply, ' Phản hồi cho A ');
    await tester.pumpAndSettle();
    await tester.ensureVisible(send);
    final fieldRect = tester.getRect(
      find.byKey(const ValueKey('conversation-composer-field')),
    );
    final sendRect = tester.getRect(send);
    expect(fieldRect.height, closeTo(48, .1));
    expect(fieldRect.top, closeTo(sendRect.top, .1));
    expect(fieldRect.bottom, closeTo(sendRect.bottom, .1));
    final borderBox = InputDecorator.containerOf(
      tester.element(
        find.descendant(of: reply, matching: find.byType(EditableText)),
      ),
    )!;
    expect(borderBox.size.height, closeTo(48, .1));
    expect(borderBox.localToGlobal(Offset.zero).dy, closeTo(sendRect.top, .1));
    await tester.tap(send);
    await tester.pump();
    expect(source.sent, [('a', 'Phản hồi cho A')]);
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    final next = find.byKey(const ValueKey('conversation-b'));
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    source.pending.complete(
      const AdminConversationMessage(
        text: 'Phản hồi cho A',
        caption: 'Nhân viên',
        fromAdmin: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lịch sử b'), findsOneWidget);
    expect(find.text('Phản hồi cho A'), findsNothing);
    expect(find.byKey(const ValueKey('conversation-resolve')), findsNothing);
  });

  testWidgets(
    'auto refresh retains selection and draft, even after inbox error',
    (tester) async {
      final source = _ConversationSource();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AdminConversationsPage(source: source)),
        ),
      );
      await tester.pumpAndSettle();
      final reply = find.byKey(const ValueKey('conversation-reply'));
      await tester.ensureVisible(reply);
      await tester.enterText(reply, 'Nội dung đang gõ');
      await tester.pumpAndSettle();

      source.hasNewInboxEntry = true;
      source.failInbox = true;
      source.newMessages.add(
        const AdminConversationMessage(
          text: 'Tin mới vào hội thoại',
          caption: 'Khách hàng',
        ),
      );
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('Tin mới vào hội thoại'), findsOneWidget);
      expect(find.text('Lịch sử a'), findsOneWidget);
      expect(find.text('Nội dung đang gõ'), findsOneWidget);

      source.failInbox = false;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('Khách C'), findsOneWidget);
      expect(find.text('Lịch sử a'), findsOneWidget);
      expect(find.text('Nội dung đang gõ'), findsOneWidget);
      expect(source.opened, ['a', 'a', 'a']);
      final requests = source.inboxRequests;
      Navigator.of(tester.element(find.byType(AdminConversationsPage))).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Màn khác')),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 6));
      expect(source.inboxRequests, requests);
      expect(source.opened.length, 3);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 12));
      expect(source.inboxRequests, requests);
      expect(source.opened.length, 3);
    },
  );

  testWidgets('a slow automatic read cannot overwrite a reply just sent', (
    tester,
  ) async {
    final source = _ConversationSource();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AdminConversationsPage(source: source)),
      ),
    );
    await tester.pumpAndSettle();
    final slow = Completer<List<AdminConversationMessage>>();
    source.delayedHistory = slow;
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    expect(source.opened, ['a', 'a']);

    final reply = find.byKey(const ValueKey('conversation-reply'));
    final send = find.byKey(const ValueKey('conversation-send'));
    await tester.ensureVisible(reply);
    await tester.enterText(reply, 'Tin vừa gửi');
    await tester.pumpAndSettle();
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pump();
    source.pending.complete(
      const AdminConversationMessage(
        text: 'Tin vừa gửi',
        caption: 'Nhân viên',
        fromAdmin: true,
      ),
    );
    await tester.pumpAndSettle();
    slow.complete(const []);
    await tester.pumpAndSettle();
    expect(find.text('Tin vừa gửi'), findsOneWidget);
  });
}
