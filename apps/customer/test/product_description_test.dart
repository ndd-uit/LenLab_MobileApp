import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/features/products/presentation/widgets/product_description.dart';

void main() {
  const summary =
      'Đầu móc kim loại và tay cầm bằng gỗ. Chọn cỡ kim nhỏ cho mũi chặt hoặc tăng cỡ để có bề mặt thoáng hơn.';
  const detail =
      'Bán lẻ từng cây. Cỡ ghi theo đường kính đầu kim. Móc thử vài hàng trước khi bắt đầu.';
  Future<void> show(
    WidgetTester tester,
    String description,
    String extra, {
    double width = 320,
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: SizedBox(
              width: width,
              child: ProductDescription(
                description: description,
                detail: extra,
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('Kim móc len cán gỗ reveals details even with a short summary', (
    tester,
  ) async {
    await show(tester, summary, detail, width: 780);
    expect(find.text(detail), findsNothing);
    await tester.tap(find.text('Xem thêm...'));
    await tester.pumpAndSettle();
    expect(find.text(detail), findsOneWidget);
    expect(tester.widget<Text>(find.text(summary)).maxLines, isNull);
    await tester.tap(find.text('Thu gọn'));
    await tester.pumpAndSettle();
    expect(find.text(detail), findsNothing);
    expect(tester.widget<Text>(find.text(summary)).maxLines, 3);
  });
  testWidgets('only text beyond three lines needs a toggle', (tester) async {
    await show(tester, 'A\nB\nC', '');
    expect(find.byType(TextButton), findsNothing);
    const long = 'A\nB\nC\nD';
    await show(tester, long, '');
    final height = tester.getSize(find.text(long)).height;
    await tester.tap(find.text('Xem thêm...'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.text(long)).height, greaterThan(height));
  });
  testWidgets('recalculates at small width and larger font', (tester) async {
    await show(tester, summary, '', width: 780);
    expect(find.byType(TextButton), findsNothing);
    await show(tester, summary, '', scale: 1.5);
    expect(find.byType(TextButton), findsOneWidget);
  });
  testWidgets('empty, detail only and repeated content', (tester) async {
    for (final text in ['', 'Len mềm']) {
      await show(tester, text, ' Len mềm ');
      expect(find.text('Len mềm'), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
    }
    await show(tester, '', '');
    expect(find.byType(TextButton), findsNothing);
  });
}
