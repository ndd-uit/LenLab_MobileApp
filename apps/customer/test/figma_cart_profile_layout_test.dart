import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/cart/presentation/widgets/cart_quantity.dart';
import 'package:lenlab_customer/features/profile/presentation/profile_editor_page.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

Widget app(LenlabStore store, Widget child, double scale) => CustomerScope(
  store: store,
  child: MaterialApp(
    theme: P2.theme(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: child,
  ),
);

void main() {
  for (final scale in [1.0, 1.5]) {
    testWidgets(
      'compact cart quantity keeps 44px targets and stock bounds at scale $scale',
      (tester) async {
        final store = LenlabStore(
          repository: MockLenlabRepository(latency: Duration.zero),
        )..signedIn = true;
        addTearDown(store.dispose);
        final line = store.cart.first..quantity = 2;
        line.product.stock = 3;
        await tester.pumpWidget(
          app(
            store,
            Scaffold(
              body: Center(
                child: ListenableBuilder(
                  listenable: store,
                  builder: (_, _) => CartQuantity(line: line),
                ),
              ),
            ),
            scale,
          ),
        );
        await tester.pumpAndSettle();
        final pill = tester.getRect(
          find.byKey(ValueKey('cart-quantity-pill-${line.key}')),
        );
        if (scale == 1) expect(pill.height, 36);
        final minus = find.byTooltip('Giảm ${line.product.name}');
        final plus = find.byTooltip('Tăng ${line.product.name}');
        for (final button in [minus, plus]) {
          final rect = tester.getRect(button);
          expect(rect.width, greaterThanOrEqualTo(44));
          expect(rect.height, greaterThanOrEqualTo(44));
          expect(rect.center.dy, closeTo(pill.center.dy, .1));
        }
        expect(
          tester.getRect(minus).right,
          lessThanOrEqualTo(tester.getRect(plus).left),
        );
        await tester.tap(plus);
        await tester.pumpAndSettle();
        expect(line.quantity, 3);
        expect(
          tester
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (widget) =>
                      widget is IconButton &&
                      widget.tooltip == 'Tăng ${line.product.name}',
                ),
              )
              .onPressed,
          isNull,
        );
        await tester.tap(minus);
        await tester.pumpAndSettle();
        expect(line.quantity, 2);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'profile inputs match 48px and grow for validation/text scale $scale',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final store = LenlabStore(
          repository: MockLenlabRepository(latency: Duration.zero),
        )..signedIn = true;
        addTearDown(store.dispose);
        await tester.pumpWidget(app(store, const ProfileEditorPage(), scale));
        await tester.pumpAndSettle();
        for (final key in ['profile-name', 'profile-phone', 'profile-email']) {
          final field = find.byKey(ValueKey(key));
          final decorator = find.descendant(
            of: field,
            matching: find.byType(InputDecorator),
          );
          final height = tester.getSize(decorator).height;
          if (scale == 1) {
            expect(height, closeTo(48, .1), reason: key);
          } else {
            expect(height, greaterThanOrEqualTo(48));
          }
        }
        final name = find.byKey(const ValueKey('profile-name'));
        await tester.ensureVisible(name);
        await tester.enterText(name, '');
        tester.state<FormState>(find.byType(Form)).validate();
        await tester.pumpAndSettle();
        final error = tester.widget<TextFormField>(name).validator!('');
        expect(error, isNotNull);
        expect(find.text(error!), findsOneWidget);
        expect(
          tester
              .getSize(
                find.descendant(
                  of: name,
                  matching: find.byType(InputDecorator),
                ),
              )
              .height,
          greaterThan(48),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
