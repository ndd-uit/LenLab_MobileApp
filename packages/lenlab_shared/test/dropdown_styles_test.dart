import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  testWidgets(
    'Admin form menu anchors below the whole input and retains save reset validation',
    (tester) async {
      final form = GlobalKey<FormState>();
      final changes = <int?>[];
      int? saved;
      await tester.pumpWidget(
        MaterialApp(
          theme: P2.theme(admin: true),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(32),
              child: SizedBox(
                width: 380,
                child: Form(
                  key: form,
                  child: styledDropdownFormField<int>(
                    key: const ValueKey('admin-choice'),
                    admin: true,
                    decoration: const InputDecoration(labelText: 'Category'),
                    validator: (value) => value == null ? 'Required' : null,
                    onSaved: (value) => saved = value,
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('One')),
                      DropdownMenuItem(
                        value: 2,
                        enabled: false,
                        child: Text('Unavailable'),
                      ),
                      DropdownMenuItem(value: 3, child: Text('Three')),
                    ],
                    onChanged: changes.add,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(form.currentState!.validate(), isFalse);
      await tester.pumpAndSettle();
      final trigger = find.byType(MenuAnchor);
      final rect = tester.getRect(trigger);
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      final first = tester.getRect(find.byType(DropdownOption).first);
      expect(first.top, greaterThanOrEqualTo(rect.bottom));
      expect((first.left - rect.left).abs(), lessThan(12));
      expect(first.width, greaterThan(340));
      await tester.tap(find.text('Unavailable'));
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      await tester.tap(find.text('Three'));
      await tester.pumpAndSettle();
      expect(changes, [3]);
      expect(form.currentState!.validate(), isTrue);
      form.currentState!.save();
      expect(saved, 3);
      form.currentState!.reset();
      await tester.pumpAndSettle();
      expect(changes, [3, null]);
      expect(form.currentState!.validate(), isFalse);
      expect(tester.takeException(), isNull);
    },
  );
  for (final selected in [0, 3]) {
    testWidgets('filter opens below its trigger for selected row $selected', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 60, right: 16),
                child: SizedBox(
                  width: 140,
                  child: styledDropdown<int>(
                    key: const ValueKey('trigger'),
                    admin: true,
                    isExpanded: true,
                    value: selected,
                    items: [
                      for (var i = 0; i < 4; i++)
                        DropdownMenuItem(value: i, child: Text('Role $i')),
                    ],
                    onChanged: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final rect = tester.getRect(find.byKey(const ValueKey('trigger')));
      await tester.tap(find.byKey(const ValueKey('trigger')));
      await tester.pumpAndSettle();
      final first = tester.getRect(find.byType(DropdownOption).first);
      expect(first.top, greaterThanOrEqualTo(rect.bottom));
      expect(first.right, lessThanOrEqualTo(800));
      await tester.tapAt(const Offset(20, 500));
      await tester.pumpAndSettle();
      expect(find.byType(DropdownOption), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('bottom trigger flips menu above and keyboard selects once', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final focus = FocusNode();
    addTearDown(focus.dispose);
    var changes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomLeft,
            child: SizedBox(
              width: 160,
              child: styledDropdown<int>(
                key: const ValueKey('trigger'),
                admin: true,
                isExpanded: true,
                focusNode: focus,
                value: 0,
                items: [
                  for (var i = 0; i < 4; i++)
                    DropdownMenuItem(value: i, child: Text('Role $i')),
                ],
                onChanged: (_) => changes++,
              ),
            ),
          ),
        ),
      ),
    );
    final rect = tester.getRect(find.byKey(const ValueKey('trigger')));
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final last = tester.getRect(find.byType(DropdownOption).last);
    expect(last.bottom, lessThanOrEqualTo(rect.top));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(changes, 1);
    expect(find.byType(DropdownOption), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'selected option is marked, selecting updates once and closed label stays plain',
    (tester) async {
      var selected = 0, changes = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: P2.theme(admin: true),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => SizedBox(
                width: 160,
                child: styledDropdown<int>(
                  admin: true,
                  value: selected,
                  isExpanded: true,
                  items: [
                    for (var i = 0; i < 3; i++)
                      DropdownMenuItem(value: i, child: Text('Role $i')),
                  ],
                  onChanged: (value) => update(() {
                    selected = value!;
                    changes++;
                  }),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(DropdownOption), findsNothing);
      await tester.tap(find.byType(MenuAnchor));
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<DropdownOption>(find.byType(DropdownOption))
            .where((w) => w.selected)
            .length,
        1,
      );
      await tester.tap(find.text('Role 2').last);
      await tester.pumpAndSettle();
      expect(selected, 2);
      expect(changes, 1);
      expect(find.byType(DropdownOption), findsNothing);
      await tester.tap(find.byType(MenuAnchor));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(selected, 2);
      expect(changes, 1);
    },
  );
  testWidgets('form validation and disabled states are retained', (
    tester,
  ) async {
    final form = GlobalKey<FormState>();
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        theme: P2.theme(),
        home: Scaffold(
          body: Form(
            key: form,
            child: StatefulBuilder(
              builder: (context, update) => Column(
                children: [
                  styledDropdownFormField<String>(
                    initialValue: selected,
                    decoration: const InputDecoration(labelText: 'Choice'),
                    validator: (value) => value == null ? 'Required' : null,
                    items: const [
                      DropdownMenuItem(value: 'one', child: Text('One')),
                    ],
                    onChanged: (value) => update(() => selected = value),
                  ),
                  styledDropdown<int>(
                    key: const ValueKey('disabled'),
                    value: 0,
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('Disabled')),
                    ],
                    onChanged: null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(form.currentState!.validate(), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Required'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('One').last);
    await tester.pumpAndSettle();
    expect(selected, 'one');
    expect(form.currentState!.validate(), isTrue);
    await tester.tap(find.byKey(const ValueKey('disabled')));
    await tester.pumpAndSettle();
    expect(find.byType(DropdownOption), findsNothing);
  });
  testWidgets(
    'long choices wrap without overflow at 320px and 150 percent text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: P2.theme(admin: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 140,
                child: styledDropdown<int>(
                  admin: true,
                  value: 0,
                  isExpanded: true,
                  items: [
                    for (var i = 0; i < 15; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          'A long handmade category number $i',
                          maxLines: 3,
                        ),
                      ),
                  ],
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(MenuAnchor));
      await tester.pumpAndSettle();
      expect(find.byType(DropdownOption), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    },
  );
}
