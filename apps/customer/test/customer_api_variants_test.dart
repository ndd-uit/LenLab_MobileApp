import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';
import 'package:lenlab_customer/features/products/presentation/product_detail_route.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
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
          expect(find.text('900.000₫'), findsOneWidget);
          expect(find.textContaining('Màu: Kem'), findsOneWidget);
          expect(find.textContaining('Kích thước: L'), findsOneWidget);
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
          await tester.tap(find.text('Thêm vào giỏ'));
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
          expect(
            tester
                .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'L'))
                .selected,
            isTrue,
          );
          expect(find.text('2'), findsOneWidget);
          await select('L');
          await tester.pumpAndSettle();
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
          expect(
            tester
                .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'L'))
                .selected,
            isTrue,
          );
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
                      'name': 'S',
                      'price': 870000,
                      'stock': 2,
                      'color': 'Kem',
                      'size': 'S',
                    },
                    {
                      'name': 'L',
                      'price': largePrice,
                      'stock': 5,
                      'color': 'Kem',
                      'size': 'L',
                    },
                    {'name': 'XL', 'price': 990000, 'stock': 0},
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
