import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/community/presentation/chat_page.dart';
import 'package:lenlab_customer/shared/data/customer_api.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

const suggestion = {
  'id': 'hat',
  'name': 'Mũ len xanh',
  'price': 66000,
  'maxPrice': 80000,
  'image': '',
  'category': 'Thời trang',
  'variants': [
    {'name': 'Xanh', 'price': 66000, 'stock': 4},
    {'name': 'Be', 'price': 80000, 'stock': 2},
  ],
};

class ChatbotApi extends CustomerApi {
  ChatbotApi(super.store);
  final rows = <Map<String, dynamic>>[
    {'id': 'old', 'sender_type': 'user', 'content': 'Tìm mũ len'},
    {
      'id': 'bot',
      'sender_type': 'bot',
      'content': 'Bạn có thể xem mũ xanh.',
      'products': [suggestion],
    },
  ];
  int reads = 0, sends = 0, olderReads = 0;
  Completer<void>? wait;
  Completer<void>? olderWait;
  List<Map<String, dynamic>>? olderRows;
  bool fail = false;
  bool olderAvailable = false;
  bool failOlder = false;
  bool loseResponse = false;
  final requestIds = <String>[];
  final cachedReplies = <String, dynamic>{};
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
  }) async {
    expect(authenticated, isTrue);
    if (method == 'GET') {
      if (path.contains('&before=')) {
        olderReads++;
        if (olderWait != null) await olderWait!.future;
        if (failOlder) throw const RepositoryException('Không thể tải tin cũ');
        olderAvailable = false;
        return {
          'messages':
              olderRows ??
              [
                {
                  'id': 'older',
                  'sender_type': 'user',
                  'content': 'Tin nhắn từ trước',
                },
                rows.first,
              ],
          'nextCursor': null,
        };
      }
      expect(path, '/chatbot/history?page=true');
      reads++;
      return {
        'messages': List<Map<String, dynamic>>.of(rows),
        'nextCursor': olderAvailable ? 'cursor' : null,
      };
    }
    expect(path, '/chatbot/conversation');
    sends++;
    final requestId = (body as Map)['requestId'] as String;
    expect(
      requestId,
      matches(
        RegExp(
          r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
        ),
      ),
    );
    requestIds.add(requestId);
    if (cachedReplies.containsKey(requestId)) return cachedReplies[requestId];
    if (wait != null) await wait!.future;
    if (fail) throw const RepositoryException('Gemini chưa trả lời được');
    rows.add({
      'id': 'user-$sends',
      'sender_type': 'user',
      'content': body['message'],
    });
    rows.add({
      'id': 'bot-$sends',
      'sender_type': 'bot',
      'content': 'Mũ xanh còn hàng.',
      'products': [suggestion],
    });
    final response = {'messages': rows.sublist(rows.length - 2)};
    cachedReplies[requestId] = response;
    if (loseResponse) {
      loseResponse = false;
      throw const RepositoryException('Mất phản hồi sau khi đã lưu');
    }
    return response;
  }
}

Widget host(
  LenlabStore store,
  ChatbotApi api, {
  void Function(RouteSettings)? onRoute,
  double scale = 1,
}) => CustomerScope(
  store: store,
  child: MaterialApp(
    theme: P2.theme(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: ChatPage(api: api),
    onGenerateRoute: (settings) {
      onRoute?.call(settings);
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Chi tiết sản phẩm hiện tại')),
        ),
      );
    },
  ),
);

