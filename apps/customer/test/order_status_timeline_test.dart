import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/features/orders/presentation/widgets/order_detail_status.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  for (final state in OrderState.values) {
    testWidgets(
      'timeline $state shows chronological completed/current/future steps',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          await tester.binding.setSurfaceSize(const Size(320, 900));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final order = Order(
            id: 'test-order',
            lines: [],
            address: const Address(),
            state: state,
            createdAt: DateTime(2026, 12, 7, 16, 21),
          );
          await tester.pumpWidget(
            MaterialApp(
              theme: P2.theme(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(1.5)),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: OrderDetailStatus(order: order),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('16:21, 07/12/2026'), findsOneWidget);
          expect(
            find.bySemanticsLabel(RegExp('^Đơn hàng đã đặt: Đã hoàn thành')),
            findsOneWidget,
          );
          if (state == OrderState.cancelled) {
            expect(find.text('Đã hủy đơn hàng'), findsOneWidget);
            expect(
              find.bySemanticsLabel(RegExp('^Đã hủy đơn hàng: Đã hủy')),
              findsOneWidget,
            );
            expect(find.text('Giao hàng'), findsNothing);
            expect(find.text('Hoàn tất'), findsNothing);
            expect(find.byKey(const ValueKey('order-step-2')), findsNothing);
          } else {
            final expected = switch (state) {
              OrderState.pending || OrderState.processing => [
                'Đã hoàn thành',
                'Đang thực hiện',
                'Chưa thực hiện',
                'Chưa thực hiện',
              ],
              OrderState.shipping => [
                'Đã hoàn thành',
                'Đã hoàn thành',
                'Đang thực hiện',
                'Chưa thực hiện',
              ],
              _ => List.filled(4, 'Đã hoàn thành'),
            };
            const titles = [
              'Đơn hàng đã đặt',
              'Xác nhận & chuẩn bị',
              'Giao hàng',
              'Hoàn tất',
            ];
            for (var index = 0; index < 4; index++) {
              expect(
                find.bySemanticsLabel(
                  RegExp(
                    '^${RegExp.escape('${titles[index]}: ${expected[index]}')}',
                  ),
                ),
                findsOneWidget,
              );
              if (index > 0) {
                expect(
                  tester
                      .getTopLeft(find.byKey(ValueKey('order-step-$index')))
                      .dy,
                  greaterThan(
                    tester
                        .getTopLeft(
                          find.byKey(ValueKey('order-step-${index - 1}')),
                        )
                        .dy,
                  ),
                );
              }
            }
            if (state == OrderState.delivered) {
              expect(
                find.descendant(
                  of: find.byKey(const ValueKey('order-step-3')),
                  matching: find.text('Đã giao thành công'),
                ),
                findsOneWidget,
              );
              expect(
                find.descendant(
                  of: find.byKey(const ValueKey('order-step-1')),
                  matching: find.text('Đã giao thành công'),
                ),
                findsNothing,
              );
            }
            if (state == OrderState.pending)
              expect(find.text('Chờ shop xác nhận'), findsOneWidget);
            if (state == OrderState.processing)
              expect(find.text('Shop đang chuẩn bị đơn hàng'), findsOneWidget);
            if (state == OrderState.shipping)
              expect(
                find.text('Đơn hàng đang được vận chuyển'),
                findsOneWidget,
              );
          }
          expect(order.state, state);
          expect(tester.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      },
    );
  }
}
