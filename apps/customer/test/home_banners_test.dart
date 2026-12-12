import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/home/presentation/widgets/api_banners.dart';
import 'package:lenlab_customer/features/home/presentation/widgets/home_hero.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  testWidgets('rotates banners after five seconds and allows manual dragging', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = LenlabStore();
    addTearDown(store.dispose);
    final result = Completer<List<dynamic>>();
    await tester.pumpWidget(
      CustomerScope(
        store: store,
        child: MaterialApp(
          routes: {
            '/vouchers': (_) => const Scaffold(body: Text('Voucher route')),
          },
          home: Scaffold(
            body: SingleChildScrollView(
              child: ApiBanners(loadBanners: () => result.future),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(HomeHero), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    result.complete([
      {
        'title': 'Ảnh chính',
        'image': 'https://example.test/hero.jpg',
        'link': '/vouchers',
      },
      {'title': 'Ảnh phụ', 'image': 'https://example.test/other.jpg'},
    ]);
    await tester.pumpAndSettle();
    final main = tester.widget<HomeHero>(find.byType(HomeHero));
    expect(main.imageUrl, 'https://example.test/hero.jpg');
    expect(main.imageLabel, 'Ảnh chính');
    expect(find.byType(Card), findsNothing);
    expect(find.byTooltip('Banner tiếp theo'), findsNothing);
    expect(find.byTooltip('Banner trước'), findsNothing);
    // Paging controls overlay the image, without adding space below it.
    final imageRect = tester.getRect(find.byType(PageView));
    final dotsRect = tester.getRect(find.byTooltip('Xem banner 1'));
    void checkDots() {
      final first = tester.getRect(find.byKey(const ValueKey('banner-dot-0')));
      final second = tester.getRect(find.byKey(const ValueKey('banner-dot-1')));
      expect(second.left - first.right, closeTo(8, .01));
      expect(
        (first.left + second.right) / 2,
        closeTo(imageRect.center.dx, .01),
      );
    }

    checkDots();
    expect(imageRect.contains(dotsRect.topLeft), isTrue);
    expect(dotsRect.bottom, lessThanOrEqualTo(imageRect.bottom));
    await tester.pump(const Duration(seconds: 4));
    await tester.drag(
      find.byType(PageView),
      const Offset(-310, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<HomeHero>(find.byType(HomeHero)).imageLabel,
      'Ảnh phụ',
    );
    await tester.pump(const Duration(seconds: 4));
    expect(
      tester.widget<HomeHero>(find.byType(HomeHero)).imageLabel,
      'Ảnh phụ',
    );
    checkDots();
    final pager = tester.widget<PageView>(find.byType(PageView));
    final lastPage = pager.controller!.page!;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    // The first image arrives from the next page, like a normal forward slide.
    expect(pager.controller!.page, greaterThan(lastPage));
    expect(pager.controller!.page, lessThan(lastPage + 1));
    await tester.pumpAndSettle();
    expect(
      tester.widget<HomeHero>(find.byType(HomeHero)).imageLabel,
      'Ảnh chính',
    );
    await tester.drag(
      find.byType(PageView),
      const Offset(310, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(pager.controller!.page, lastPage);
    expect(
      tester.widget<HomeHero>(find.byType(HomeHero)).imageLabel,
      'Ảnh phụ',
    );
    await tester.drag(
      find.byType(PageView),
      const Offset(-310, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<HomeHero>(find.byType(HomeHero)).imageLabel,
      'Ảnh chính',
    );
    await tester.tap(find.text('Xem thêm'));
    await tester.pumpAndSettle();
    expect(find.text('Voucher route'), findsOneWidget);
  });

  testWidgets('a single published banner needs no paging controls', (
    tester,
  ) async {
    final store = LenlabStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      CustomerScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: ApiBanners(
              loadBanners: () async => [
                {'image': 'https://example.test/only.jpg'},
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<HomeHero>(find.byType(HomeHero)).imageUrl,
      'https://example.test/only.jpg',
    );
    final remote = find.byKey(const ValueKey('https://example.test/only.jpg'));
    final frameBuilder = tester.widget<Image>(remote).frameBuilder!;
    const loaded = SizedBox();
    final fallback = frameBuilder(tester.element(remote), loaded, null, false);
    expect(fallback, isA<ColoredBox>());
    expect(
      frameBuilder(tester.element(remote), loaded, 0, false),
      same(loaded),
    );
    expect(find.byType(PageView), findsNothing);
    expect(find.text('Xem thêm'), findsNothing);
  });

  testWidgets('an unavailable banner feed shows an error and allows retry', (
    tester,
  ) async {
    final store = LenlabStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      CustomerScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ApiBanners(
                loadBanners: () async => throw StateError('offline'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HomeHero), findsNothing);
    expect(find.text('Không thể tải banner'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
    expect(find.byType(Card), findsNothing);
  });
}
