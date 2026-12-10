import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/app/admin_scope.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/banners/admin_banners_content.dart';

import 'support/admin_test_session.dart';

class BannerOrderApi extends AdminApi {
  final rows = <Map<String, dynamic>>[
    for (var i = 0; i < 3; i++)
      {
        'id': ['a', 'b', 'c'][i],
        'title': ['First', 'Hidden', 'Last'][i],
        'image': '',
        'sort_order': i,
        'is_active': i != 1,
      },
  ];
  final writes = <Map<String, dynamic>>[];
  Completer<void>? gate;
  bool fail = false;
  int reads = 0;
  @override
  Future<List<dynamic>> all(String resource) async {
    expectSync(resource, 'banners');
    reads++;
    return [for (final row in rows) Map<String, dynamic>.from(row)];
  }

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
  }) async {
    expectSync(path, '/admin/manage/banners/reorder');
    expectSync(method, 'PATCH');
    final data = Map<String, dynamic>.from(body as Map);
    writes.add(data);
    if (gate != null) await gate!.future;
    if (fail)
      throw StateError(
        'Danh sách banner đã thay đổi. Hãy tải lại rồi sắp xếp.',
      );
    for (final (index, id) in (data['ids'] as List).indexed) {
      rows.singleWhere((r) => r['id'] == id)['sort_order'] = index;
    }
    return {'success': true};
  }
}

Future<void> mountBanners(WidgetTester t, BannerOrderApi api) async {
  t.view.physicalSize = const Size(1280, 850);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  api.token = 'test';
  await t.pumpWidget(
    AdminScope(
      session: await createSession(),
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: AdminBannersContent(api: api),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

List<String> visibleOrder(WidgetTester t) => ['a', 'b', 'c']
  ..sort(
    (a, b) => t
        .getTopLeft(find.byKey(ValueKey('banner-row-$a')))
        .dy
        .compareTo(t.getTopLeft(find.byKey(ValueKey('banner-row-$b'))).dy),
  );
Future<void> dragBanner(
  WidgetTester t,
  String from,
  String to, {
  bool down = false,
}) async {
  final start = t.getCenter(find.byKey(ValueKey('banner-drag-$from')));
  final row = t.getRect(find.byKey(ValueKey('banner-row-$to')));
  final target = Offset(start.dx, down ? row.bottom + 10 : row.top - 10);
  final gesture = await t.startGesture(start);
  await t.pump();
  await gesture.moveBy(const Offset(0, -10));
  await t.pump();
  for (var i = 1; i <= 12; i++) {
    await gesture.moveTo(Offset.lerp(start, target, i / 12)!);
    await t.pump(const Duration(milliseconds: 32));
  }
  await t.pump(const Duration(milliseconds: 500));
  await gesture.up();
  await t.pumpAndSettle();
}

void main() {
  testWidgets('dragging up and down saves the full order and survives reload', (
    t,
  ) async {
    final api = BannerOrderApi();
    addTearDown(api.dispose);
    await mountBanners(t, api);
    await dragBanner(t, 'c', 'a');
    expect(visibleOrder(t), ['c', 'a', 'b']);
    expect(api.writes.single['ids'], ['c', 'a', 'b']);
    expect(api.writes.single['expected'], [
      {'id': 'a', 'sort_order': 0},
      {'id': 'b', 'sort_order': 1},
      {'id': 'c', 'sort_order': 2},
    ]);
    expect(find.text('Banner chính · Vị trí 1'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await mountBanners(t, api);
    expect(visibleOrder(t), ['c', 'a', 'b']);
    await dragBanner(t, 'c', 'b', down: true);
    expect(visibleOrder(t), ['a', 'b', 'c']);
    expect(api.writes.last['ids'], ['a', 'b', 'c']);
    expect(t.takeException(), isNull);
  });
  testWidgets('saving disables edits and duplicate reorder dispatches', (
    t,
  ) async {
    final api = BannerOrderApi()..gate = Completer<void>();
    addTearDown(api.dispose);
    await mountBanners(t, api);
    t
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorderItem!(2, 0);
    await t.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Thêm banner'),
          )
          .onPressed,
      isNull,
    );
    for (final listener in t.widgetList<ReorderableDragStartListener>(
      find.byType(ReorderableDragStartListener),
    )) {
      expect(listener.enabled, isFalse);
    }
    t
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorderItem!(1, 0);
    await t.pump();
    expect(api.writes.length, 1);
    api.gate!.complete();
    await t.pumpAndSettle();
    expect(find.text('Đã lưu thứ tự banner.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('a failed save reloads the actual order and can retry', (
    t,
  ) async {
    final api = BannerOrderApi()..fail = true;
    addTearDown(api.dispose);
    await mountBanners(t, api);
    t
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorderItem!(2, 0);
    await t.pumpAndSettle();
    expect(visibleOrder(t), ['a', 'b', 'c']);
    expect(api.reads, 2);
    expect(
      find.textContaining('Danh sách banner đã thay đổi.'),
      findsOneWidget,
    );
    api.fail = false;
    t
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorderItem!(2, 0);
    await t.pumpAndSettle();
    expect(visibleOrder(t), ['c', 'a', 'b']);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'keyboard arrows reorder a focused handle and a hidden first banner is not main',
    (t) async {
      final api = BannerOrderApi();
      addTearDown(api.dispose);
      await mountBanners(t, api);
      final handle = find.byKey(const ValueKey('banner-drag-b'));
      Focus.of(t.element(handle)).requestFocus();
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await t.pumpAndSettle();
      expect(visibleOrder(t), ['b', 'a', 'c']);
      expect(find.text('Banner chính · Vị trí 2'), findsOneWidget);
      expect(find.text('Đang ẩn · Vị trí 1'), findsOneWidget);
      expect(api.writes.single['ids'], ['b', 'a', 'c']);
      expect(t.takeException(), isNull);
    },
  );
}
