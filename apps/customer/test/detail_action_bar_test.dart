import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/features/products/presentation/widgets/detail_action_bar.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  for (final scenario in ['loading', 'soldOut', 'ready']) {
    testWidgets('add cart button distinguishes $scenario', (tester) async {
      var adds = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: P2.theme(),
          home: Scaffold(
            bottomNavigationBar: DetailActionBar(
              quantity: 1,
              onMinus: null,
              onPlus: null,
              loading: scenario == 'loading',
              soldOut: scenario == 'soldOut',
              onAdd: () => adds++,
            ),
          ),
        ),
      );
      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      if (scenario == 'loading') {
        expect(find.text('Đang thêm…'), findsOneWidget);
        expect(find.text('Hết hàng'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(button.onPressed, isNull);
      } else if (scenario == 'soldOut') {
        expect(find.text('Hết hàng'), findsOneWidget);
        expect(button.onPressed, isNull);
      } else {
        await tester.tap(find.text('Thêm vào giỏ'));
        expect(adds, 1);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
