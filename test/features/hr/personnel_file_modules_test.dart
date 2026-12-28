import '../../helpers/authorized_test_client.dart';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/core/widgets/asoud_form.dart';
import 'package:asoud_erp/features/hr/data/personnel_file_repository.dart';
import 'package:asoud_erp/features/hr/data/personnel_insurance_repository.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/domain/hr_contract_models.dart';
import 'package:asoud_erp/features/hr/domain/personnel_file.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Shapes copied from the server contract of `get_personnel_file`.
Map<String, dynamic> _file([Map<String, dynamic> extra = const {}]) => {
      'profile_id': 'PARTY-1',
      'can_edit': true,
      'revision': 'r1',
      'header': {'name': 'امیر', 'linked': true, 'company': 'دفتر'},
      'employment': {'status': 'Active', 'missing_fields': <dynamic>[]},
      'contracts': <dynamic>[],
      'salary': {'visible': true, 'state': 'not_recorded', 'history': <dynamic>[]},
      ...extra,
    };

const _mixedCards = {
  'tenure': {'state': 'not_recorded', 'reason': 'missing_start_date', 'value': null},
  'contract_end': {'state': 'unavailable', 'reason': 'error'},
  'leave': {'state': 'not_configured', 'reason': null},
  'attendance': {'state': 'not_permitted', 'reason': null},
  'open_requests': {'state': 'zero', 'count': 0, 'reason': null},
  'documents_followup': {'state': 'ok', 'count': 3, 'reason': null},
  'activity': {'state': 'not_permitted', 'reason': null},
};

class _People extends Fake implements PersonnelRepository {
  _People({this.linked = true});
  final bool linked;

  @override
  void dispose() {}
  @override
  bool get localDemo => false;
  @override
  FrappeApiClient get client => throw StateError('no client');
  @override
  Future<List<Map<String, dynamic>>> localImportCandidates() async => [];
  @override
  Future<Map<String, dynamic>> detail(String id) async => {
        'profile': {
          'id': id,
          'display_name': 'امیر',
          'company': 'دفتر',
          if (!linked) 'needs_employee_details': true,
        },
        'records': <Map<String, dynamic>>[],
        'revision': 'r1',
        'can_edit': true,
      };
}

class _Files extends Fake implements PersonnelFileRepository {
  _Files(this.json, {this.extendedEducation = false, this.compensationClient});
  final FrappeApiClient? compensationClient;
  final Map<String, dynamic> json;
  final bool extendedEducation;
  int saves = 0;
  Object? saveError;
  List<Map<String, dynamic>> saved = const [];
  final academicRows = <Map<String, dynamic>>[];
  final backgroundWrites = <Map<String, dynamic>>[];

  @override
  ({int office, int session})? get sessionScope => null;
  @override
  FrappeApiClient get client => compensationClient ?? (extendedEducation ? _EducationCatalog() : throw StateError('no client'));

  @override
  Future<PersonnelBackground> background(String personnelId, String section) async =>
      PersonnelBackground.fromJson({
        'section': section, 'company_id': 'دفتر', 'employee_id': 'EMP-01',
        'revision': 'history-${backgroundWrites.length}', 'available': true, 'can_edit': true,
        'rows': academicRows, 'levels': ['Graduate', 'Under Graduate', 'Post Graduate'],
        'extended': extendedEducation,
      });

  @override
  Future<PersonnelBackground> saveBackground(String personnelId, String section, {
    required Map<String, dynamic> change, required String revision, required String requestId,
  }) async {
    expect(personnelId, 'PARTY-1');
    expect(revision, 'history-${backgroundWrites.length}');
    expect(requestId, isNotEmpty);
    backgroundWrites.add(change);
    if (change['operation'] == 'create') {
      final values = Map<String, dynamic>.from(change['values'] as Map);
      if (values.remove('qualification_option') == 'preset:6') {
        values.addAll({'qualification': 'کارشناسی', 'level': 'Graduate'});
      }
      academicRows.add({'id': 'native-row', ...values});
    } else if (change['operation'] == 'update') {
      final row = academicRows.singleWhere((row) => row['id'] == change['id']);
      row.addAll(change['values'] as Map<String, dynamic>);
    } else {
      academicRows.removeWhere((row) => row['id'] == change['id']);
    }
    return background(personnelId, section);
  }

