import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';
import 'package:lenlab_customer/features/vouchers/data/api_voucher_eligibility_source.dart';
import 'package:lenlab_customer/shared/data/customer_api.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class _Api extends CustomerApi {
  _Api(super.store);

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
  }) async {
    if (path == '/vouchers/available') {
      return [
        {'id': 'id1', 'code': 'sale'},
      ];
    }
    expect(path, '/vouchers/validate-for-me');
    expect(method, 'POST');
    final data = body as Map;
    expect(data['subtotal'], 100000);
    if (data['code'] != 'sale') {
      return {'isValid': false, 'reasonCode': 'CUSTOMER_QUOTA_EXHAUSTED'};
    }
    return {
      'isValid': true,
      'discount': 20000,
      'voucher': {'id': 'id1', 'code': 'SALE'},
    };
  }
}

void main() {
  late LenlabStore store;
  late ApiVoucherEligibilitySource source;
  setUp(() {
    store = LenlabStore(repository: ApiLenlabRepository())..signedIn = true;
    addTearDown(store.dispose);
    store.cart
      ..clear()
      ..add(
        CartLine(
          Product(
            id: 'prod',
            name: 'Test',
            price: 100000,
            image: MockLenlabRepository().catalog.first.image,
            category: 'Len',
          ),
        ),
      );
    source = ApiVoucherEligibilitySource(store, api: _Api(store));
  });

  test('wallet validation does not create a pending preview quote', () async {
    final result = (await store.evaluateVoucher(source, campaignId: 'id1'))!;
    expect(result.status, VoucherEligibilityStatus.eligible);
    expect(result.validatedCode, 'SALE');
    expect(store.hasUnquotedVoucherSelection, isFalse);
    store.applyApiVoucher(result.validatedCode!, result.itemsDiscountVnd);
    expect(store.checkoutSubtotal - store.checkoutDiscount, 80000);
  });

  test(
    'direct validation never reuses a previous code or updates the cart',
    () async {
      final context = store.captureVoucherContext();
      final first = await source.evaluate(context, code: ' sale ');
      final next = await source.evaluate(context, code: 'used');
      expect(first.validatedCode, 'SALE');
      expect(next.status, VoucherEligibilityStatus.ineligible);
      expect(next.reason, 'CUSTOMER_QUOTA_EXHAUSTED');
      expect(next.validatedCode, isNull);
      expect(next.itemsDiscountVnd, 0);
      expect(store.checkoutDiscount, 0);
    },
  );
}