void main() {
  testWidgets(
    'replayed response already present in reloaded history is deduplicated',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LenlabStore()..signedIn = true;
      addTearDown(store.dispose);
      final api = ChatbotApi(store)..loseResponse = true;
      await tester.pumpWidget(host(store, api));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Màu nào?');
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tải lại'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Gửi'));
      await tester.pumpAndSettle();
      expect(api.requestIds[0], api.requestIds[1]);
      expect(api.rows.length, 4);
      expect(find.text('Mũ xanh còn hàng.'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is SelectableText && w.data == 'Màu nào?',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'lost response retry reuses request id and does not append duplicate messages',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LenlabStore()..signedIn = true;
      addTearDown(store.dispose);
      final api = ChatbotApi(store)..loseResponse = true;
      await tester.pumpWidget(host(store, api));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Màu nào?');
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi'));
      await tester.pumpAndSettle();
      expect(find.text('Mất phản hồi sau khi đã lưu'), findsOneWidget);
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(api.requestIds[0], api.requestIds[1]);
      expect(api.rows.length, 4);
      expect(find.text('Mũ xanh còn hàng.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Thêm lựa chọn khác');
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi'));
      await tester.pumpAndSettle();
      expect(api.requestIds.last, isNot(api.requestIds.first));
      expect(api.rows.length, 6);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'older pages keep the same visible message position with variable heights and in-flight scrolling',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LenlabStore()..signedIn = true;
      addTearDown(store.dispose);
      final api = ChatbotApi(store)
        ..olderAvailable = true
        ..olderWait = Completer<void>()
        ..olderRows = [
          for (var i = 0; i < 11; i++)
            {
              'id': 'earlier-$i',
              'sender_type': i.isEven ? 'bot' : 'user',
              'content':
                  'Tin cũ $i: ${'Nội dung dài cần xuống dòng. ' * (i % 5 + 1)}',
              if (i == 6) 'products': [suggestion],
            },
        ];
      api.rows
        ..clear()
        ..addAll([
          for (var i = 0; i < 30; i++)
            {
              'id': 'recent-$i',
              'sender_type': i.isEven ? 'bot' : 'user',
              'content':
                  'Tin hiện có $i: ${'Chiều cao khác nhau. ' * (i % 4 + 1)}',
              if (i == 0 || i == 15) 'products': [suggestion],
            },
        ]);
      await tester.pumpWidget(host(store, api));
      await tester.pumpAndSettle();
      final list = find.byKey(const ValueKey('customer-chat-messages'));
      final scrollable = find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.text('Xem tin cũ'),
        -450,
        scrollable: scrollable,
        maxScrolls: 50,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem tin cũ'));
      await tester.pump();
      // A response must not restore the position from before this user's scroll.
      await tester.timedDrag(
        list,
        const Offset(0, -70),
        const Duration(milliseconds: 700),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final visible =
          [
            for (var i = 0; i < 30; i++)
              find.byKey(ValueKey('chat-message-recent-$i')),
          ].where((finder) => finder.evaluate().isNotEmpty).where((finder) {
            final y = tester.getTopLeft(finder).dy;
            return y >= 100 && y < 650;
          }).toList();
      expect(visible, isNotEmpty);
      final anchor = visible.first;
      final y = tester.getTopLeft(anchor).dy;
      final offset = tester.widget<CustomScrollView>(list).controller!.offset;
      api.olderWait!.complete();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(anchor).dy, closeTo(y, .5));
      expect(
        tester.widget<CustomScrollView>(list).controller!.offset,
        closeTo(offset, .5),
      );
      expect(api.olderReads, 1);
      expect(find.text('Xem tin cũ'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.textContaining('Tin cũ 0:'),
        -300,
        scrollable: scrollable,
        maxScrolls: 50,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Tin cũ 0:'), findsOneWidget);
    },
  );

  testWidgets(
    'older history preserves new replies, deduplicates and retries errors',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LenlabStore()..signedIn = true;
      addTearDown(store.dispose);
      final api = ChatbotApi(store)
        ..olderAvailable = true
        ..failOlder = true;
      await tester.pumpWidget(host(store, api));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Xem tin cũ'),
        -100,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('customer-chat-messages')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem tin cũ'));
      await tester.pumpAndSettle();
      expect(find.text('Không thể tải tin cũ'), findsOneWidget);
      expect(find.text('Bạn có thể xem mũ xanh.'), findsOneWidget);
      api.failOlder = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(api.olderReads, 2);
      expect(api.reads, 1);
      expect(api.sends, 0);
      expect(find.text('Tin nhắn từ trước'), findsOneWidget);
      expect(find.text('Tìm mũ len'), findsOneWidget);
      expect(find.text('Xem tin cũ'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Màu nào?');
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi'));
      await tester.pumpAndSettle();
      expect(api.reads, 1);
      expect(api.sends, 1);
      expect(find.text('Mũ xanh còn hàng.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'history cards use shared pricing and open the exact product detail',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LenlabStore()..signedIn = true;
      addTearDown(store.dispose);
      final api = ChatbotApi(store);
      RouteSettings? route;
      await tester.pumpWidget(
        host(store, api, onRoute: (value) => route = value),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mũ len xanh'), findsOneWidget);
      expect(find.text('Từ 66.000đ'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('chat-product-hat')),
      );
      await tester.tap(find.byKey(const ValueKey('chat-product-hat')));
      await tester.pumpAndSettle();
      expect(route?.name, '/product');
      expect((route?.arguments as Product).id, 'hat');
      expect(find.text('Chi tiết sản phẩm hiện tại'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tải lại'));
      await tester.pumpAndSettle();
      expect(api.reads, 2);
      expect(find.text('Mũ len xanh'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('three cards and large text fit a narrow screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = LenlabStore()..signedIn = true;
    addTearDown(store.dispose);
    final api = ChatbotApi(store);
    api.rows.last['products'] = [
      for (var i = 0; i < 3; i++) {...suggestion, 'id': 'hat-$i'},
    ];
    await tester.pumpWidget(host(store, api, scale: 1.5));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chat-product-hat-2')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Enter sends once, retains draft on AI error and retries without losing history',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LenlabStore()..signedIn = true;
      addTearDown(store.dispose);
      final api = ChatbotApi(store)
        ..wait = Completer<void>()
        ..fail = true;
      await tester.pumpWidget(host(store, api));
      await tester.pumpAndSettle();
      final input = find.byType(TextField);
      await tester.enterText(input, 'Màu nào?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(api.sends, 1);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Trợ lý đang trả lời…'), findsOneWidget);
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      expect(find.text('Màu nào?'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.text('Trợ lý đang trả lời…'),
        ),
        findsOneWidget,
      );
      api.wait!.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, 'Màu nào?');
      expect(
        find.text(
          'Trợ lý LENLAB tạm thời chưa thể trả lời. Bạn thử lại hoặc chọn Trung tâm hỗ trợ nhé.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Gemini'), findsNothing);
      final banner = tester.widget<MaterialBanner>(find.byType(MaterialBanner));
      final contrast =
          (banner.backgroundColor!.computeLuminance() + .05) /
          (banner.contentTextStyle!.color!.computeLuminance() + .05);
      expect(contrast, greaterThanOrEqualTo(4.5));
      expect(tester.takeException(), isNull);
      expect(find.text('Mũ len xanh'), findsOneWidget);
      api.fail = false;
      api.wait = Completer<void>();
      await tester.tap(find.text('Thử lại'));
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      expect(api.sends, 2);
      api.wait!.complete();
      await tester.pumpAndSettle();
      expect(api.sends, 2);
      expect(api.reads, 1);
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      expect(find.text('Mũ xanh còn hàng.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('legacy text history and invalid product cards remain readable', (
    tester,
  ) async {
    final store = LenlabStore()..signedIn = true;
    addTearDown(store.dispose);
    final api = ChatbotApi(store);
    api.rows.last.remove('products');
    api.rows.add({
      'id': 'invalid',
      'sender_type': 'bot',
      'content': 'Thông tin cũ',
      'products': [
        {'id': 'x'},
        {...suggestion, 'variants': []},
      ],
    });
    await tester.pumpWidget(host(store, api));
    await tester.pumpAndSettle();
    expect(find.text('Thông tin cũ'), findsOneWidget);
    expect(find.text('Sản phẩm gợi ý'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
