import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/features/dashboard/data/dashboard_source.dart';
import 'package:lenlab_admin/features/dashboard/presentation/widgets/dashboard_products.dart';
import 'package:lenlab_admin/features/products/data/admin_products_source.dart';
import 'package:lenlab_admin/features/products/presentation/widgets/products_table.dart';
import 'package:lenlab_admin/widgets/admin_catalog_image.dart';

void main() {
  testWidgets('product list and dashboard use packaged catalog images', (
    tester,
  ) async {
    const file = 'f59f9.png';
    const key = 'packages/lenlab_shared/assets/figma/$file';
    final bytes = await tester.runAsync(() => rootBundle.load(key));
    expect(bytes!.lengthInBytes, greaterThan(0));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                ProductsTable(
                  products: [
                    AdminProduct(
                      id: 'sample',
                      sku: 'SKU',
                      name: 'Áo len',
                      variant: 'Tiêu chuẩn',
                      price: 50000,
                      stock: 4,
                      category: ProductCategory.toys,
                      visible: true,
                      stockTone: ProductStockTone.available,
                      thumbnail: ProductThumbnail.pending,
                      imageUrl: file,
                    ),
                  ],
                ),
                DashboardProducts(
                  items: [
                    DashboardProductPreview(
                      'Áo len',
                      '50k',
                      4,
                      'Còn hàng',
                      null,
                      imageUrl: file,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final images = find.descendant(
      of: find.byType(AdminCatalogImage),
      matching: find.byType(Image),
    );
    expect(images, findsNWidgets(2));
    for (final image in tester.widgetList<Image>(images)) {
      expect((image.image as AssetImage).keyName, key);
    }
  });

  testWidgets(
    'uploaded URLs use the web image renderer and invalid paths fall back',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AdminCatalogImage('https://example.test/product.png'),
                AdminCatalogImage('../different.png'),
              ],
            ),
          ),
        ),
      );
      final image = tester.widget<Image>(find.byType(Image));
      expect(
        (image.image as NetworkImage).url,
        'https://example.test/product.png',
      );
      expect(
        (image.image as NetworkImage).webHtmlElementStrategy,
        WebHtmlElementStrategy.prefer,
      );
      expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
    },
  );
}
