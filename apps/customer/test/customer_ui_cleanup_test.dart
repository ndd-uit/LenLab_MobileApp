import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/app/customer_app.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/features/catalog/presentation/widgets/catalog_header.dart';
import 'package:lenlab_customer/features/about/data/about_source.dart';
import 'package:lenlab_customer/features/about/presentation/about_page.dart';
import 'package:lenlab_customer/features/help/data/api_faq_source.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class EmptyHistorySource implements AboutSource {
  @override
  Future<AboutContent?> load() async => const AboutContent(
    introduction: 'Intro',
    vision: 'Vision',
    mission: 'Mission',
    milestones: [],
  );
}

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets(
      'catalog search stays below header and focuses at $width text150',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final store = LenlabStore(
          repository: MockLenlabRepository(latency: Duration.zero),
        );
        addTearDown(store.dispose);
        await tester.pumpWidget(
          CustomerApp(store: store, initialRoute: '/products'),
        );
        await tester.pumpAndSettle();
        final input = find.byKey(const ValueKey('catalog-search'));
        expect(
          find.descendant(
            of: find.byType(CatalogHeader),
            matching: find.byType(TextField),
          ),
          findsNothing,
        );
        expect(
          tester.getRect(input).top,
          greaterThanOrEqualTo(
            tester.getRect(find.byType(CatalogHeader)).bottom,
          ),
        );
        expect(tester.getSize(input).width, closeTo(width - 32, .1));
        await tester.tap(find.byTooltip('Tìm kiếm sản phẩm'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .focusNode
              .hasFocus,
          isTrue,
        );
        await tester.enterText(input, 'no-matching-product');
        await tester.pumpAndSettle();
        expect(find.text('Không có kết quả'), findsOneWidget);
        await tester.tap(find.byTooltip('Xóa tìm kiếm'));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(input).controller!.text, isEmpty);
        expect(find.text('Không có kết quả'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
  test('API FAQ labels preserve each category instead of grouping payments as shipping', () async {
    await http.runWithClient(
      () async {
        final store = LenlabStore();
        addTearDown(store.dispose);
        final items = await ApiFaqSource(store).load();
        expect(items.map((item) => item.group), [
          'VỀ SẢN PHẨM',
          'ĐƠN HÀNG',
          'THANH TOÁN',
          'VẬN CHUYỂN',
        ]);
        expect(items.map((item) => item.answer), everyElement('Answer'));
      },
      () => MockClient((request) async {
        expect(request.url.path, endsWith('/content/faq'));
        return http.Response(
          jsonEncode([
            for (final category in [
              'products',
              'orders',
              'payments',
              'shipping',
            ])
              {
                'id': category,
                'category': category,
                'question': 'Question',
                'answer': 'Answer',
              },
          ]),
          200,
        );
      }),
    );
  });
  for (final populated in [true, false]) {
    testWidgets(
      'public about ${populated ? 'shows requested history without a note' : 'hides empty timeline'}',
      (tester) async {
        final store = LenlabStore();
        addTearDown(store.dispose);
        await tester.pumpWidget(
          CustomerScope(
            store: store,
            child: MaterialApp(
              theme: P2.theme(),
              home: AboutPage(
                source: populated ? BrandAboutSource() : EmptyHistorySource(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (populated) {
          expect(find.text('SINCE 2021'), findsOneWidget);
          expect(
            find.textContaining(
              'không phải lịch sử hoạt động đã được xác nhận',
            ),
            findsNothing,
          );
          for (final year in ['2021', '2022', '2025'])
            expect(find.text(year), findsOneWidget);
          expect(find.textContaining('theo mẫu riêng'), findsNothing);
        } else {
          expect(find.text('Hành trình phát triển'), findsNothing);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
