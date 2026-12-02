import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/features/products/data/admin_products_source.dart';
import 'package:lenlab_admin/features/orders/data/admin_orders_source.dart';
import 'package:lenlab_admin/features/coupons/data/admin_voucher_source.dart';
import 'package:lenlab_admin/features/coupons/data/admin_fixed_coupon_source.dart';
import 'package:lenlab_admin/features/coupons/data/admin_percentage_coupon_source.dart';

import 'support/admin_test_session.dart';

AdminProduct product({
  String sku = 'TEST-1',
  int price = 100,
  int stock = 2,
  bool visible = true,
  ProductCategory category = ProductCategory.toys,
}) => AdminProduct(
  sku: sku,
  name: 'Test product',
  variant: 'Size M',
  price: price,
  stock: stock,
  visible: visible,
  category: category,
  stockTone: ProductStockTone.available,
  thumbnail: ProductThumbnail.pending,
);
AdminFixedCoupon fixed({
  String? code = 'TEST',
  int? amount = 10000,
  int? minimum = 0,
  int? limit = 10,
  String? start = '01/11/2026',
  String? end = '02/11/2026',
}) => AdminFixedCoupon(
  code: code,
  amount: amount,
  minimumOrder: minimum,
  quantityLimit: limit,
  startDateLabel: start,
  expiryDateLabel: end,
);

