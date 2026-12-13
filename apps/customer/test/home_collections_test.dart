import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/features/home/presentation/widgets/home_collections.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

Product item(
  String id,
  int price, {
  int sold = 0,
  int stock = 1,
  String category = 'Túi len',
}) => Product(
  id: id,
  name: id,
  price: price,
  image: '356e2.png',
  category: category,
  soldCount: sold,
  stock: stock,
);

void main() {
  for (final width in [320.0, 360.0, 390.0, 430.0]) {
    testWidgets('Gift cards align with new products after a swipe at $width', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 960));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: P2.theme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: HomeCollections(
                  products: [
                    for (var i = 0; i < 14; i++) item('gift$i', 175000),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Finder card(String id) => find.byKey(ValueKey(id));
      final first = tester.getRect(card('new-product-gift4'));
      final second = tester.getRect(card('new-product-gift5'));
      expect(first.left, 16);
      expect(second.right, width - 16);
      expect(tester.getRect(card('gift-product-gift10')).width, first.width);
      await tester.ensureVisible(card('gift-product-gift10'));
      await tester.drag(
        card('gift-product-gift10'),
        Offset(-first.width * .78, 0),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(card('gift-product-gift11')).left,
        closeTo(first.left, .1),
      );
      expect(
        tester.getRect(card('gift-product-gift12')).right,
        closeTo(second.right, .1),
      );
      expect(tester.takeException(), isNull);
    });
  }
  test('Budget tiers cover exact boundaries once', () {
    for (final (price, tier) in [
      (49999, GiftBudget.low),
      (50000, GiftBudget.mid),
      (150000, GiftBudget.mid),
      (150001, GiftBudget.high),
    ]) {
      expect(GiftBudget.values.where((b) => b.includes(price)), [tier]);
    }
  });
  testWidgets(
    'Ranks delivered sales, keeps newest in API order and filters gift cards',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: P2.theme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 288,
                child: HomeCollections(
                  products: [
                    item('soldout', 20000, stock: 0, sold: 99),
                    item('duplicate', 20000, sold: 80),
                    item('duplicate', 20000, sold: 80),
                    item('latest', 23000),
                    item('second', 55000),
                    item('third', 165000),
                    item('supplies', 10000, category: 'Nguyên vật liệu'),
                    for (var i = 1; i <= 4; i++) item('top$i', 155000, sold: i),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Finder card(String id) => find.byKey(ValueKey(id));
      expect(card('home-product-soldout'), findsNothing);
      expect(card('home-product-duplicate'), findsNothing);
      expect(
        tester.getTopLeft(card('home-product-top4')).dx,
        lessThan(tester.getTopLeft(card('home-product-top3')).dx),
      );
      expect(card('gift-product-latest'), findsOneWidget);
      expect(card('gift-product-supplies'), findsNothing);
      await tester.ensureVisible(find.text('50–150k'));
      await tester.tap(find.text('50–150k'));
      await tester.pumpAndSettle();
      expect(card('gift-product-second'), findsOneWidget);
      expect(card('gift-product-latest'), findsNothing);
      await tester.ensureVisible(card('new-product-latest'));
      final pos = tester.getTopLeft(card('new-product-latest')).dx;
      expect(pos, lessThan(tester.getTopLeft(card('new-product-second')).dx));
      await tester.drag(card('new-product-latest'), const Offset(-180, 0));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(card('new-product-latest')).dx, lessThan(pos));
      expect(tester.takeException(), isNull);
    },
  );
}