  @override
  Future<PersonnelFile> file(String profileId) async => PersonnelFile.fromJson(json);

  @override
  Future<List<ContractSummary>> saveContract({
    required String profileId,
    required String startDate,
    required String terms,
    String? endDate,
    String? contract,
    bool isSigned = false,
    String? fileBase64,
    String? filename,
    String? externalNumber,
    String? signedOn,
    String? signatureMethod,
    String? externalRevision,
    String? overlapConfirmation,
    bool submit = false,
  }) async {
    saves++;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (saveError case final ContractOverlapWarning warning) {
      if (overlapConfirmation != warning.token) throw warning;
      return saved.map(ContractSummary.fromJson).toList();
    }
    if (saveError != null) throw saveError!;
    return saved.map(ContractSummary.fromJson).toList();
  }
}

class _EducationCatalog extends Fake implements FrappeApiClient {
  @override
  Future<Map<String, dynamic>> callMethod(String method, {Map<String, dynamic>? data}) async {
    expect(method, 'asoud_erp.api.v1.personnel_file.get_personnel_catalog');
    expect(data, containsPair('kind', 'qualification'));
    return {'message': {'ok': true, 'data': {'state': 'ok', 'rows': [
      {'id': 'preset:6', 'label': 'کارشناسی', 'native_level': 'Graduate', 'rank': 6, 'preset': true},
    ]}}};
  }
}

class _InsuranceClient extends Fake implements FrappeApiClient {
  _InsuranceClient({this.readOnly = false, this.withWorkplace = false});

  final bool readOnly;
  final bool withWorkplace;
  final writes = <Map<String, dynamic>>[];
  String? number = '000628';
  String? workshopCode = '0022';

  @override
  bool get isAuthenticated => true;

  @override
  Future<Map<String, dynamic>> callMethod(String method,
      {Map<String, dynamic>? data}) async {
    expect(data?['name'], 'EMP-01');
    if (method.endsWith('save_insurance_workplace')) {
      writes.add(data!);
      workshopCode = (data['values'] as Map)['workshop_code'] as String?;
    } else if (method.endsWith('save_insurance')) {
      writes.add(data!);
      number = (data['values'] as Map)['insurance_number'] as String?;
    } else {
      expect(method, 'asoud_erp.api.v1.personnel_file.get_insurance');
    }
    return {'message': {'ok': true, 'data': {
      'employee_id': 'EMP-01', 'company_id': 'office',
      'provider_id': 'provider-1', 'provider_label': 'تأمین اجتماعی',
      'insurance_number': number, 'revision': 'insurance-r1',
      'can_edit': !readOnly,
      'providers': [if (!readOnly) {'id': 'provider-1', 'label': 'تأمین اجتماعی'}],
      if (withWorkplace) ...{
        'coverage': {'coverage_status': 'Active', 'coverage_type': 'ثبت آزمایشی'},
        'coverage_history': [{'date': '2026-03-21 00:00:00', 'from_status': null, 'to_status': 'Active'}],
        'workplace': {
          'effective': {'scope': 'company', 'label': 'دفتر', 'workshop_code': workshopCode, 'insurance_branch_code': '01'},
          'settings': [{'scope': 'company', 'label': 'دفتر', 'target_id': 'office',
            'workshop_code': workshopCode, 'insurance_branch_code': '01', 'revision': 'workplace-r1'}],
        },
      },
    }}};
  }
}

Future<void> _pump(WidgetTester tester, _Files files,
    {double width = 390, double height = 2400, bool linked = true}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(withAuthorizedTestUser(MaterialApp(
    theme: AsoudTheme.light,
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.3)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!)),
    home: PersonnelDetailPage(
        id: 'PARTY-1',
        repository: _People(linked: linked),
        fileRepository: files),
  )));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<void> _openContracts(WidgetTester tester) async {
  await _tap(tester, 'اطلاعات پرسنلی');
  await _tap(tester, 'قراردادها');
}

Future<void> _fillContract(WidgetTester tester) async {
  await _tap(tester, 'ثبت قرارداد خارجی موجود');
  tester
      .widgetList<AsoudFormDateField>(find.byType(AsoudFormDateField))
      .first
      .controller
      .text = '2026-03-21';
  await tester.enterText(
      find.descendant(
          of: find.byWidgetPredicate(
              (w) => w is AppTextField && w.label == 'شرح قرارداد'),
          matching: find.byType(TextFormField)),
      'متن');
  await tester.pumpAndSettle();
}

