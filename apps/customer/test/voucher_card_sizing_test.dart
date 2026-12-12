import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_customer/app/customer_app.dart';
import 'package:lenlab_customer/features/vouchers/presentation/widgets/voucher_button.dart';
import 'package:lenlab_customer/features/vouchers/presentation/widgets/voucher_card.dart';
import 'package:lenlab_customer/features/vouchers/presentation/widgets/voucher_card_layout.dart';
import 'package:lenlab_customer/features/vouchers/data/voucher_source.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'voucher_demo_wiring_test.dart' as wiring;

void main() {
  for (final status in WalletVoucherStatus.values) {
    testWidgets(
      'voucher action $status stays at the same right inset even on its own row',
      (t) async {
        await t.binding.setSurfaceSize(const Size(360, 800));
        addTearDown(() => t.binding.setSurfaceSize(null));
        final voucher = WalletVoucher(
          id: 'alignment',
          kind: WalletVoucherKind.discount,
          label: 'LEN50',
          title: 'Giảm 50.000đ',
          description: 'Đơn tối thiểu 300.000đ',
          expiry: '8/2/2026',
          status: status,
        );
        final layout = VoucherCardLayout.measure(
          voucher,
          328,
          TextScaler.noScaling,
          TextDirection.ltr,
        );
        await t.pumpWidget(
          MaterialApp(
            theme: P2.theme(),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: VoucherCard(
                  voucher: voucher,
                  onUse: () {},
                  onCopy: () {},
                  layout: layout,
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('HSD: 08/02/26'), findsOneWidget);
        expect(find.text('HSD'), findsNothing);
        final card = t.getRect(find.byType(VoucherCard));
        final button = t.getRect(find.byType(VoucherButton));
        expect(
          button.right,
          closeTo(card.right - layout.horizontalPadding, .1),
        );
        if (status == WalletVoucherStatus.customerLimitReached)
          expect(layout.stackFooter, isTrue);
        expect(
          t.widget<VoucherButton>(find.byType(VoucherButton)).onPressed,
          status == WalletVoucherStatus.available ? isNotNull : isNull,
        );
        expect(t.takeException(), isNull);
      },
    );
  }
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('packages/lenlab_shared/BeVietnamPro');
    for (final file in ['BeVietnamPro-Regular.ttf', 'BeVietnamPro-Bold.ttf']) {
      loader.addFont(
        rootBundle.load('packages/lenlab_shared/assets/fonts/$file'),
      );
    }
    await loader.load();
  });

  for (final size in [
    (320.0, 1.0),
    (360.0, 1.0),
    (390.0, 1.0),
    (360.0, 1.5),
    (320.0, 2.0),
  ]) {
    testWidgets(
      'demo wallet ${size.$1}/${size.$2} fits each card without inflating its peers',
      (t) async {
        t.view.physicalSize = Size(size.$1, 900);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = size.$2;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final e = wiring.demo(hasAddress: false);
        final count = e.store.orders.length;
        const capture = ValueKey('voucher-sizing-capture');
        await t.pumpWidget(
          RepaintBoundary(
            key: capture,
            child: CustomerApp(
              voucherServices: e.services,
              initialRoute: '/vouchers',
            ),
          ),
        );
        await t.pumpAndSettle();
        final heights = <double>[];
        for (final campaign in (await t.runAsync(
          () => e.services.campaigns.load(),
        ))!) {
          final card = find.byWidgetPredicate(
            (w) => w is VoucherCard && w.voucher.id == campaign.id,
          );
          await t.scrollUntilVisible(
            card,
            120,
            scrollable: find.descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            ),
          );
          await t.pumpAndSettle();
          final widget = t.widget<VoucherCard>(card);
          heights.add(t.getSize(card).height);
          if (size.$2 == 1) {
            expect(t.getSize(card).height, lessThan(210));
            expect(widget.layout.stackFooter, isFalse);
          }
          expect(
            find.descendant(
              of: card,
              matching: find.text(campaign.description),
            ),
            findsOneWidget,
          );
          final button = find.descendant(
            of: card,
            matching: find.byType(VoucherButton),
          );
          expect(t.widget<VoucherButton>(button).onPressed, isNotNull);
          final rect = t.getRect(button);
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(size.$1));
          expect(t.takeException(), isNull);
        }
        if ((size.$1 == 390 || size.$1 == 320) && size.$2 == 1) {
          expect(heights.first, lessThan(heights.last));
          await t.drag(find.byType(ListView), const Offset(0, 1200));
          await t.pumpAndSettle();
          final boundary = t.renderObject<RenderRepaintBoundary>(
            find.byKey(capture),
          );
          await t.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            final file = File(
              'build/voucher-sizing/demo-${size.$1.toInt()}.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(data!.buffer.asUint8List());
            image.dispose();
          });
        }
        expect(e.store.voucherCandidate, isNull);
        expect(e.store.appliedVoucher, isNull);
        expect(e.store.coupon, isEmpty);
        expect(e.store.orders.length, count);
      },
    );
  }
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'P2 full content and actions remain available at 320px scale $scale',
      (t) async {
        t.view.physicalSize = const Size(320, 900);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final store = LenlabStore(
          repository: MockLenlabRepository(latency: Duration.zero),
        )..signedIn = true;
        addTearDown(store.dispose);
        await t.pumpWidget(
          CustomerApp(store: store, initialRoute: '/vouchers'),
        );
        await t.pumpAndSettle();
        for (final title in [
          'LEN20',
          'Miễn phí vận chuyển',
          'Giảm 10% Đơn đầu tiên',
          'Giảm 50K Tổng đơn',
          'Tặng bộ kim đan',
        ]) {
          await t.scrollUntilVisible(
            find.text(title),
            160,
            scrollable: find.descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            ),
          );
          await t.pumpAndSettle();
          expect(find.text(title), findsOneWidget);
          expect(t.takeException(), isNull);
        }
      },
    );
  }
}
