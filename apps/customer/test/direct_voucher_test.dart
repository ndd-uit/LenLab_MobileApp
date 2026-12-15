import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/catalog/data/api_lenlab_repository.dart';
import 'package:lenlab_customer/features/checkout/presentation/payment_method_page.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  testWidgets(
    'direct voucher uses only one item and rejected COD allows QR and shows a recovery message',
    (tester) async {
      final ids = <String>[];
      await http.runWithClient(
        () async {
          final store = LenlabStore(
            repository: ApiLenlabRepository(baseUrl: "http://test/api"),
            authSource: MockCustomerAuthSource(
              latency: Duration.zero,
              accounts: const [
                CustomerIdentity(
                  id: mockCustomerAId,
                  name: 'QA',
                  email: 'qa@example.test',
                  accessToken: 'test-token',
                ),
              ],
            ),
          );
          addTearDown(store.dispose);
          final login = store.signIn(
            identity: 'qa@example.test',
            password: 'test',
          );
          await tester.pumpAndSettle();
          expect(await login, isTrue);
          final p = Product(
            id: 'hat',
            name: 'Mũ',
            image: '',
            price: 66000,
            category: '',
            variants: const [
              ProductVariant(
                id: 'hat-green',
                name: 'Xanh',
                price: 66000,
                stock: 3,
              ),
            ],
          );
          store.cart
            ..clear()
            ..add(CartLine(p, quantity: 3, variant: 'Xanh'));
          store.checkoutNote = 'Giỏ cũ';

          await tester.pumpWidget(
            CustomerScope(
              store: store,
              child: MaterialApp(
                theme: P2.theme(),
                home: PaymentMethodPage(
                  overview: true,
                  addressSource: _Addresses(),
                  direct: CartLine(p, variant: 'Xanh'),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          Future<void> tap(String label) async {
            final item = find.text(label).last;
            await tester.ensureVisible(item);
            await tester.pumpAndSettle();
            await tester.tap(item);
            await tester.pumpAndSettle();
          }

          await tap('Chọn mã giảm giá');
          await tap('Dùng ngay');
          expect(find.text('TEST'), findsOneWidget);
          expect(store.coupon, isEmpty);
          await tap('TEST');
          await tap('Không dùng voucher');
          await tap('Chọn mã giảm giá');
          await tap('Dùng ngay');
          await tap('Thanh toán');
          await tap('Chuyển khoản QR');
          await tap('Thanh toán');
          await tap('Chuyển khoản QR');
          await tester.tap(find.text('Thanh toán').last);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.text('Đơn đã tạo, chưa tải được mã QR'), findsOneWidget);
          expect(ids, hasLength(3));
          expect(ids[0], ids[1]);
          expect(ids[2], isNot(ids[1]));
          expect(store.cart.single.quantity, 3);
          expect(store.checkoutNote, 'Giỏ cũ');
        },
        () => MockClient((req) async {
          if (req.url.path.endsWith('/mine'))
            return http.Response(
              '[{"id":"v","code":"TEST","discount_type":"fixed","discount_value":50000,'
              '"start_date":"2020-01-01T00:00:00Z","end_date":"2099-12-31T23:59:59Z"}]',
              200,
            );
          final body = jsonDecode(req.body);
          if (req.url.path.endsWith('/validate-for-me')) {
            expect(body['subtotal'], 66000);
            return http.Response('{"isValid":true,"discount":50000}', 200);
          }
          expect(req.url.path, endsWith('/orders'));
          ids.add(body['requestId'] as String);
          if (ids.length == 1) throw http.ClientException('offline');
          expect(
            body['paymentMethod'],
            ids.length == 2 ? 'cod' : 'bankTransfer',
          );
          expect(body['voucherCode'], 'TEST');
          expect(body['expectedDiscount'], 50000);
          expect(body['direct']['quantity'], 1);
          if (body['paymentMethod'] == 'cod')
            return http.Response('{"message":"Rejected"}', 400);
          return http.Response(
            '{"order":{"id":"new"},"paymentData":null}',
            201,
          );
        }),
      );
    },
  );
}

class _Addresses implements CheckoutAddressSource {
  @override
  Future<AddressOptions> load() async => const AddressOptions(
    regions: {},
    saved: [
      Address(
        id: 'other',
        ownerId: mockCustomerAId,
        name: 'Other',
        isDefault: false,
      ),
      Address(id: 'default-now', ownerId: mockCustomerAId, name: 'Updated'),
    ],
  );
  @override
  Future<void> save(Address address, {Address? replacing}) async {}
}
