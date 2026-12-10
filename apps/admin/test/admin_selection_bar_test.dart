import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/shared/widgets/admin_selection_bar.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  for (final width in [1000.0, 1440.0]) {
    testWidgets(
      'selection toolbar separates actions, hint and headings at desktop width $width',
      (t) async {
        t.view.physicalSize = Size(width + 48, 700);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        var cleared = 0;
        await t.pumpWidget(
          MaterialApp(
            theme: P2.theme(admin: true),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AdminSelectionBar(
                      key: const ValueKey('selection'),
                      summary: 'Đã chọn 5 đơn',
                      hint: 'Nhóm đơn đã chọn chưa thể cập nhật trạng thái hàng loạt. Bạn vẫn có thể xuất CSV.',
                      onClear: () => cleared++,
                      actions: [
                        OutlinedButton.icon(
                          onPressed: () {},
                          icon: const Icon(Icons.download_outlined),
                          label: const Text('Xuất CSV'),
                        ),
                        FilledButton(
                          onPressed: () {},
                          child: const Text('Chuyển sang Đang xử lý'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 48, child: Text('MÃ ĐƠN')),
                  ],
                ),
              ),
            ),
          ),
        );
        final bar = t.getRect(find.byKey(const ValueKey('selection')));
        final export = t.getRect(
          find.widgetWithText(OutlinedButton, 'Xuất CSV'),
        );
        final count = t.getRect(find.text('Đã chọn 5 đơn'));
        final heading = t.getRect(find.text('MÃ ĐƠN'));
        expect(export.top, greaterThan(bar.top));
        expect(export.bottom, lessThan(heading.top));
        expect(export.left, greaterThan(count.right));
        expect(export.right, lessThan(bar.right));
        expect(find.text('Bỏ chọn').hitTestable(), findsOneWidget);
        await t.tap(find.text('Bỏ chọn'));
        expect(cleared, 1);
        expect(t.takeException(), isNull);
      },
    );
  }
}
