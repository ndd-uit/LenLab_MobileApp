import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';
import 'package:lenlab_customer/features/catalog/presentation/widgets/catalog_grid.dart';
import 'package:lenlab_customer/features/catalog/presentation/widgets/catalog_product_card.dart';
import 'package:lenlab_customer/features/products/presentation/widgets/detail_related.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  for (final width in [320.0, 360.0, 390.0, 430.0]) {
    testWidgets('related arrows and swipe stay usable at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final store = LenlabStore(
        repository: MockLenlabRepository(latency: Duration.zero),
      );
      addTearDown(store.dispose);
      await tester.pumpWidget(
        CustomerScope(
          store: store,
          child: MaterialApp(
            theme: P2.theme(),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(24),
                child: DetailRelated(productId: 'merino'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      IconButton arrow(String tooltip) => tester.widget<IconButton>(
        find.byWidgetPredicate(
          (widget) => widget is IconButton && widget.tooltip == tooltip,
        ),
      );
      expect(arrow('Sản phẩm trước').onPressed, isNull);
      expect(arrow('Sản phẩm sau').onPressed, isNotNull);
      final previousButton = find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == 'Sản phẩm trước',
      );
      final nextButton = find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == 'Sản phẩm sau',
      );
      expect(
        tester.getTopLeft(previousButton).dy,
        greaterThan(
          tester.getBottomLeft(find.text('Có thể bạn cũng thích')).dy,
        ),
      );
      expect(
        tester.getCenter(previousButton).dy,
        closeTo(tester.getCenter(nextButton).dy, .1),
      );
      expect(tester.getTopLeft(previousButton).dx, closeTo(24, .1));
      expect(tester.getBottomRight(nextButton).dx, closeTo(width - 24, .1));
      await tester.tap(find.byTooltip('Sản phẩm sau'));
      await tester.pumpAndSettle();
      expect(arrow('Sản phẩm trước').onPressed, isNotNull);
      expect(arrow('Sản phẩm sau').onPressed, isNull);
      await tester.tap(find.byTooltip('Sản phẩm trước'));
      await tester.pumpAndSettle();
      expect(arrow('Sản phẩm trước').onPressed, isNull);
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      expect(arrow('Sản phẩm trước').onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    });
  }
  for (final width in [320.0, 360.0, 390.0, 430.0]) {
    testWidgets('featured prices align with long titles at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final products = [
        Product(
          id: 'long',
          name: 'Túi len handmade hoa cúc nhiều màu phiên bản mùa đông',
          price: 210000,
          image: '',
          category: '',
        ),
        Product(
          id: 'short',
          name: 'Mũ len',
          price: 66000,
          image: '',
          category: '',
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: P2.theme(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: CatalogGrid(
                children: [
                  for (final product in products)
                    CatalogProductCard.featured(product: product),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('210.000₫')).dy,
        closeTo(tester.getTopLeft(find.text('66.000₫')).dy, .1),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'related API products render and navigate using actual catalog IDs',
    (tester) async {
      final client = MockClient(
        (_) async => http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'total': 4,
              'data': [
                for (final id in ['current', 'available', 'sold-out', 'hidden'])
                  {
                    'id': id,
                    'name': id,
                    'price': 120000,
                    'status': id == 'hidden' ? 'inactive' : 'active',
                    'product_variants': [
                      {
                        'name': 'Standard',
                        'price': 120000,
                        'stock': id == 'sold-out' ? 0 : 2,
                      },
                    ],
                  },
              ],
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      addTearDown(client.close);
      final store = LenlabStore(
        repository: ApiLenlabRepository(
          client: client,
          baseUrl: 'http://test/api',
        ),
      );
      addTearDown(store.dispose);
      Object? opened;
      await tester.pumpWidget(
        CustomerScope(
          store: store,
          child: MaterialApp(
            theme: P2.theme(),
            onGenerateRoute: (settings) {
              opened = settings.arguments;
              return MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Opened product')),
              );
            },
            home: const Scaffold(body: DetailRelated(productId: 'current')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Có thể bạn cũng thích'), findsOneWidget);
      expect(find.byType(CatalogProductCard), findsOneWidget);
      final card = tester.widget<CatalogProductCard>(
        find.byType(CatalogProductCard),
      );
      expect(card.featured, isTrue);
      expect(card.product.id, 'available');
      expect(
        find.byKey(const ValueKey('related-product-current')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('related-product-sold-out')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('related-product-hidden')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('related-product-available')));
      await tester.pumpAndSettle();
      expect((opened as Product).id, 'available');
      expect((opened as Product).price, 120000);
      expect(tester.takeException(), isNull);
    },
  );
}
