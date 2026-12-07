import 'package:asoud_erp/core/utils/jalali_date.dart';
import 'package:asoud_erp/features/hr/data/hr_contracts_repository.dart';
import 'package:asoud_erp/features/hr/data/hr_contract_template_repository.dart';
import 'package:asoud_erp/features/hr/domain/hr_contract_models.dart';
import 'package:asoud_erp/features/hr/presentation/pages/contracts/hr_contract_issue_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _DraftCapture extends FakeHrContractsRepository {
  HrContractRecord? draft;

  @override
  Future<HrContractRecord> saveDraftContract({required String company, required HrContractRecord draft}) async {
    this.draft = draft;
    return draft;
  }
}

void main() {
  testWidgets('addendum reuses the issuance form and submits only the chosen term', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 844));
    final repository = _DraftCapture();
    final parent = HrContractRecord.fromJson({
      'contract_id': 'parent', 'contract_number': 'شماره آزمایشی', 'employee': 'p1',
      'employee_name': 'پرسنل نمونه ۱', 'status': 'نهایی', 'start_date': '۱۴۰۰/۰۱/۰۱',
      'addendum_fields': [
        {'key': 'work_hours', 'label': 'ساعات کار هفتگی', 'type': 'Hours', 'value': 40},
        {'key': 'work_conditions', 'label': 'شرایط کار', 'type': 'Text', 'value': 'حضوری'},
      ],
    });
    await tester.pumpWidget(MaterialApp(
      home: HrContractIssuePage(company: 'شرکت', repository: repository,
          templateRepository: FakeHrContractTemplateRepository(), addendumOf: parent),
    ));
    await tester.pumpAndSettle();
    expect(find.text('الحاقیه قرارداد کار'), findsOneWidget);
    expect(find.text('قرارداد مبنا: شماره آزمایشی'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'پایان (شمسی)'), findsNothing);
    final reason = find.widgetWithText(TextFormField, 'دلیل تغییر *');
    await tester.ensureVisible(reason);
    await tester.enterText(reason, 'آزمون توافق');
    final select = find.widgetWithText(DropdownButtonFormField<String>, 'افزودن شرط');
    await tester.ensureVisible(select);
    await tester.tap(select);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ساعات کار هفتگی').last);
    await tester.pumpAndSettle();
    final hours = find.widgetWithText(TextFormField, 'ساعات کار هفتگی — مقدار جدید');
    await tester.ensureVisible(hours);
    await tester.enterText(hours, '۳۵');
    final save = find.text('ذخیره پیش‌نویس');
    await tester.scrollUntilVisible(save, 250, scrollable: find.byType(Scrollable).first);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(repository.draft?.addendum, {'parent': 'parent', 'reason': 'آزمون توافق', 'changes': {'work_hours': '۳۵'}});
    expect(tester.takeException(), isNull);
  });

  testWidgets('renewal uses the same form with a locked employee and a new period', (tester) async {
    final repository = FakeHrContractsRepository();
    final parent = await repository.getContract(company: 'شرکت', id: 'CRT-1405-021');
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: HrContractIssuePage(company: 'شرکت', repository: repository,
          templateRepository: FakeHrContractTemplateRepository(), renewalOf: parent),
    ));
    await tester.pumpAndSettle();
    expect(find.text('تمدید قرارداد کار'), findsOneWidget);
    expect(find.textContaining('قرارداد مبنا:'), findsOneWidget);
    final employees = tester.widget<DropdownButtonFormField<String>>(
        find.byType(DropdownButtonFormField<String>).first);
    expect(employees.initialValue, parent.staffId);
    final start = tester.widget<TextFormField>(find.widgetWithText(TextFormField, 'شروع (شمسی)'));
    expect(parseJalaliDate(start.controller!.text)!.isAfter(parseJalaliDate(parent.endDate!)!), isTrue);
    expect(start.validator!(parent.endDate), 'شروع تمدید باید پس از پایان دورهٔ قرارداد مبنا باشد.');
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('contract dates default to today and require valid end at $width', (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(Size(width, 844));
      await tester.pumpWidget(MaterialApp(
        builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
        home: HrContractIssuePage(company: 'شرکت', repository: FakeHrContractsRepository(),
            templateRepository: FakeHrContractTemplateRepository()),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('پرسنل نمونه ۱ (HR-101)').last);
      await tester.pumpAndSettle();
      final start = find.widgetWithText(TextFormField, 'شروع (شمسی)');
      final end = find.widgetWithText(TextFormField, 'پایان (شمسی)');
      await tester.scrollUntilVisible(end, 300, scrollable: find.byType(Scrollable).first);
      expect(tester.widget<TextFormField>(start).controller!.text,
          toPersianDigits(JalaliDate.fromDateTime(DateTime.now()).format()));
      expect(tester.widget<TextFormField>(end).controller!.text, isEmpty);
      final startValidator = tester.widget<TextFormField>(start).validator!;
      final endValidator = tester.widget<TextFormField>(end).validator!;
      expect(startValidator(''), 'تاریخ شروع الزامی است.');
      expect(startValidator('۱۴۰۵/۱۳/۰۱'), 'تاریخ شروع معتبر نیست.');
      expect(endValidator(''), 'تاریخ پایان الزامی است.');
      expect(endValidator('۱۴۰۵/۰۷/۳۱'), 'تاریخ پایان معتبر نیست.');
      await tester.enterText(start, '۱۴۰۵/۰۸/۱۰');
      expect(endValidator('۱۴۰۵/۰۸/۰۹'), 'تاریخ پایان نباید پیش از تاریخ شروع باشد.');
      expect(endValidator('۱۴۰۵/۰۸/۱۰'), isNull);
      expect(endValidator('۱۴۰۵/۰۸/۱۱'), isNull);
      FocusManager.instance.primaryFocus?.unfocus();
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      final save = find.text('ذخیره پیش‌نویس');
      await tester.scrollUntilVisible(save, 400, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(save.hitTestable(), findsOneWidget);
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('تاریخ پایان الزامی است.'), -400,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('تاریخ پایان الزامی است.'), findsOneWidget);
      expect(find.byType(HrContractIssuePage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
