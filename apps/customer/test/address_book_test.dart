import 'package:lenlab_customer/features/auth/presentation/auth_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_app.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/address_book/presentation/widgets/address_book_card.dart';
import 'package:lenlab_customer/features/address_book/presentation/address_book_page.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  testWidgets('checkout address selection never changes the saved default', (
    tester,
  ) async {
    final store = LenlabStore(
      repository: MockLenlabRepository(latency: Duration.zero),
    )..signedIn = true;
    addTearDown(store.dispose);
    const saved = Address(
      id: 'saved',
      ownerId: mockCustomerAId,
      name: 'Saved default',
      isDefault: true,
    );
    const other = Address(
      id: 'other',
      ownerId: mockCustomerAId,
      name: 'This order only',
      isDefault: false,
    );
    store.addresses
      ..clear()
      ..addAll([saved, other]);
    store.deliveryAddress = saved;
    Address? picked;
    await tester.pumpWidget(
      CustomerScope(
        store: store,
        child: MaterialApp(
          theme: P2.theme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  picked = await Navigator.push<Address>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AddressBookPage(
                        selecting: true,
                        selectedId: 'other',
                      ),
                    ),
                  );
                },
                child: const Text('Choose for checkout'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Choose for checkout'));
    await tester.pumpAndSettle();
    final cards = tester
        .widgetList<AddressBookCard>(find.byType(AddressBookCard))
        .toList();
    expect(cards.where((c) => c.selected).single.address.id, 'other');
    expect(find.text('Đang chọn'), findsNothing);
    expect(find.text('Giao đến địa chỉ này'), findsNothing);
    expect(find.byTooltip('Đặt This order only làm mặc định'), findsNothing);
    await tester.tap(find.text('This order only'));
    await tester.pumpAndSettle();
    expect(picked?.id, 'other');
    expect(store.addresses.where((a) => a.isDefault).single, same(saved));
    expect(store.deliveryAddress, same(saved)); // caller owns the order draft
    expect(tester.takeException(), isNull);
  });
  for (final width in [360.0, 390.0, 430.0]) {
    testWidgets(
      'address book $width scales, scrolls and never changes checkout',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final store =
            LenlabStore(
                repository: MockLenlabRepository(latency: Duration.zero),
              )
              ..signedIn = true
              ..coupon = 'LEN50';
        store.addresses.add(
          const Address(
            ownerId: mockCustomerAId,
            name: 'Tên người nhận rất dài cần xuống dòng',
            isDefault: false,
          ),
        );
        const draft = Address(ownerId: mockCustomerAId, street: 'Draft riêng');
        store.deliveryAddress = draft;
        await tester.pumpWidget(
          CustomerApp(store: store, initialRoute: '/addresses'),
        );
        await tester.pumpAndSettle();
        expect(find.text('MẶC ĐỊNH'), findsOneWidget);
        await tester.tap(find.text('Thêm địa chỉ mới'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('editor-name')), findsOneWidget);
        expect(store.addresses, hasLength(2));
        expect(store.deliveryAddress, same(draft));
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('address book failure retries and empty saved list is explicit', (
    tester,
  ) async {
    final repo = MockLenlabRepository(
      latency: const Duration(milliseconds: 200),
    )..failNext('addressBook');
    final store = LenlabStore(repository: repo)
      ..signedIn = true
      ..coupon = 'LEN50';
    store.addresses.clear();
    await tester.pumpWidget(
      CustomerApp(store: store, initialRoute: '/addresses'),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Bạn chưa có địa chỉ đã lưu'), findsOneWidget);
    expect(store.deliveryAddress, isNull);
  });
  testWidgets(
    'profile opens address book and guest does not expose saved data',
    (tester) async {
      final store =
          LenlabStore(repository: MockLenlabRepository(latency: Duration.zero))
            ..signedIn = true
            ..coupon = 'LEN50';
      await tester.pumpWidget(
        CustomerApp(store: store, initialRoute: '/profile'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sổ địa chỉ'));
      await tester.pumpAndSettle();
      expect(find.byType(AddressBookPage), findsOneWidget);
      expect(find.text(store.addresses.first.phone), findsOneWidget);
      store.signedIn = false;
      store.changed();
      await tester.pumpAndSettle();
      expect(find.byType(AuthPage), findsOneWidget);
      expect(find.text(mockCustomerA.phone), findsNothing);
      expect(store.addresses, isEmpty);
    },
  );
}
