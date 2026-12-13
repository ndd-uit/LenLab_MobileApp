import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:lenlab_customer/shared/widgets/original_price.dart';
import 'package:lenlab_customer/features/products/presentation/widgets/variant_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';
import 'package:lenlab_customer/features/products/presentation/product_detail_route.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  testWidgets('Equal prices do not carry the white discount to beige', (
    tester,
  ) async {
    final store = LenlabStore(
      repository: ApiLenlabRepository(baseUrl: 'http://test/api'),
    );
    addTearDown(store.dispose);
    final product = Product(
      id: 'shirt',
      name: 'Áo len',
      price: 5000,
      image: '',
      category: '',
      variants: const [
        ProductVariant(
          name: 'Tiêu chuẩn',
          color: 'Be',
          size: 'L',
          price: 5000,
          stock: 44,
        ),
        ProductVariant(
          name: 'Trắng',
          color: 'Trắng',
          size: 'L',
          price: 5000,
          oldPrice: 50000,
          stock: 8,
        ),
        ProductVariant(
          name: 'Đen',
          color: 'Đen',
          size: 'M',
          price: 9000,
          oldPrice: 50000,
          stock: 48,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => pickVariant(context, product, store),
              child: const Text('Chọn'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('Chọn');
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tap('Trắng');
    await tap('L');
    expect(find.text('5.000đ'), findsOneWidget);
    final price = find.text('50.000đ');
    final strike = find.descendant(
      of: find.ancestor(of: price, matching: find.byType(OriginalPrice)),
      matching: find.byType(ColoredBox),
    );
    expect(tester.getSize(strike).width, tester.getSize(price).width);
    expect(tester.getSize(strike).height, greaterThanOrEqualTo(1.5));
    expect(tester.getCenter(strike), tester.getCenter(price));
    await tap('Be');
    expect(find.text('50.000đ'), findsNothing);
    expect(find.text('Còn 44 sản phẩm'), findsOneWidget);
    await tap('Đen');
    expect(find.text('9.000đ'), findsOneWidget);
    expect(find.text('5.000đ'), findsNothing);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'L'))
          .onSelected,
      isNull,
    );
    await tap('M');
    expect(find.text('50.000đ'), findsOneWidget);
  });
  testWidgets(
    'API variants display prices and stock, add the selected variant and reload edits',
    (tester) async {
      var largePrice = 900000;
      var reads = 0;
      var failProducts = false;
      await http.runWithClient(
        () async {
          final store = LenlabStore(
            repository: ApiLenlabRepository(baseUrl: 'http://test/api'),
          );
          addTearDown(store.dispose);
          await tester.pumpWidget(
            CustomerScope(
              store: store,
              child: MaterialApp(
                theme: P2.theme(),
                home: const ProductDetailRoute(productId: 'api-shirt'),
              ),
            ),
          );
          await tester.pumpAndSettle();
          Future<void> select(String name) async {
            final chip = find.widgetWithText(ChoiceChip, name);
            await Scrollable.ensureVisible(tester.element(chip), alignment: .5);
            await tester.pumpAndSettle();
            await tester.tap(chip);
            await tester.pumpAndSettle();
          }

          final addRect = tester.getRect(
            find.widgetWithText(OutlinedButton, 'Thêm vào giỏ'),
          );
          final buyRect = tester.getRect(
            find.widgetWithText(FilledButton, 'Mua ngay'),
          );
          final picker = find.widgetWithText(ListTile, 'Chọn phân loại');
          final price = find.ancestor(
            of: find.textContaining('Từ '),
            matching: find.byType(Wrap),
          );
          expect(
            tester.getTopLeft(picker).dy - tester.getBottomLeft(price).dy,
            inInclusiveRange(12, 20),
          );
          expect(addRect.height, 48);
          expect(addRect.size, buyRect.size);
          expect(addRect.top, buyRect.top);
          await tester.tap(find.text('Thêm vào giỏ'));
          await tester.pumpAndSettle();
          expect(find.widgetWithText(ChoiceChip, 'XXL'), findsNothing);
          expect(find.widgetWithText(ChoiceChip, 'S'), findsOneWidget);
          expect(find.widgetWithText(ChoiceChip, 'L'), findsOneWidget);
          expect(
            tester
                .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'XL'))
                .onSelected,
            isNull,
          );
          await select('L');
          await tester.pumpAndSettle();
          expect(find.text('900.000đ'), findsOneWidget);
          expect(find.widgetWithText(ChoiceChip, 'Kem'), findsOneWidget);
          expect(find.text('1.000.000đ'), findsOneWidget);
          expect(find.textContaining('Còn 5 sản phẩm'), findsOneWidget);
          await tester.tap(find.byTooltip('Tăng số lượng'));
          await tester.tap(find.byTooltip('Tăng số lượng'));
          await select('S');
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<IconButton>(
                  find.byWidgetPredicate(
                    (w) => w is IconButton && w.tooltip == 'Tăng số lượng',
                  ),
                )
                .onPressed,
            isNull,
          );
          await select('L');
          await tester.tap(find.text('Thêm vào giỏ').last);
          await tester.pumpAndSettle();
          expect(store.cart.single.variant, 'L');
          expect(store.cart.single.quantity, 2);
          expect(store.cart.single.product.price, 900000);
          final beforeRefresh = reads;
          largePrice = 950000;
          final refreshed = tester
              .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
              .show();
          await tester.pumpAndSettle();
          await refreshed;
          expect(reads, greaterThan(beforeRefresh));
          expect(find.text('Kem · L'), findsOneWidget);
          expect(find.textContaining('Số lượng 2'), findsOneWidget);
          expect(find.text('950.000₫'), findsOneWidget);
          expect(store.cart.single.product.price, 900000);
          // Let the earlier add-to-cart snackbar finish before checking retry feedback.
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
          failProducts = true;
          final failedRefresh = tester
              .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
              .show();
          await tester.pumpAndSettle();
          await failedRefresh;
          expect(find.text('950.000₫'), findsOneWidget);
          expect(find.text('Kem · L'), findsOneWidget);
          expect(
            find.text('Không thể tải lại sản phẩm. Đang giữ dữ liệu trước đó.'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
        () => MockClient((request) async {
          final Object body;
          if (request.url.path.endsWith('/reviews')) {
            body = [];
          } else {
            if (failProducts) throw http.ClientException('offline');
            reads++;
            body = {
              'total': 1,
              'data': [
                {
                  'id': 'api-shirt',
                  'name': 'API shirt',
                  'price': 850000,
                  'status': 'active',
                  'product_variants': [
                    {
                      'name': 'Hidden',
                      'price': 1,
                      'stock': 100,
                      'size': 'XXL',
                      'is_sellable': false,
                    },
                    {
                      'name': 'S',
                      'price': 870000,
                      'stock': 2,
                      'color': 'Kem',
                      'size': 'S',
                    },
                    {
                      'name': 'L',
                      'price': largePrice,
                      'old_price': 1000000,
                      'stock': 5,
                      'color': 'Kem',
                      'size': 'L',
                    },
                    {
                      'name': 'XL',
                      'color': 'Kem',
                      'size': 'XL',
                      'price': 990000,
                      'stock': 0,
                    },
                  ],
                },
              ],
            };
          }
          return http.Response.bytes(
            utf8.encode(jsonEncode(body)),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
    },
  );
}