void main() {
  test(
    'percentage rejects out of range values and invalid cap without writes',
    () {
      final s = MockAdminVoucherSource();
      addTearDown(s.dispose);
      for (final value in [
        const AdminPercentageCoupon(percentage: 101),
        const AdminPercentageCoupon(percentage: 0),
        const AdminPercentageCoupon(percentage: 20, maximumDiscount: 0),
      ]) {
        expect(() => s.save(value), throwsArgumentError);
        expect(s.items, isEmpty);
      }
    },
  );
  test('product add edit hide delete update filtered pages and preserve unrelated items', () async {
    final s = MockAdminProductsSource(latency: Duration.zero);
    addTearDown(s.dispose);
    final first = s.products.first;
    s.save(product(), expectedRevision: s.revision);
    expect(
      (await s.fetch(const AdminProductsQuery(search: 'TEST-1'))).total,
      1,
    );
    s.save(
      product(
        visible: false,
        price: 200,
        stock: 0,
        category: ProductCategory.fashion,
      ),
      originalSku: 'TEST-1',
      expectedRevision: s.revision,
    );
    final found = await s.fetch(
      const AdminProductsQuery(
        search: 'TEST-1',
        category: ProductCategory.fashion,
        visibility: ProductVisibility.hidden,
      ),
    );
    expect(found.items.single.price, 200);
    expect(found.items.single.stock, 0);
    expect(s.products.firstWhere((p) => p.sku == first.sku), same(first));
    s.delete('TEST-1', expectedRevision: s.revision);
    expect(
      (await s.fetch(const AdminProductsQuery(search: 'TEST-1', page: 99)))
          .page,
      1,
    );
    expect(s.products.length, adminProductFixtures.length);
    expect(() => s.products.clear(), throwsUnsupportedError);
  });
  for (final bad in [
    product(sku: ''),
    product(price: 0),
    product(price: -1),
    product(stock: -1),
    product(sku: ' TEST-1 '),
  ]) {
    test(
      'invalid product ${bad.sku}/${bad.price}/${bad.stock} is rejected atomically',
      () {
        final s = MockAdminProductsSource();
        addTearDown(s.dispose);
        expect(() => s.save(bad, expectedRevision: 0), throwsArgumentError);
        expect(s.products, orderedEquals(adminProductFixtures));
        expect(s.revision, 0);
      },
    );
  }
  test('SKU duplicate, wrong target, stale revision and failed save never overwrite', () {
    final s = MockAdminProductsSource();
    addTearDown(s.dispose);
    s.save(product(), expectedRevision: 0);
    expect(
      () => s.save(product(sku: 'test-1'), expectedRevision: 1),
      throwsArgumentError,
    );
    expect(
      () => s.save(
        product(price: 999),
        originalSku: 'TEST-1',
        expectedRevision: 0,
      ),
      throwsStateError,
    );
    expect(
      () => s.save(
        product(sku: 'missing'),
        originalSku: 'missing',
        expectedRevision: 1,
      ),
      throwsStateError,
    );
    s.failNext = true;
    expect(() => s.delete('TEST-1', expectedRevision: 1), throwsStateError);
    expect(s.products.first.price, 100);
    s.reset();
    expect(
      () => s.delete(s.products.first.sku, expectedRevision: 1),
      throwsStateError,
    );
  });
  for (final next in [AdminOrderStatus.shipping, AdminOrderStatus.cancelled]) {
    test('pending transition $next keeps order snapshot and payment', () async {
      final s = MockAdminOrdersSource(latency: Duration.zero);
      addTearDown(s.dispose);
      final before = s.orders.first;
      s.transition(before.id, AdminOrderStatus.pending, next);
      final after = (await s.detail(before.id))!.summary;
      expect(after.status, next);
      expect(after.total, before.total);
      expect(after.payment, before.payment);
      expect(after.customerName, before.customerName);
      expect(after.note, before.note);
      expect(after.placedAt, before.placedAt);
      expect(
        (await s.fetch(AdminOrdersQuery(status: next))).items
            .any((o) => o.id == before.id),
        isTrue,
      );
      expect(
        () => s.transition(
          before.id,
          AdminOrderStatus.pending,
          AdminOrderStatus.cancelled,
        ),
        throwsStateError,
      );
    });
  }
  test('shipping delivered preserves lines address fees; cannot cancel or move backwards', () async {
    final s = MockAdminOrdersSource(latency: Duration.zero);
    addTearDown(s.dispose);
    final before = (await s.detail('ORD-202502'))!;
    expect(
      () => s.transition(
        before.summary.id,
        AdminOrderStatus.shipping,
        AdminOrderStatus.cancelled,
      ),
      throwsStateError,
    );
    s.transition(
      before.summary.id,
      AdminOrderStatus.shipping,
      AdminOrderStatus.delivered,
    );
    final after = (await s.detail(before.summary.id))!;
    expect(after.address, before.address);
    expect(after.shipping, before.shipping);
    expect(after.discount, before.discount);
    expect(
      after.lines.map((l) => [l.sku, l.quantity, l.unitPrice]),
      before.lines.map((l) => [l.sku, l.quantity, l.unitPrice]),
    );
    expect(
      () => s.transition(
        after.summary.id,
        AdminOrderStatus.delivered,
        AdminOrderStatus.pending,
      ),
      throwsStateError,
    );
  });
  test('Fixed draft edit publish unpublish has stable ID versions and immutable fields', () {
    final s = MockAdminVoucherSource();
    addTearDown(s.dispose);
    final draft = s.save(fixed(code: null));
    final edited = s.save(
      fixed(code: null, amount: 20000),
      id: draft.id,
      expectedVersion: draft.version,
    );
    expect(edited.id, draft.id);
    expect(edited.version, 2);
    s.publication(edited.id, edited.version, AdminVoucherPublication.published);
    expect(s.items.single.publication, AdminVoucherPublication.published);
    expect(
      () => s.save(fixed(), id: edited.id, expectedVersion: 3),
      throwsStateError,
    );
    s.publication(edited.id, 3, AdminVoucherPublication.hidden);
    expect(s.items.single.publication, AdminVoucherPublication.hidden);
    expect((s.items.single.fields as AdminFixedCoupon).amount, 20000);
    expect(s.items.single.fields.code, isNull);
    expect(() => s.items.clear(), throwsUnsupportedError);
  });
  test(
    'Percentage publish requires explicit cap and complete supported fields',
    () {
      final s = MockAdminVoucherSource();
      addTearDown(s.dispose);
      final incomplete = s.save(const AdminPercentageCoupon(percentage: 20));
      expect(
        () =>
            s.publication(incomplete.id, 1, AdminVoucherPublication.published),
        throwsArgumentError,
      );
      final edited = s.save(
        const AdminPercentageCoupon(
          percentage: 20,
          maximumDiscount: 5000,
          minimumOrder: 0,
          quantityLimit: 5,
          startDateLabel: '01/11/2026',
          expiryDateLabel: '03/11/2026',
        ),
        id: incomplete.id,
        expectedVersion: 1,
      );
      s.publication(
        edited.id,
        edited.version,
        AdminVoucherPublication.published,
      );
      expect(s.items.single.publication, AdminVoucherPublication.published);
    },
  );
  for (final f in [
    fixed(amount: 0),
    fixed(minimum: -1),
    fixed(limit: 0),
    fixed(start: '31/02/2026'),
    fixed(end: '01/11/2026'),
    fixed(code: 'bad!'),
  ]) {
    test(
      'invalid coupon ${f.amount}/${f.minimumOrder}/${f.quantityLimit}/${f.code}/${f.startDateLabel}/${f.expiryDateLabel}',
      () {
        final s = MockAdminVoucherSource();
        addTearDown(s.dispose);
        expect(() => s.save(f), throwsArgumentError);
        expect(s.items, isEmpty);
      },
    );
  }
  test(
    'duplicate code/stale publication/failure/reset never mutate wrong voucher',
    () {
      final s = MockAdminVoucherSource();
      addTearDown(s.dispose);
      final record = s.save(fixed());
      expect(() => s.save(fixed()), throwsArgumentError);
      expect(
        () => s.publication(record.id, 99, AdminVoucherPublication.published),
        throwsStateError,
      );
      s.failNext = true;
      expect(
        () => s.publication(record.id, 1, AdminVoucherPublication.published),
        throwsStateError,
      );
      expect(s.items.single.publication, AdminVoucherPublication.draft);
      s.reset();
      expect(
        () => s.publication(record.id, 1, AdminVoucherPublication.published),
        throwsStateError,
      );
      expect(s.save(fixed()).id, isNot(record.id));
    },
  );
  test('session logout and reauthentication clear private CRUD while navigation source stays shared', () async {
    final session = await createSession();
    final products = session.products,
        orders = session.orders,
        vouchers = session.vouchers;
    products.save(product(), expectedRevision: products.revision);
    vouchers.save(fixed());
    orders.transition(
      orders.orders.first.id,
      AdminOrderStatus.pending,
      AdminOrderStatus.shipping,
    );
    final generation = session.generation;
    session.signOut();
    expect(session.generation, greaterThan(generation));
    expect(vouchers.items, isEmpty);
    expect(products.products.length, adminProductFixtures.length);
    expect(orders.orders.first.status, AdminOrderStatus.pending);
    await session.signIn('another', 'test');
    expect(session.products, same(products));
    expect(session.vouchers.items, isEmpty);
  });
}
