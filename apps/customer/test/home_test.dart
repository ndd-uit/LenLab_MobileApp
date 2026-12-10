import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';
import 'package:lenlab_customer/features/home/presentation/home_page.dart';
import 'package:lenlab_customer/features/home/presentation/widgets/home_categories.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_app.dart';
import 'package:lenlab_customer/features/products/presentation/product_detail_page.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  testWidgets(
    'API home fills four available products and refreshes independent categories',
    (tester) async {
      var productReads = 0;
      var categoryReads = 0;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/categories')) {
          categoryReads++;
          return http.Response(
            jsonEncode([
              {
                'id': 'empty',
                'name': 'Danh mục chưa có sản phẩm',
                'icon': 'flowers',
              },
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        productReads++;
        return http.Response(
          jsonEncode({
            'data': [
              for (var index = 0; index < 5; index++)
                {
                  'id': 'p$index',
                  'name': 'Product $index',
                  'price': 100,
                  'status': 'active',
                  'categories': {'name': 'Clothes', 'icon': 'fashion'},
                  'product_variants': [
                    {
                      'name': 'Standard',
                      'price': 100,
                      'stock': index == 0 ? 0 : 2,
                    },
                  ],
                },
            ],
            'total': 5,
          }),
          200,
        );
      });
      addTearDown(client.close);
      final store = LenlabStore(
        repository: ApiLenlabRepository(
          client: client,
          baseUrl: 'https://test.invalid/api',
        ),
      );
      addTearDown(store.dispose);
      await tester.pumpWidget(
        CustomerScope(
          store: store,
          child: MaterialApp(theme: P2.theme(), home: const HomePage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Danh mục chưa có sản phẩm'), findsOneWidget);
      expect(find.byKey(const ValueKey('home-product-p0')), findsNothing);
      for (var index = 1; index < 5; index++) {
        expect(find.byKey(ValueKey('home-product-p$index')), findsOneWidget);
      }
      final refresh = tester
          .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
          .show();
      await tester.pumpAndSettle();
      await refresh;
      expect(productReads, 2);
      expect(categoryReads, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('footer links open the destinations named by their labels', (
    tester,
  ) async {
    await tester.pumpWidget(CustomerApp());
    await tester.pumpAndSettle();
    final footer = find.byKey(const ValueKey('home-footer'));
    for (final (label, route) in [
      ('Về chúng tôi', '/about'),
      ('Sản phẩm', '/products'),
      ('Câu hỏi thường gặp', '/faq'),
      ('Hướng dẫn chọn size', '/size-guide'),
      ('Liên hệ', '/live-support'),
    ]) {
      final link = find.descendant(of: footer, matching: find.text(label));
      await tester.ensureVisible(link);
      await tester.tap(link);
      await tester.pumpAndSettle();
      final screen = tester.element(find.byType(Scaffold).last);
      expect(ModalRoute.of(screen)?.settings.name, route);
      Navigator.of(screen).pop();
      await tester.pumpAndSettle();
    }
    for (final label in ['Chính sách đổi trả', 'Bảo mật thông tin']) {
      expect(
        find.descendant(of: footer, matching: find.text(label)),
        findsNothing,
      );
    }
  });

  testWidgets('API home categories stay on one row and scroll horizontally', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const names = [
      'Thời trang',
      'Nguyên phụ liệu',
      'Đồ trang trí',
      'Thú bông len',
    ];
    final client = MockClient(
      (request) async => http.Response(
        request.url.path.endsWith('/categories')
            ? jsonEncode([
                for (final name in names)
                  {'id': name, 'name': name, 'icon': 'fashion'},
              ])
            : jsonEncode({
                'data': [
                  for (final name in names)
                    {
                      'id': name,
                      'name': name,
                      'price': 100,
                      'categories': {'name': name},
                    },
                ],
                'total': names.length,
              }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    addTearDown(client.close);
    final store = LenlabStore(
      repository: ApiLenlabRepository(
        client: client,
        baseUrl: 'https://test.invalid/api',
      ),
    );
    addTearDown(store.dispose);
    await tester.pumpWidget(
      CustomerScope(
        store: store,
        child: MaterialApp(
          home: const Scaffold(
            body: SingleChildScrollView(child: HomeContent()),
          ),
          routes: {
            '/products': (context) => Scaffold(
              body: Text(
                'Danh mục: ${ModalRoute.of(context)!.settings.arguments}',
              ),
            ),
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final row = find.byKey(const ValueKey('home-api-categories'));
    expect(find.text('Danh mục'), findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.byType(P2Asset)),
      findsWidgets,
    );
    Finder category(String name) =>
        find.descendant(of: row, matching: find.text(name));
    final last = category(names.last);
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: row, matching: find.byType(Scrollable)),
        )
        .position;
    final firstLabelY = tester.getCenter(category(names.first)).dy;
    expect(last.hitTestable(), findsNothing);
    final dragDistance = position.maxScrollExtent + 64;
    await tester.drag(row, Offset(-dragDistance, 0));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    expect(tester.getRect(row).contains(tester.getCenter(last)), isTrue);
    expect(tester.getCenter(last).dy, firstLabelY);
    await tester.drag(
      row,
      Offset(dragDistance, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(position.pixels, 0);
    await tester.drag(
      row,
      Offset(-dragDistance, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(row).contains(tester.getCenter(last)), isTrue);
    await tester.tap(find.ancestor(of: last, matching: find.byType(InkWell)));
    await tester.pumpAndSettle();
    expect(find.text('Danh mục: Thú bông len'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [360.0, 390.0, 430.0]) {
    testWidgets(
      'home $width with 120% text scrolls through campaign and footer',
      (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(CustomerApp());
        await tester.pumpAndSettle();
        expect(find.text('BEST SELLER'), findsOneWidget);
        expect(find.text('-20%'), findsOneWidget);
        await tester.ensureVisible(find.byKey(const ValueKey('home-campaign')));
        await tester.pumpAndSettle();
        expect(find.text('Giảm 15% cho đơn hàng đầu tiên.'), findsOneWidget);
        await tester.ensureVisible(
          find.text('© ${DateTime.now().year} LENLAB. All rights reserved.'),
        );
        await tester.pumpAndSettle();
        expect(find.text('KHÁM PHÁ'), findsOneWidget);
        expect(find.text('HỖ TRỢ'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('header opens drawer and product search; account opens login', (
    tester,
  ) async {
    await tester.pumpWidget(
      CustomerApp(
        store: LenlabStore(
          repository: MockLenlabRepository(latency: Duration.zero),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mở menu'));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
    final products = find.descendant(
      of: find.byType(Drawer),
      matching: find.text('Sản phẩm'),
    );
    await tester.tap(products);
    await tester.pumpAndSettle();
    expect(find.text('Thú Bông Cừu Handmade Size L'), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isFalse,
    );
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    final search = find.byTooltip('Tìm kiếm sản phẩm');
    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(find.text('Thú Bông Cừu Handmade Size L'), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    expect(tester.testTextInput.isVisible, isTrue);
    tester.testTextInput.enterText('từ khóa không khớp');
    await tester.pumpAndSettle();
    expect(find.text('Không có kết quả'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tài khoản'));
    await tester.pumpAndSettle();
    expect(find.text('Chào mừng bạn trở lại!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'featured card carries the same product name and price into details',
    (tester) async {
      await tester.pumpWidget(CustomerApp());
      await tester.pumpAndSettle();
      final featured = find.text('Áo Len Cổ Lọ Handknit');
      await tester.ensureVisible(featured);
      await tester.tap(featured);
      await tester.pumpAndSettle();
      expect(find.text('Áo Len Cổ Lọ Handknit'), findsOneWidget);
      expect(
        tester
            .widget<ProductDetailPage>(find.byType(ProductDetailPage))
            .product
            .price,
        850000,
      );
      expect(find.text('850.000₫'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'social link reports missing destination without guessing a URL',
    (tester) async {
      await tester.pumpWidget(CustomerApp());
      await tester.pumpAndSettle();
      final facebook = find.byTooltip('Facebook');
      await tester.ensureVisible(facebook);
      await tester.tap(facebook);
      await tester.pumpAndSettle();
      expect(find.text('Kênh Facebook'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('home category opens the matching catalog filter', (
    tester,
  ) async {
    await tester.pumpWidget(
      CustomerApp(
        store: LenlabStore(
          repository: MockLenlabRepository(latency: Duration.zero),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final category = find.descendant(
      of: find.byType(HomeCategories),
      matching: find.text('Nguyên phụ liệu'),
    );
    await tester.ensureVisible(category);
    await tester.tap(category);
    await tester.pumpAndSettle();
    expect(find.text('Combo Len Sợi Loang Màu Pastel'), findsOneWidget);
    expect(find.text('Thú Bông Cừu Handmade Size L'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
