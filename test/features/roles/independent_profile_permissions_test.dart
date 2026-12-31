import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/roles/presentation/access_profiles_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _catalog = <AccessMap>[
  {'module': 'حسابداری', 'group': 'ثبت', 'doctype': 'Supported Fixture', 'title': 'حساب',
    'actions': ['read', 'create', 'write', 'delete'], 'details': []},
];

void main() {
  testWidgets('unsupported readless operations stay disabled without changing ticks', (tester) async {
    final grants = <String, List<String>>{'Account': []};
    const catalog = <AccessMap>[
      {'module': 'حسابداری', 'group': 'ثبت', 'doctype': 'Account', 'title': 'حساب',
        'actions': ['read', 'create', 'write', 'delete'],
        'requires_read_actions': ['write', 'delete'],
        'operation_conditions': {'write': 'ارجاع معتبر برای ویرایش بدون مشاهده پیاده‌سازی نشده است.'},
        'details': []},
    ];
    await tester.pumpWidget(MaterialApp(theme: AsoudTheme.light,
      home: StatefulBuilder(builder: (_, update) => Scaffold(body: ListView(children: [
        AccessPermissionMatrix(focused: true, catalog: catalog, grants: grants,
          onChanged: () => update(() {})),
      ]))),
    ));
    Checkbox box(String operation) => tester.widget<Checkbox>(find.byKey(ValueKey('grant:Account:$operation')));
    expect(box('write').onChanged, isNull);
    expect(box('delete').onChanged, isNull);
    expect(box('create').onChanged, isNotNull);
    expect(find.textContaining('ارجاع معتبر برای ویرایش'), findsWidgets);
    Future<void> tap(String operation) async {
      final checkbox = find.byKey(ValueKey('grant:Account:$operation'));
      await tester.tap(find.ancestor(of: checkbox, matching: find.byType(InkWell)).first);
      await tester.pumpAndSettle();
    }
    await tap('create');
    expect(grants['Account'], ['create']);
    await tap('read');
    await tap('write');
    expect(box('read').onChanged, isNull);
    await tap('write');
    expect(grants['Account'], unorderedEquals(['read', 'create']));
    await tap('read');
    expect(grants['Account'], ['create']);
  });
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('all sixteen native combinations stay independent at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const operations = ['read', 'create', 'write', 'delete'];
      for (var mask = 0; mask < 16; mask++) {
        final initial = <String>{for (var index = 0; index < 4; index++)
          if ((mask & (1 << index)) != 0) operations[index]};
        final grants = <String, List<String>>{'Supported Fixture': initial.toList()};
        await tester.pumpWidget(MaterialApp(theme: AsoudTheme.light,
          builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
          home: StatefulBuilder(builder: (_, update) => Scaffold(body: ListView(children: [
            AccessPermissionMatrix(focused: true, catalog: _catalog, grants: grants,
              onChanged: () => update(() {})),
          ]))),
        ));
        for (final operation in operations) {
          final checkbox = find.byKey(ValueKey('grant:Supported Fixture:$operation'));
          await tester.ensureVisible(checkbox);
          await tester.tap(find.ancestor(of: checkbox, matching: find.byType(InkWell)).first);
          await tester.pumpAndSettle();
          final expected = {...initial};
          if (!expected.remove(operation)) expected.add(operation);
          expect(grants['Supported Fixture'], unorderedEquals(expected), reason: 'mask $mask / $operation');
          await tester.tap(find.ancestor(of: checkbox, matching: find.byType(InkWell)).first);
          await tester.pumpAndSettle();
          expect(grants['Supported Fixture'], unorderedEquals(initial));
        }
        expect(tester.takeException(), isNull);
      }
    });
  }
}
