import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class ResultSource implements CodOrderSource {
  ResultSource(this.change);
  final void Function(Order) change;
  int calls = 0;
  @override
  Future<Order> submit(CodOrderDraft d) async {
    calls++;
    final order = Order(
      id: d.id,
      ownerId: d.ownerId,
      lines: d.lines,
      address: d.address,
      shipping: d.shipping,
      discount: d.discount,
      note: d.note,
      couponCode: d.coupon.isEmpty ? null : d.coupon,
    );
    change(order);
    return order;
  }
}

LenlabStore sample() {
  final s =
      LenlabStore(repository: MockLenlabRepository(latency: Duration.zero))
        ..signedIn = true
        ..deliveryAddress = const Address(ownerId: mockCustomerAId);
  addTearDown(s.dispose);
  return s;
}

OrderReviewTotals totals(LenlabStore s) => OrderReviewTotals(
  subtotal: s.checkoutSubtotal,
  discount: s.checkoutDiscount,
  shipping: 30000,
);

void main() {
  for (final change in ['address', 'logout']) {
    test('$change during preflight cannot dispatch a stale COD', () async {
      final s = sample();
      final source = ResultSource((_) {});
      final pending = s.submitCodOrder(
        totals: totals(s),
        source: source,
        expectedCheckoutContext: s.voucherContextKey,
      );
      final failed = expectLater(pending, throwsA(isA<RepositoryException>()));
      if (change == 'logout') {
        s.logout();
      } else {
        s.deliveryAddress = const Address(
          ownerId: mockCustomerAId,
          name: 'Changed',
        );
      }
      await failed;
      expect(source.calls, 0);
      expect(s.isSubmittingCod, isFalse);
    });
  }
  test('stale rendered address context cannot dispatch COD', () async {
    final s = sample();
    final key = s.voucherContextKey;
    final source = ResultSource((_) {});
    s.deliveryAddress = const Address(
      ownerId: mockCustomerAId,
      name: 'Changed',
    );
    await expectLater(
      s.submitCodOrder(
        totals: totals(s),
        source: source,
        expectedCheckoutContext: key,
      ),
      throwsA(isA<CodValidationException>()),
    );
    expect(source.calls, 0);
    expect(s.orders.length, 4);
    expect(s.cartCount, 3);
  });
  test('bank selection cannot dispatch COD', () async {
    final s = sample()
      ..checkoutPaymentMethod = CheckoutPaymentMethod.bankTransfer;
    final source = ResultSource((_) {});
    await expectLater(
      s.submitCodOrder(totals: totals(s), source: source),
      throwsA(isA<RepositoryException>()),
    );
    expect(source.calls, 0);
  });
  for (final mutation in [
    'shipping',
    'discount',
    'payment',
    'state',
    'quantity',
    'price',
    'note',
  ]) {
    test(
      'inconsistent mock result $mutation preserves draft and history',
      () async {
        final s = sample()..checkoutNote = 'Keep note';
        final before = s.checkoutSubtotal;
        final source = ResultSource((o) {
          switch (mutation) {
            case 'shipping':
              o.shipping = 17000;
            case 'discount':
              o.discount = 1;
            case 'payment':
              o.payment = PaymentState.confirmed;
            case 'state':
              o.state = OrderState.delivered;
            case 'quantity':
              o.lines.first.quantity++;
            case 'price':
              o.lines.first.product.price++;
            case 'note':
              o.note = 'Changed';
          }
        });
        await expectLater(
          s.submitCodOrder(totals: totals(s), source: source),
          throwsA(isA<RepositoryException>()),
        );
        expect(s.orders.length, 4);
        expect(s.cartCount, 3);
        expect(s.checkoutSubtotal, before);
        expect(s.checkoutNote, 'Keep note');
        expect(s.isSubmittingCod, isFalse);
      },
    );
  }
  for (final code in ['', 'LEN50']) {
    test(
      'valid $code result with current context remains legacy COD',
      () async {
        final s = sample()..coupon = code;
        final order = await s.submitCodOrder(
          totals: totals(s),
          expectedCheckoutContext: s.voucherContextKey,
        );
        expect(order.shipping, 30000);
        expect(order.discount, code.isEmpty ? 0 : 50000);
        expect(s.orders.length, 5);
      },
    );
  }
}
