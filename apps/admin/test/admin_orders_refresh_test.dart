import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/data/admin_api.dart';
import 'package:lenlab_admin/features/orders/data/api_admin_orders_source.dart';
import 'package:lenlab_admin/features/orders/presentation/admin_orders_content.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

Map<String, dynamic> order(int id, {String? name}) => {
  'order_code': 'ORD-$id',
  'display_code': 'LEN-${id.toString().padLeft(6, '0')}',
  'recipient_name': name ?? 'Buyer $id',
  'total_amount': 100000,
  'status': 'pending',
  'payment_method': 'cod',
  'payment_status': 'cod',
};
http.Response response(
  List<Map<String, dynamic>> rows, {
  int page = 1,
  int? total,
}) => http.Response(
  jsonEncode({'data': rows, 'page': page, 'total': total ?? rows.length}),
  200,
);

Widget host(
  ApiAdminOrdersSource source, {
  GlobalKey<NavigatorState>? navigator,
  ScrollController? scroll,
}) => MaterialApp(
  navigatorKey: navigator,
  theme: P2.theme(admin: true),
  home: Scaffold(
    body: SingleChildScrollView(
      controller: scroll,
      padding: const EdgeInsets.all(24),
      child: AdminOrdersContent(source: source),
    ),
  ),
);
void cleanup(WidgetTester tester, ApiAdminOrdersSource source, AdminApi api) {
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    source.dispose();
    api.dispose();
    await tester.binding.setSurfaceSize(null);
  });
}

void main() {
  testWidgets(
    'poll preserves page, filters, scroll and selections; errors retain rows and recover',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      var rows = List.generate(21, (i) => order(i + 1));
      var fail = false;
      Completer<http.Response>? gate;
      final calls = <Map<String, String>>[];
      final api = AdminApi(
        client: MockClient((request) async {
          expectSync(request.method, 'GET');
          calls.add(request.url.queryParameters);
          if (gate != null) return gate!.future;
          if (fail) return http.Response('{"message":"offline"}', 503);
          final page = int.parse(request.url.queryParameters['page']!);
          return response(
            rows.skip((page - 1) * 10).take(10).toList(),
            page: page,
            total: rows.length,
          );
        }),
      )..token = 'session';
      final source = ApiAdminOrdersSource(api);
      cleanup(tester, source, api);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(host(source, scroll: scroll));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('orders-search')),
        'Buyer',
      );
      await tester.pumpAndSettle();
      for (final entry in [
        ('orders-status', 'Chờ duyệt'),
        ('orders-payment', 'COD'),
      ]) {
        await tester.tap(find.byKey(ValueKey(entry.$1)));
        await tester.pumpAndSettle();
        await tester.tap(
          find
              .descendant(
                of: find.byType(MenuItemButton),
                matching: find.text(entry.$2),
              )
              .last,
        );
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.byTooltip('Trang 2'));
      await tester.tap(find.byTooltip('Trang 2'));
      await tester.pumpAndSettle();
      final selected = find.byKey(const ValueKey('select-order-ORD-11'));
      await tester.ensureVisible(selected);
      await tester.tap(selected);
      await tester.pumpAndSettle();
      final before = scroll.offset;
      gate = Completer<http.Response>();
      await tester.pump(const Duration(seconds: 6));
      final count = calls.length;
      await tester.pump(const Duration(seconds: 12));
      expect(
        calls.length,
        count,
        reason: 'Only one background request at a time',
      );
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(tester.widget<Checkbox>(selected).onChanged, isNotNull);
      rows = [order(100), ...rows];
      final pending = gate!;
      gate = null;
      pending.complete(
        response(rows.skip(10).take(10).toList(), page: 2, total: rows.length),
      );
      await tester.pumpAndSettle();
      expect(calls.last, containsPair('page', '2'));
      expect(calls.last, containsPair('q', 'Buyer'));
      expect(calls.last, containsPair('status', 'pending'));
      expect(calls.last, containsPair('payment', 'cod'));
      expect(find.text('Hiển thị 11-20 trong số 22 đơn hàng'), findsOneWidget);
      expect(find.byKey(const ValueKey('select-order-ORD-10')), findsOneWidget);
      expect(tester.widget<Checkbox>(selected).value, isTrue);
      expect(find.text('Đã chọn 1 đơn'), findsOneWidget);
      expect(scroll.offset, before);
      fail = true;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(
        find.text('Chưa thể tự cập nhật. Đang giữ danh sách đã tải.'),
        findsOneWidget,
      );
      expect(tester.widget<Checkbox>(selected).value, isTrue);
      expect(find.text('Không thể tải danh sách đơn hàng'), findsNothing);
      fail = false;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(
        find.text('Chưa thể tự cập nhật. Đang giữ danh sách đã tải.'),
        findsNothing,
      );
    },
  );

  testWidgets('stale background response cannot overwrite a new search', (
    tester,
  ) async {
    final gate = Completer<http.Response>();
    var calls = 0;
    final api = AdminApi(
      client: MockClient((request) async {
        calls++;
        if (request.url.queryParameters['q'] == 'New')
          return response([order(2, name: 'New buyer')]);
        if (calls > 1) return gate.future;
        return response([order(1, name: 'Old buyer')]);
      }),
    )..token = 'session';
    final source = ApiAdminOrdersSource(api);
    cleanup(tester, source, api);
    await tester.pumpWidget(host(source));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.enterText(find.byKey(const ValueKey('orders-search')), 'New');
    await tester.pump(const Duration(milliseconds: 251));
    await tester.pumpAndSettle();
    gate.complete(response([order(3, name: 'Stale buyer')]));
    await tester.pumpAndSettle();
    expect(find.text('New buyer'), findsOneWidget);
    expect(find.text('Stale buyer'), findsNothing);
  });

  testWidgets(
    'pauses behind another route and hidden tab, refreshes on return, cancels on disposal',
    (tester) async {
      var calls = 0;
      final api = AdminApi(
        client: MockClient((_) async {
          calls++;
          return response([order(calls)]);
        }),
      )..token = 'session';
      final source = ApiAdminOrdersSource(api);
      cleanup(tester, source, api);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(host(source, navigator: navigator));
      await tester.pumpAndSettle();
      final first = calls;
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Other page')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 12));
      expect(calls, first);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(calls, first + 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(const Duration(seconds: 12));
      expect(calls, first + 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(calls, first + 2);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 12));
      expect(calls, first + 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('old source response is ignored after switching session/source', (
    tester,
  ) async {
    final gate = Completer<http.Response>();
    var calls = 0;
    final oldApi = AdminApi(
      client: MockClient(
        (_) async => ++calls == 1
            ? response([order(1, name: 'Old account')])
            : gate.future,
      ),
    )..token = 'old';
    final newApi = AdminApi(
      client: MockClient(
        (_) async => response([order(2, name: 'New account')]),
      ),
    )..token = 'new';
    final oldSource = ApiAdminOrdersSource(oldApi),
        newSource = ApiAdminOrdersSource(newApi);
    cleanup(tester, oldSource, oldApi);
    addTearDown(() {
      newSource.dispose();
      newApi.dispose();
    });
    await tester.pumpWidget(host(oldSource));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpWidget(host(newSource));
    await tester.pumpAndSettle();
    gate.complete(response([order(3, name: 'Stale old account')]));
    await tester.pumpAndSettle();
    expect(find.text('New account'), findsOneWidget);
    expect(find.text('Stale old account'), findsNothing);
  });
}