class _FixedPayClient extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => true;

  @override
  Stream<bool> get authenticationChanges => idleTestAuthenticationChanges();

  Map<String, dynamic>? saved;
  @override
  Future<Map<String, dynamic>> callMethod(String method, {Map<String, dynamic>? data}) async {
    final result = <String, dynamic>{'company_id': 'دفتر', 'employee_id': 'EMP-1'};
    if (method.endsWith('get_employee_compensation_records')) {
      result.addAll({'can_edit_fixed': true, 'fixed_drafts': [], 'components': [],
        'records': [], 'structure_components': [], 'references': [], 'can_edit': false});
      if (data?['effective_date'] == '2027-01-01') {
        result.addAll({
          'assignment': {'base': 1200, 'variable': 100},
          'fixed_source_revision': 'source-r1',
        });
      }
    } else {
      expect(method.endsWith('save_employee_compensation_record'), isTrue);
      saved = data;
      result.addAll({'name': 'draft', 'docstatus': 0});
    }
    return {'message': {'ok': true, 'data': result}};
  }
}

void main() {
  for (final width in [360.0, 390.0, 430.0]) {
    testWidgets('fixed pay sheet scrolls with keyboard and saves explicit zero at $width', (tester) async {
      final client = _FixedPayClient();
      await _pump(tester, _Files(_file({'employee_id': 'EMP-1'}), compensationClient: client), width: width, height: 780);
      await _tap(tester, 'اطلاعات پرسنلی');
      await _tap(tester, 'حقوق و مزایا');
      await _tap(tester, 'تغییر اقلام ثابت با تاریخ مؤثر');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      tester.widget<AsoudFormDateField>(find.byType(AsoudFormDateField)).controller.text = '2027-01-01';
      await tester.pumpAndSettle();
      for (final field in tester.widgetList<AppTextField>(find.byType(AppTextField))) {
        if (field.label == 'حقوق پایه' || field.label == 'مبلغ متغیر تخصیص') field.controller?.text = '۰';
        if (field.label == 'دلیل ثبت یا تغییر') field.controller?.text = 'ثبت حقوق ثابت';
      }
      await _tap(tester, 'ذخیره پیش‌نویس');
      expect(client.saved?['values'], {'record_type': 'fixed', 'from_date': '2027-01-01',
        'source_revision': 'source-r1', 'base': '0', 'variable': '0', 'components': []});
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('education submits only the selected qualification and keeps dates coherent', (tester) async {
    final files = _Files(_file({'background_available': true}), extendedEducation: true);
    await _pump(tester, files, width: 390);
    await _tap(tester, 'اطلاعات پرسنلی');
    await _tap(tester, 'تحصیلات');
    await _tap(tester, 'افزودن سابقه');

    Finder select(String label) => find.byWidgetPredicate(
        (w) => w is AppSelectField && w.label == label);
    Future<void> choose(String label, String option) async {
      final picker = find.descendant(of: select(label), matching: find.byType(InkWell));
      await tester.ensureVisible(picker.first);
      await tester.tap(picker.first);
      await tester.pumpAndSettle();
      await _tap(tester, option);
    }

    expect(select('سطح تحصیلات'), findsNothing);
    await choose('مقطع تحصیلی', 'کارشناسی');
    await choose('وضعیت تحصیل', 'تکمیل‌شده');
    await _tap(tester, 'ذخیره');
    expect(files.backgroundWrites, isEmpty);
    expect(find.text('برای سابقهٔ تکمیل‌شده سال فراغت را مشخص کنید.'), findsOneWidget);

    // The production picker offers past Jalali years, irrespective of test date.
    final yearField = tester.widget<AppSelectField>(select('سال فراغت از تحصیل'));
    yearField.onChanged!('1399');
    await tester.pumpAndSettle();
    await _tap(tester, 'ذخیره');
    expect(files.backgroundWrites.single, {
      'operation': 'create',
      'values': {
        'qualification_option': 'preset:6', 'year_of_passing': '1399',
        'study_status': 'Completed', 'passing_year_basis': 'Solar Hijri',
      },
    });
  });

  testWidgets('native education rows can be added edited and removed independently', (tester) async {
    final files = _Files(_file({'background_available': true}));
    await _pump(tester, files, width: 390);
    await _tap(tester, 'اطلاعات پرسنلی');
    await _tap(tester, 'تحصیلات');
    await _tap(tester, 'افزودن سابقه');
    Finder input(String label) => find.descendant(
        of: find.byWidgetPredicate((w) => w is AppTextField && w.label == label),
        matching: find.byType(TextFormField));
    await tester.enterText(input('دانشگاه یا مرکز آموزشی'), 'دانشگاه آزمایشی');
    await tester.enterText(input('سال فراغت از تحصیل'), '۱۴۰۱');
    await _tap(tester, 'ذخیره');
    expect(files.backgroundWrites.single, {'operation': 'create',
      'values': {'school': 'دانشگاه آزمایشی', 'year_of_passing': '1401'}});
    expect(find.text('دانشگاه آزمایشی'), findsOneWidget);
    await _tap(tester, 'ویرایش یا حذف سابقه');
    await tester.enterText(input('رشته'), 'مدیریت');
    await _tap(tester, 'ذخیره');
    expect(files.backgroundWrites.last, {'operation': 'update', 'id': 'native-row', 'values': {'major': 'مدیریت'}});
    await _tap(tester, 'ویرایش یا حذف سابقه');
    await _tap(tester, 'حذف سابقه');
    await _tap(tester, 'حذف ردیف');
    expect(files.backgroundWrites.last, {'operation': 'delete', 'id': 'native-row'});
    expect(find.text('سابقه‌ای ثبت نشده است.'), findsOneWidget);
  });

  testWidgets('shared insurance workshop settings use their own scope and revision', (tester) async {
    final client = _InsuranceClient(withWorkplace: true);
    final repository = PersonnelInsuranceRepository(client);
    await repository.saveWorkplace('EMP-01', 'company',
        values: {'workshop_code': '0061'},
        revision: 'workplace-r1', requestId: 'workplace-test');
    await tester.pumpWidget(MaterialApp(home: PersonnelInsurancePage(
        personnelId: 'EMP-01', repository: repository, canEdit: true)));
    await tester.pumpAndSettle();
    expect(find.text('سابقهٔ وضعیت پوشش'), findsOneWidget);
    expect(find.text('شرکت · دفتر'), findsOneWidget);
    expect(client.writes.single['revision'], 'workplace-r1');
    expect(client.writes.single['scope'], 'company');
    expect(client.writes.single['values'], {'workshop_code': '0061'});
    expect(find.text('0061'), findsOneWidget);
    expect(find.text('000628'), findsOneWidget);
  });

  testWidgets('a dossier is hidden after its opening office scope changes', (tester) async {
    final current = ValueNotifier(true);
    addTearDown(current.dispose);
    final people = _People();
    final files = _Files(_file());
    await tester.pumpWidget(MaterialApp(home: ValueListenableBuilder<bool>(
      valueListenable: current,
      builder: (_, __, ___) => PersonnelDetailPage(
        id: 'PARTY-1', repository: people, fileRepository: files,
        scopeIsCurrent: () => current.value,
      ),
    )));
    await tester.pumpAndSettle();
    expect(find.text('امیر'), findsOneWidget);
    current.value = false;
    await tester.pumpAndSettle();
    expect(find.text('امیر'), findsNothing);
    expect(find.text('دریافت اطلاعات ناموفق بود'), findsOneWidget);
  });

  testWidgets('insurance saves an explicit clear without touching the provider', (tester) async {
    final client = _InsuranceClient();
    await tester.pumpWidget(MaterialApp(home: PersonnelInsurancePage(
        personnelId: 'EMP-01', repository: PersonnelInsuranceRepository(client),
        canEdit: true)));
    await tester.pumpAndSettle();
    expect(find.text('000628'), findsOneWidget);
    await tester.tap(find.byTooltip('ویرایش بیمه'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '');
    await _tap(tester, 'ذخیره');
    expect(client.writes.single['revision'], 'insurance-r1');
    expect(client.writes.single['values'], {'insurance_number': null});
    expect(client.writes.single['request_id'], isNotEmpty);
    expect(find.text('تأمین اجتماعی'), findsOneWidget);
    expect(find.text('000628'), findsNothing);
  });

  testWidgets('an authorized own insurance view follows the server read-only flag', (tester) async {
    final client = _InsuranceClient(readOnly: true);
    await tester.pumpWidget(MaterialApp(home: PersonnelInsurancePage(
        personnelId: 'EMP-01', repository: PersonnelInsuranceRepository(client),
        canEdit: true)));
    await tester.pumpAndSettle();
    expect(find.text('000628'), findsOneWidget);
    expect(find.byTooltip('ویرایش بیمه'), findsNothing);
    expect(client.writes, isEmpty);
  });

  testWidgets('standard education and external work history have their own sections',
      (tester) async {
    await _pump(tester, _Files(_file({
      'personal': {
        'education': [{
          'qualification': 'کارشناسی', 'school': 'دانشگاه نمونه',
          'major': 'حسابداری', 'year_of_passing': 1401,
        }],
        'previous_work': [{
          'company': 'شرکت قبلی', 'designation': 'حسابدار', 'experience': '۳ سال',
        }],
      },
    })), width: 320);
    await _tap(tester, 'اطلاعات پرسنلی');
    await _tap(tester, 'تحصیلات');
    expect(find.text('دانشگاه نمونه'), findsOneWidget);
    expect(find.text('۱۴۰۱'), findsOneWidget);
    await tester.tap(find.byTooltip('بازگشت'));
    await tester.pumpAndSettle();
    await _tap(tester, 'سوابق کاری');
    expect(find.text('شرکت قبلی'), findsOneWidget);
    expect(find.text('حسابدار'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 360.0, 390.0, 430.0]) {
    testWidgets('every card state has its own text at $width', (tester) async {
      await _pump(tester, _Files(_file({'cards': _mixedCards})), width: width);
      for (final text in [
        'تاریخ شروع ثبت نشده',
        'دریافت ناموفق',
        'راه‌اندازی نشده',
        '۰',
        '۳',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      // The attendance card and the activity feed are both refused.
      expect(find.text('دسترسی مجاز نیست'), findsNWidgets(2));
      expect(find.text('فعالیتی ثبت نشده است'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a same-date salary conflict shows no amount and lists the documents',
      (tester) async {
    Map<String, dynamic> row(String name, double base) => {
          'name': name,
          'salary_structure': 'ساختار نمونه',
          'from_date': '2026-01-01',
          'base': base,
          'variable': 0.0,
          'conflict': true,
        };
    await _pump(
        tester,
        _Files(_file({
          'salary': {
            'visible': true,
            'state': 'unavailable',
            'conflict': true,
            'conflict_date': '2026-01-01',
            'conflicts': [row('a1', 200), row('b2', 100)],
            'current': null,
            'history': [row('a1', 200), row('b2', 100)],
          }
        })));
    await _tap(tester, 'اطلاعات پرسنلی');
    await _tap(tester, 'حقوق و مزایا');
    expect(find.text('تعارض تخصیص حقوق'), findsOneWidget);
    expect(find.text('سند ۱'), findsOneWidget);
    expect(find.text('سند ۲'), findsOneWidget);
    expect(find.text('۲۰۰'), findsNothing);
    expect(find.text('۱۰۰'), findsNothing);
    expect(find.textContaining('a1'), findsNothing);
  });

  testWidgets('history is shown with who, when and a filter; bank numbers never',
      (tester) async {
    await _pump(
        tester,
        _Files(_file({
          'history': [
            {
              'kind': 'unit',
              'title': 'تغییر واحد سازمانی',
              'date': '2026-03-21',
              'by': 'سارا',
              'details': '',
              'changes': [
                {'field': 'department', 'label': 'واحد سازمانی', 'old': 'فروش', 'new': 'مالی'}
              ],
            },
            {
              'kind': 'bank',
              'title': 'تغییر اطلاعات بانکی',
              'date': '2026-03-21',
              'by': 'سارا',
              'details': '998877',
              'changes': [
                {'field': 'bank_ac_no', 'label': 'شماره حساب', 'old': '998877', 'new': '112233'}
              ],
            },
          ],
        })));
    await _tap(tester, 'سوابق');
    expect(find.text('تاریخچه تغییرات'), findsOneWidget);
    expect(find.text('سال ۱۴۰۵'), findsOneWidget);
    expect(find.text('واحد سازمانی: فروش ← مالی'), findsOneWidget);
    expect(find.text('۱۴۰۵/۰۱/۰۱ · توسط سارا'), findsNWidgets(2));
    expect(find.text('شماره حساب تغییر کرد'), findsOneWidget);
    expect(find.textContaining('998877'), findsNothing);
    expect(find.textContaining('۹۹۸۸۷۷'), findsNothing);
    await _tap(tester, 'واحد');
    expect(find.text('تغییر اطلاعات بانکی'), findsNothing);
    expect(find.text('تغییر واحد سازمانی'), findsOneWidget);
  });

  testWidgets('a country in the history is shown in Persian', (tester) async {
    await _pump(
        tester,
        _Files(_file({
          'history': [
            {
              'kind': 'core',
              'title': 'تغییر اطلاعات اصلی',
              'date': '2026-03-21',
              'by': 'سارا',
              'details': '',
              'changes': [
                {'field': 'residence_country', 'label': 'کشور محل سکونت', 'old': '', 'new': 'Iran'}
              ],
            },
          ],
        })));
    await _tap(tester, 'سوابق');
    expect(find.text('کشور محل سکونت: ثبت نشده ← ایران'), findsOneWidget);
  });

  test('a contract without a recorded type is not given one', () {
    expect(
        HrContractRecord.fromJson(
            {'name': 'C1', 'contract_type': null}).kind,
        isEmpty);
  });

  testWidgets('a contract card shows number, type and file as not recorded',
      (tester) async {
    await _pump(
        tester,
        _Files(_file({
          'contracts': [
            {'name': 'C1', 'state': 'active', 'start_date': '2026-03-21', 'contract_type': null}
          ]
        })));
    await _openContracts(tester);
    expect(find.text('نوع قرارداد'), findsOneWidget);
    expect(find.text('پیوست نشده'), findsOneWidget);
    expect(find.text('مدت‌معین'), findsNothing);
  });

  testWidgets('missing employment fields are named with a way to fill them',
      (tester) async {
    await _pump(
        tester,
        _Files(_file({
          'employment': {
            'status': 'Active',
            'missing_fields': [
              {'field': 'national_id', 'label': 'کد ملی', 'section': 'personal', 'blocking': false}
            ],
          }
        })));
    await _openContracts(tester);
    expect(find.text('کد ملی'), findsWidgets);
    expect(find.byKey(const ValueKey('missing-national_id')), findsOneWidget);
  });

  testWidgets('a double tap requests one save and overlap waits for confirmation',
      (tester) async {
    final files = _Files(_file())
      ..saveError = const ContractOverlapWarning('ack', [
        (name: 'OLD', start: '2026-01-01', end: '2026-12-31'),
      ])
      ..saved = [
        {'name': 'NEW', 'overlaps': ['OLD']}
      ];
    await _pump(tester, files);
    await _openContracts(tester);
    await _fillContract(tester);
    await tester.ensureVisible(find.text('ذخیره').last);
    await tester.tap(find.text('ذخیره').last);
    await tester.tap(find.text('ذخیره').last, warnIfMissed: false);
    // The form keeps the save indicator active while waiting for the decision.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(files.saves, 1);
    expect(find.text('هم‌پوشانی بازهٔ قرارداد'), findsOneWidget);
    expect(find.textContaining('OLD'), findsOneWidget);
    await tester.tap(find.text('تأیید هم‌پوشانی و ادامه'));
    await tester.pumpAndSettle();
    expect(files.saves, 2);
    expect(find.text('هم‌پوشانی بازهٔ قرارداد'), findsNothing);
  });

  testWidgets('a duplicate contract is refused with the server message',
      (tester) async {
    const message = 'برای این پرسنل قراردادی با همین تاریخ شروع و پایان ثبت شده است.';
    final files = _Files(_file())
      ..saveError = const ApiException(
          message: message, kind: ApiFailureKind.validation);
    await _pump(tester, files);
    await _openContracts(tester);
    await _fillContract(tester);
    await _tap(tester, 'ذخیره');
    expect(find.text(message), findsOneWidget);
    expect(find.text('اطلاعات قرارداد'), findsOneWidget);
  });
}
