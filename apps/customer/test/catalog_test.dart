import 'package:lenlab_customer/features/catalog/presentation/widgets/catalog_product_card.dart';
import 'package:lenlab_customer/features/catalog/presentation/widgets/catalog_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_app.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  testWidgets(
    'load more ends on the last partial batch and search resets the batch',
    (tester) async {
      final repo = MockLenlabRepository(latency: Duration.zero);
      final store = LenlabStore(repository: repo);
      addTearDown(store.dispose);
      repo.catalog.removeRange(8, repo.catalog.length);
      for (final product in repo.catalog) {
        product.published = true;
        product.stock = 5;
      }
      await tester.pumpWidget(
        CustomerApp(initialRoute: '/products', store: store),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CatalogProductCard), findsNWidgets(6));
      expect(find.text('Đang hiển thị 6/8 sản phẩm'), findsOneWidget);
      final more = find.byKey(const ValueKey('catalog-load-more'));
      await tester.ensureVisible(more);
      await tester.tap(more);
      await tester.pumpAndSettle();
      final ids = tester
          .widgetList<CatalogProductCard>(find.byType(CatalogProductCard))
          .map((card) => card.product.id)
          .toList();
      expect(ids.length, 8);
      expect(ids.toSet().length, 8);
      expect(more, findsNothing);
      expect(find.text('Đã hiển thị tất cả 8 sản phẩm'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('catalog-search')));
      await tester.enterText(
        find.byKey(const ValueKey('catalog-search')),
        repo.catalog.first.name,
      );
      await tester.pumpAndSettle();
      expect(find.byType(CatalogProductCard), findsOneWidget);
      expect(more, findsNothing);
      await tester.tap(find.byTooltip('Xóa tìm kiếm'));
      await tester.pumpAndSettle();
      expect(find.byType(CatalogProductCard), findsNWidgets(6));
      expect(more, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('sold-out products are excluded from cards, counts and search', (
    tester,
  ) async {
    final repo = MockLenlabRepository(latency: Duration.zero);
    final soldOut = repo.catalog.first..stock = 0;
    final available = repo.catalog[1];
    final store = LenlabStore(repository: repo);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      CustomerApp(initialRoute: '/products', store: store),
    );
    await tester.pumpAndSettle();
    final expected = repo.catalog
        .where((p) => p.published && p.stock > 0)
        .length;
    expect(find.text('Hiển thị $expected sản phẩm'), findsOneWidget);
    expect(find.text(soldOut.name), findsNothing);
    expect(find.text(available.name), findsOneWidget);
    await tester.enterText(find.byType(TextField), soldOut.name);
    await tester.pumpAndSettle();
    expect(find.byType(CatalogProductCard), findsNothing);
    expect(find.text('Không có kết quả'), findsOneWidget);
    await tester.enterText(find.byType(TextField), available.name);
    await tester.pumpAndSettle();
    expect(find.byType(CatalogProductCard), findsOneWidget);
    final productTitle = find.descendant(
      of: find.byType(CatalogProductCard),
      matching: find.text(available.name),
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(productTitle);
    await tester.tap(productTitle);
    await tester.pumpAndSettle();
    expect(find.text('Không tìm thấy sản phẩm'), findsNothing);
    expect(find.text('Mô tả sản phẩm'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [360.0, 390.0, 430.0]) {
    testWidgets(
      'card prices align at $width with large text and an old price',
      (tester) async {
        tester.view.physicalSize = Size(width, 929);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          CustomerApp(
            initialRoute: '/products',
            store: LenlabStore(
              repository: MockLenlabRepository(latency: Duration.zero),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final cards = find.byType(CatalogProductCard);
        Finder price(Finder card) => find.descendant(
          of: card,
          matching: find.text(
            money(tester.widget<CatalogProductCard>(card).product.price),
          ),
        );
        final left = price(cards.at(0));
        final right = price(cards.at(1));
        expect(
          tester.getTopLeft(left).dy,
          closeTo(tester.getTopLeft(right).dy, .1),
        );
        expect(
          tester.getTopLeft(left).dx,
          closeTo(tester.getTopLeft(cards.at(0)).dx, .1),
        );
        expect(
          find.descendant(of: cards, matching: find.byType(IconButton)),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'load more appends without replacing cards or jumping, sort resets visible count',
    (tester) async {
      tester.view.physicalSize = const Size(390, 895);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        CustomerApp(
          initialRoute: '/products',
          store: LenlabStore(
            repository: MockLenlabRepository(
              latency: const Duration(milliseconds: 500),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(CatalogLoading), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(CatalogProductCard), findsNWidgets(6));
      final firstIds = tester
          .widgetList<CatalogProductCard>(find.byType(CatalogProductCard))
          .map((card) => card.product.id)
          .toList();
      expect(find.byTooltip('Trang sau'), findsNothing);
      expect(find.byTooltip('Trang trước'), findsNothing);
      await tester.ensureVisible(
        find.byKey(const ValueKey('catalog-load-more')),
      );
      final position = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('catalog-scroll')),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      final offset = position.pixels;
      await tester.tap(find.byKey(const ValueKey('catalog-load-more')));
      await tester.pumpAndSettle();
      expect(find.byType(CatalogProductCard), findsNWidgets(12));
      final appendedIds = tester
          .widgetList<CatalogProductCard>(find.byType(CatalogProductCard))
          .map((card) => card.product.id)
          .toList();
      expect(appendedIds.take(6), firstIds);
      expect(appendedIds[6], 'merino');
      expect(appendedIds.toSet().length, 12);
      expect(position.pixels, closeTo(offset, 1));
      await tester.ensureVisible(find.byTooltip('Sắp xếp'));
      await tester.tap(find.byTooltip('Sắp xếp'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<String>, 'Giá tăng dần'),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<CatalogProductCard>(find.byType(CatalogProductCard))
            .first
            .product
            .id,
        'carrot',
      );
      expect(find.byType(CatalogProductCard), findsNWidgets(6));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'category sheet, empty reset and keyboard search preserve usable controls',
    (tester) async {
      tester.view.physicalSize = const Size(360, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        CustomerApp(
          initialRoute: '/products',
          store: LenlabStore(
            repository: MockLenlabRepository(latency: Duration.zero),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lọc'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Nguyên phụ liệu'));
      await tester.pumpAndSettle();
      expect(find.byType(CatalogProductCard), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.enterText(find.byType(TextField), 'không tồn tại');
      await tester.pumpAndSettle();
      expect(find.text('Không có kết quả'), findsOneWidget);
      await tester.ensureVisible(find.text('Xóa bộ lọc'));
      await tester.tap(find.text('Xóa bộ lọc'));
      await tester.pumpAndSettle();
      expect(find.byType(CatalogProductCard), findsNWidgets(6));
      expect(tester.takeException(), isNull);
    },
  );
}
