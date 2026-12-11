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
  int reads = 0, sends = 0;
  Completer<void>? wait;
  bool fail = false;
  bool olderAvailable = false;
  bool failOlder = false;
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
        if (failOlder) throw const RepositoryException('Không thể tải tin cũ');
        olderAvailable = false;
        return {
          'messages': [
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
    if (wait != null) await wait!.future;
    if (fail) throw const RepositoryException('Gemini chưa trả lời được');
    rows.add({
      'id': 'user-$sends',
      'sender_type': 'user',
      'content': (body as Map)['message'],
    });
    rows.add({
      'id': 'bot-$sends',
      'sender_type': 'bot',
      'content': 'Mũ xanh còn hàng.',
      'products': [suggestion],
    });
    return {'messages': rows.sublist(rows.length - 2)};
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
      await tester.tap(find.text('Xem tin cũ'));
      await tester.pumpAndSettle();
      expect(find.text('Không thể tải tin cũ'), findsOneWidget);
      expect(find.text('Bạn có thể xem mũ xanh.'), findsOneWidget);
      api.failOlder = false;
      await tester.tap(find.text('Xem tin cũ'));
      await tester.pumpAndSettle();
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
      expect(find.text('Từ 66.000₫'), findsOneWidget);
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
      expect(find.text('Trợ lý đang trả lời…'), findsOneWidget);
      api.wait!.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, 'Màu nào?');
      expect(find.text('Gemini chưa trả lời được'), findsOneWidget);
      expect(find.text('Mũ len xanh'), findsOneWidget);
      api.fail = false;
      api.wait = null;
      await tester.tap(find.byTooltip('Gửi'));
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
