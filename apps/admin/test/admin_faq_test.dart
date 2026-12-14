import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/app/admin_scope.dart';
import 'package:lenlab_admin/app/admin_session.dart';
import 'package:lenlab_admin/app/admin_access_page.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/faq/admin_faq_page.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'support/admin_test_session.dart';

class FaqApi extends AdminApi {
  final rows = <Map<String, dynamic>>[
    for (int i = 0; i < 11; i++)
      {
        'id': 'q$i',
        'question': 'Câu số $i?',
        'answer': 'Giải đáp $i.',
        'category': i == 10 ? 'orders' : 'products',
        'keywords': ['tag$i'],
        'is_active': true,
      },
  ];
  final writes = <Map<String, dynamic>>[];
  bool fail = false;
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
  }) async {
    expectSync(authenticated, isTrue);
    if (path == '/admin/manage/support/unread-count') return {'count': 0};
    if (method == 'GET') {
      expectSync(path, '/admin/manage/faq?page=1');
      return {'data': rows, 'total': rows.length};
    }
    final fields = Map<String, dynamic>.from(body! as Map);
    writes.add(fields);
    if (fail) throw Exception('Không thể lưu câu hỏi.');
    if (method == 'POST') {
      expectSync(path, '/admin/manage/faq');
      rows.insert(0, {'id': 'new', ...fields});
      return rows.first;
    }
    expectSync(method, 'PATCH');
    expectSync(path, '/admin/manage/faq/q0');
    rows.first.addAll(fields);
    return rows.first;
  }
}

Future<FaqApi> mount(WidgetTester t) async {
  t.view.physicalSize = const Size(1060, 720);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final api = FaqApi()..token = 'fake';
  addTearDown(api.dispose);
  await t.pumpWidget(
    AdminScope(
      session: await createSession(),
      child: MaterialApp(
        theme: P2.theme(admin: true),
        home: Scaffold(body: AdminFaqPage(api: api)),
      ),
    ),
  );
  await t.pumpAndSettle();
  return api;
}

Future<void> click(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder.first);
  await t.pumpAndSettle();
  await t.tap(finder.first);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'live admin route selects FAQ and renders its table at desktop width',
    (t) async {
      t.view.physicalSize = const Size(1280, 720);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final api = FaqApi()..token = 'fake';
      addTearDown(api.dispose);
      final session = AdminSession(source: ImmediateTestAuth(), api: api);
      addTearDown(session.dispose);
      await session.signIn('test', 'test');
      await t.pumpWidget(
        AdminScope(
          session: session,
          child: MaterialApp(
            theme: P2.theme(admin: true),
            home: const AdminAccessPage(path: '/faq'),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('admin-nav-faq')), findsOneWidget);
      expect(find.byType(AdminFaqPage), findsOneWidget);
      expect(find.text('Câu số 0?'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('ten rows, paging, search by tag and group without writes', (
    t,
  ) async {
    final api = await mount(t);
    expect(find.text('Câu số 10?'), findsNothing);
    await click(t, find.byTooltip('Trang sau'));
    expect(find.text('Câu số 10?'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'tag3');
    await t.pumpAndSettle();
    expect(find.text('Câu số 3?'), findsOneWidget);
    await click(t, find.text('Xóa bộ lọc'));
    await click(t, find.text('Tất cả nhóm'));
    await click(t, find.text('Đơn hàng'));
    expect(find.text('Câu số 10?'), findsOneWidget);
    expect(api.writes, isEmpty);
  });
  testWidgets('create validates fields, previews and defaults to hidden', (
    t,
  ) async {
    final api = await mount(t);
    await click(t, find.text('Thêm câu hỏi'));
    await click(t, find.text('Lưu câu hỏi'));
    expect(api.writes, isEmpty);
    final fields = find.byType(TextFormField);
    await t.enterText(fields.at(0), '  Giặt như thế nào? ');
    await t.enterText(fields.at(1), 'Giặt tay.');
    await t.enterText(fields.at(2), 'giặt, len, giặt');
    await click(t, find.text('Xem trước'));
    expect(find.text('Đóng xem trước'), findsOneWidget);
    await click(t, find.text('Lưu câu hỏi'));
    expect(api.writes.single, {
      'question': 'Giặt như thế nào?',
      'answer': 'Giặt tay.',
      'category': 'products',
      'keywords': ['giặt', 'len'],
      'is_active': false,
    });
    expect(find.text('Đã ẩn'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });
  testWidgets('only changes edited fields and keeps draft on error', (t) async {
    final api = await mount(t);
    await click(t, find.byTooltip('Sửa câu hỏi'));
    await t.enterText(find.byType(TextFormField).at(1), 'Trả lời mới.');
    api.fail = true;
    await click(t, find.text('Lưu câu hỏi'));
    expect(find.text('Không thể lưu câu hỏi.'), findsOneWidget);
    expect(api.rows.first['answer'], 'Giải đáp 0.');
    api.fail = false;
    await click(t, find.text('Lưu câu hỏi'));
    expect(api.writes.last, {'answer': 'Trả lời mới.'});
    expect(find.text('Trả lời mới.'), findsOneWidget);
  });
  testWidgets('visibility is reversible and requires confirmation', (t) async {
    final api = await mount(t);
    await click(t, find.byTooltip('Ẩn câu hỏi'));
    await click(t, find.text('Hủy'));
    expect(api.writes, isEmpty);
    await click(t, find.byTooltip('Ẩn câu hỏi'));
    await click(t, find.text('Ẩn'));
    expect(api.writes.single, {'is_active': false});
    await click(t, find.text('Tất cả trạng thái'));
    await click(t, find.text('Đã ẩn').last);
    await click(t, find.byTooltip('Hiển thị câu hỏi'));
    await click(t, find.text('Hiển thị'));
    expect(api.writes.last, {'is_active': true});
    expect(api.rows.length, 11);
  });
}
