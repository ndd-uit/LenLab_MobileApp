import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class ReceiptSource implements CodOrderSource {
  ReceiptSource({this.wrongCode = false, this.wrongAddressOwner = false});
  final bool wrongCode, wrongAddressOwner;
  @override
  Future<Order> submit(CodOrderDraft d) async => Order(
    id: d.id,
    ownerId: d.ownerId,
    lines: d.lines,
    address: wrongAddressOwner
        ? d.address.ownedBy(mockCustomerB.id)
        : d.address,
    shipping: d.shipping,
    discount: d.discount,
    note: d.note,
    couponCode: wrongCode ? 'WRONG' : (d.coupon.isEmpty ? null : d.coupon),
  );
}

void main() {
  for (final code in ['', 'LEN50']) {
    test(
      'legacy $code snapshot persists in real order list/detail across session and catalog changes',
      () async {
        final repo = MockLenlabRepository(latency: Duration.zero);
        final s = LenlabStore(repository: repo)
          ..signedIn = true
          ..coupon = code
          ..deliveryAddress = const Address(ownerId: mockCustomerAId)
          ..checkoutNote = 'Keep snapshot';
        addTearDown(s.dispose);
        s.toggleCartLine(s.cart.last);
        final remaining = s.cart.last;
        final total = OrderReviewTotals(
          subtotal: s.checkoutSubtotal,
          discount: s.checkoutDiscount,
          shipping: 30000,
        );
        final pending = s.submitCodOrder(totals: total);
        expect(s.submitCodOrder(totals: total), same(pending));
        final order = await pending;
        expect(order.couponCode, code.isEmpty ? null : code);
        expect(order.total, total.total);
        expect(order.note, 'Keep snapshot');
        expect(order.lines.length, 1);
        expect(s.cart.single, same(remaining));
        expect(s.isCartLineSelected(remaining), isFalse);
        expect(s.coupon, isEmpty);
        expect(s.checkoutNote, isEmpty);
        final price = order.lines.single.product.price;
        repo.catalog
            .firstWhere((p) => p.id == order.lines.single.product.id)
            .price++;
        expect(order.lines.single.product.price, price);
        expect(
          (await MockOrderListSource(repo, s.orders, session: s).load()).first,
          same(order),
        );
        expect(
          await MockOrderDetailSource(
            repo,
            s.orders,
            session: s,
          ).load(order.id),
          same(order),
        );
        s.logout();
        await s.signIn(identity: mockCustomerB.email, password: 'mock');
        expect(
          await MockOrderDetailSource(
            repo,
            s.orders,
            session: s,
          ).load(order.id),
          isNull,
        );
        await s.signIn(identity: mockCustomerA.email, password: 'mock');
        expect(s.findOwnedOrder(order.id), same(order));
        expect(s.orders.where((o) => o.id == order.id).length, 1);
        expect(order.couponCode, code.isEmpty ? null : code);
        expect(s.cart.single, same(remaining));
      },
    );
  }
  for (final error in ['code', 'address-owner']) {
    test('invalid result $error cannot commit or erase draft', () async {
      final s =
          LenlabStore(repository: MockLenlabRepository(latency: Duration.zero))
            ..signedIn = true
            ..coupon = 'LEN50'
            ..deliveryAddress = const Address(ownerId: mockCustomerAId)
            ..checkoutNote = 'Keep';
      addTearDown(s.dispose);
      await expectLater(
        s.submitCodOrder(
          totals: OrderReviewTotals(
            subtotal: s.checkoutSubtotal,
            discount: s.checkoutDiscount,
            shipping: 30000,
          ),
          source: ReceiptSource(
            wrongCode: error == 'code',
            wrongAddressOwner: error == 'address-owner',
          ),
        ),
        throwsA(isA<RepositoryException>()),
      );
      expect(s.orders.length, 4);
      expect(s.cartCount, 3);
      expect(s.coupon, 'LEN50');
      expect(s.checkoutNote, 'Keep');
    });
  }
  test('old fixture discount does not imply a known coupon code', () {
    final order = Order(
      id: 'historical',
      lines: [],
      address: const Address(),
      discount: 50000,
    );
    expect(order.couponCode, isNull);
  });
}
