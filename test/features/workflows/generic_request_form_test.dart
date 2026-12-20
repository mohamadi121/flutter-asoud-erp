import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/core/widgets/asoud_form.dart';
import 'package:asoud_erp/features/workflows/data/generic_request_repository.dart';
import 'package:asoud_erp/features/workflows/presentation/pages/generic_request_page.dart';
import 'package:asoud_erp/features/parties/presentation/pages/personnel_roles_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements GenericRequestRepository {}

void main() {
  testWidgets(
      'switching request forms removes previous keys and requires an explicit boolean answer',
      (tester) async {
    final repo = _Repository();
    when(() => repo.options()).thenAnswer((_) async => [
          {
            'name': 'one',
            'template_key': 'leave',
            'workflow_title': 'First',
            'fields': [
              {'key': 'old', 'label': 'Old value', 'type': 'Short Text'}
            ]
          },
          {
            'name': 'two',
            'template_key': 'overtime',
            'workflow_title': 'Second',
            'fields': [
              {
                'key': 'confirm',
                'label': 'Confirm',
                'type': 'Checkbox',
                'required': true
              }
            ]
          },
        ]);
    Map<String, dynamic>? saved;
    when(() => repo.create(any(), any())).thenAnswer((call) async {
      saved = Map.from(call.positionalArguments.first as Map);
      return null;
    });
    await tester.pumpWidget(MaterialApp(
        theme: AsoudTheme.light, home: GenericRequestPage(repository: repo)));
    await tester.pumpAndSettle();
    final page = tester.widget<AsoudFormPage>(find.byType(AsoudFormPage));
    for (final tile
        in tester.widgetList<ExpansionTile>(find.byType(ExpansionTile))) {
      // The canonical sections begin collapsed.
      expect(tile.initiallyExpanded, isFalse);
    }
    await tester.tap(find.byType(ExpansionTile).first);
    await tester.pumpAndSettle();
    tester
        .widget<DropdownButtonFormField<String>>(
            find.byType(DropdownButtonFormField<String>).first)
        .onChanged!('one');
    await tester.pumpAndSettle();
    final old = tester.widget<AppTextField>(
        find.byKey(const ValueKey('one:old'), skipOffstage: false));
    old.controller!.text = 'stale';
    tester
        .widget<DropdownButtonFormField<String>>(
            find.byType(DropdownButtonFormField<String>).first)
        .onChanged!('two');
    await tester.pumpAndSettle();
    final subject = tester
        .widgetList<AsoudFormField>(
            find.byType(AsoudFormField, skipOffstage: false))
        .first;
    subject.controller.text = 'Test request';
    tester.widget<AsoudFormPage>(find.byType(AsoudFormPage)).onSave();
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(find.byType(Dialog), findsNothing);
    final answer = tester.widget<DropdownButtonFormField<bool>>(
        find.byType(DropdownButtonFormField<bool>, skipOffstage: false));
    expect(answer.initialValue, isNull);
    answer.onChanged!(false);
    await tester.pumpAndSettle();
    tester.widget<AsoudFormPage>(find.byType(AsoudFormPage)).onSave();
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    await tester.tap(find.text('ارسال درخواست'));
    await tester.pumpAndSettle();
    expect(saved!['values'], {'confirm': false});
    expect(page.title, isNotEmpty);
  });
  testWidgets(
      'generic request Choice renders as the shared select, keeps the required mark and submits the picked option',
      (tester) async {
    final repo = _Repository();
    when(() => repo.options()).thenAnswer((_) async => [
          {
            'name': 'trip',
            'template_key': 'mission',
            'workflow_title': 'سفر کاری',
            'fields': [
              {
                'key': 'transport',
                'label': 'وسیله نقلیه',
                'type': 'Choice',
                'required': true,
                'options': ['Car', 'Train'],
                'option_labels': {'Car': 'خودرو', 'Train': 'قطار'}
              }
            ]
          }
        ]);
    Map<String, dynamic>? saved;
    when(() => repo.create(any(), any())).thenAnswer((call) async {
      saved = Map.from(call.positionalArguments.first as Map);
      return null;
    });
    await tester.pumpWidget(MaterialApp(
        theme: AsoudTheme.light, home: GenericRequestPage(repository: repo)));
    await tester.pumpAndSettle();
    tester
        .widget<DropdownButtonFormField<String>>(
            find.byType(DropdownButtonFormField<String>).first)
        .onChanged!('trip');
    await tester.pumpAndSettle();
    expect(find.text('عنوان درخواست *'), findsOneWidget);
    expect(find.text('وسیله نقلیه'), findsOneWidget);
    expect(find.byType(AppSelectField), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    final subject = tester
        .widgetList<AsoudFormField>(
            find.byType(AsoudFormField, skipOffstage: false))
        .first;
    subject.controller.text = 'درخواست سفر کاری';
    await tester.ensureVisible(find.byType(AppSelectField));
    await tester.tap(find.byType(AppSelectField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('قطار'));
    await tester.pumpAndSettle();
    expect(find.text('قطار'), findsOneWidget);
    tester.widget<AsoudFormPage>(find.byType(AsoudFormPage)).onSave();
    await tester.pumpAndSettle();
    await tester.tap(find.text('ارسال درخواست'));
    await tester.pumpAndSettle();
    expect(saved!['values'], {'transport': 'Train'});
  });
  testWidgets('the generic form never offers a procurement type for a new request',
      (tester) async {
    final repo = _Repository();
    when(() => repo.options()).thenAnswer((_) async => [
          {
            'name': 'SYS-PURCHASE-WP',
            'workflow_title': 'درخواست خرید کالا',
            'template_key': 'purchase',
            'fields': <Map<String, dynamic>>[],
          },
          {
            'name': 'SYS-SUPPLY-WP',
            'workflow_title': 'درخواست تأمین کالا / خدمت',
            'template_key': 'supply',
            'fields': <Map<String, dynamic>>[],
          },
          {
            'name': 'SYS-LEAVE-WP',
            'workflow_title': 'درخواست مرخصی',
            'template_key': 'leave',
            'fields': <Map<String, dynamic>>[],
          },
        ]);
    await tester.pumpWidget(MaterialApp(
        theme: AsoudTheme.light, home: GenericRequestPage(repository: repo)));
    await tester.pumpAndSettle();
    // Open the type chooser: only the leave type is on offer. The priority
    // dropdown also builds its (unopened) items, so read the open menu only.
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    final menu = find.byWidgetPredicate((widget) =>
        widget.runtimeType.toString() == '_DropdownMenu<String>');
    final offered = tester
        .widgetList<DropdownMenuItem<String>>(
            find.descendant(of: menu, matching: find.byType(DropdownMenuItem<String>), skipOffstage: false))
        .map((item) => item.value)
        .toList();
    expect(offered, ['SYS-LEAVE-WP']);
    expect(find.text('درخواست خرید کالا'), findsNothing);
    expect(find.text('درخواست تأمین کالا / خدمت'), findsNothing);
    // Picking the only offered type still works and loads its form.
    await tester.tap(find.text('درخواست مرخصی').last);
    await tester.pumpAndSettle();
    expect(tester.widget<DropdownButtonFormField<String>>(
            find.byType(DropdownButtonFormField<String>).first)
        .initialValue, 'SYS-LEAVE-WP');
  });
  testWidgets('role editor persists canonical roles with no unsupported matrix',
      (tester) async {
    Set<String>? saved;
    Map? matrix;
    await tester.pumpWidget(MaterialApp(
        theme: AsoudTheme.light,
        home: PersonnelRolesPage(
            initialValue: const {'حسابدار'},
            onConfirm: (roles, access) async {
              saved = roles;
              matrix = access;
            })));
    tester.widget<AsoudFormPage>(find.byType(AsoudFormPage)).onSave();
    await tester.pumpAndSettle();
    expect(saved, {'accountant'});
    expect(matrix, isEmpty);
  });
}
