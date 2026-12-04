import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:asoud_erp/core/auth/access_denied.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/form_builder/create_form_page.dart';
import 'package:asoud_erp/features/form_builder/form_editor.dart';
import 'package:asoud_erp/features/form_builder/form_repository.dart';
import 'package:asoud_erp/features/form_builder/forms_page.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_traffic_correction.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_salary_advance.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_employment_certificate.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_shift_change.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_settlement.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_training.dart';
import 'package:asoud_erp/features/form_builder/presets/hr_equipment.dart';
import 'package:asoud_erp/features/form_builder/form_runtime/traffic_request_details.dart';

class _FakeEmployeeClient extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
        userId: 'employee@asoud.local',
        fullName: 'کارمند ساده',
        roles: ['Employee'],
        company: 'شرکت تست آسود',
      );
}

class _FakeManagerClient extends Fake implements FrappeApiClient {
  _FakeManagerClient({
    this.forms,
    this.shouldFailList = false,
  });

  List<Map<String, dynamic>>? forms;
  bool shouldFailList;
  final List<String> recordedCalls = [];
  final List<Map<String, dynamic>?> recordedData = [];

  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
        userId: 'admin@asoud.local',
        fullName: 'مدیر سیستم',
        roles: ['System Manager', 'Administrator'],
        company: 'شرکت داده‌پردازی آسود',
      );

  @override
  Future<Map<String, dynamic>> callMethod(
    String method, {
    Map<String, dynamic>? data,
  }) async {
    recordedCalls.add(method);
    recordedData.add(data);

    if (method.endsWith('list_forms')) {
      if (shouldFailList) {
        throw Exception('Server error 500');
      }
      final defaultForms = [
        {
          'name': 'FORM-001',
          'title': 'فرم مرخصی استحقاقی',
          'kind': 'Request',
          'module_key': 'HR',
          'status': 'Published',
          'version': 2,
          'draft_version': 2,
          'schema': {
            'title': 'فرم مرخصی استحقاقی',
            'module': 'HR',
          },
        },
      ];
      final formList = forms ?? defaultForms;
      final requestedKind = data?['kind'];
      final filtered = requestedKind != null
          ? formList.where((f) => f['kind'] == requestedKind).toList()
          : formList;

      return {
        'message': {
          'ok': true,
          'data': filtered,
        },
      };
    }
    if (method.endsWith('get_history')) {
      return {
        'message': {
          'ok': true,
          'data': [
            {
              'name': 'REV-001',
              'version': 1,
              'published_on': '2026-03-20T10:00:00Z',
              'published_by': 'admin',
              'change_note': 'نسخه اولیه',
            },
          ],
        },
      };
    }
    if (method.endsWith('open_builtin')) {
      final found = forms!.firstWhere((f) => f['builtin_key'] == data?['key']);
      return {'message': {'ok': true, 'data': {...found, 'revision': 'REV-BUILTIN'}}};
    }
    if (method.endsWith('get_form')) {
      final name = data?['name'];
      final defaultForms = <Map<String, dynamic>>[
        <String, dynamic>{
          'name': 'FORM-001',
          'title': 'فرم مرخصی استحقاقی',
          'kind': 'Request',
          'module_key': 'HR',
          'status': 'Published',
          'version': 2,
          'draft_version': 2,
          'schema': <String, dynamic>{
            'title': 'فرم مرخصی استحقاقی',
            'module': 'HR',
            'sections': <Map<String, dynamic>>[],
          },
        },
      ];
      final formList = forms ?? defaultForms;
      Map<String, dynamic> found = defaultForms.first;
      for (final f in formList) {
        if (f['name'] == name) {
          found = f;
          break;
        }
      }
      return {'message': {'ok': true, 'data': found}};
    }
    if (method.endsWith('submit_form')) {
      return {'message': {'ok': true, 'data': {'name': 'ENTRY-1'}}};
    }
    if (method.endsWith('get_entry') && data?['name'] == 'ENTRY-1') {
      final submitted = recordedData[recordedCalls.lastIndexWhere(
        (call) => call.endsWith('submit_form'),
      )]!;
      final advance = submitted['name'] == 'ADVANCE-1';
      final certificate = submitted['name'] == 'CERTIFICATE-1';
      final shift = submitted['name'] == 'SHIFT-1';
      final settlement = submitted['name'] == 'SETTLEMENT-1';
      final training = submitted['name'] == 'TRAINING-1';
      return {'message': {'ok': true, 'data': {
        'name': 'ENTRY-1',
        'builtin_key': training ? 'training' : settlement ? 'settlement' : shift ? 'shift_change' : certificate ? 'employment_certificate'
            : advance ? 'salary_advance' : 'traffic_correction',
        'schema': training ? hrTrainingPreset() : settlement ? hrSettlementPreset() : shift ? hrShiftChangePreset() : certificate ? employmentCertificatePreset()
            : advance ? hrSalaryAdvancePreset() : hrTrafficCorrectionPreset(),
        if (advance) 'currency': 'IRR',
        'values': submitted['values'],
        'applicant_name': 'پرسنل آزمایشی',
        if (shift) 'shift_comparison': {
          'viewer': 'applicant',
          'applicant_current': [
            {'shift_type': 'شیفت صبح', 'start_time': '8:00:00', 'end_time': '16:00:00'},
          ],
          'applicant_proposed': [
            {'shift_type': 'شیفت عصر', 'start_time': '16:00:00', 'end_time': '23:00:00'},
          ],
        },
      }}};
    }
    if (method.endsWith('transition')) {
      return {
        'message': {
          'ok': true,
          'status': data?['action'] == 'disable' ? 'Inactive' : 'Published',
        },
      };
    }
    return {
      'message': {
        'ok': true,
        'data': <Map<String, dynamic>>[],
      },
    };
  }
}

Widget _wrap(Widget child, FrappeApiClient client) =>
    RepositoryProvider<FrappeApiClient>.value(
      value: client,
      child: MaterialApp(
        locale: const Locale('fa'),
        home: child,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('overtime details retain the next-day flag and distinguish HR review', (tester) async {
    const data = {
      'values': {'work_date': '2026-12-05', 'start_time': '22:00', 'end_time': '01:00',
        'end_time__next_day': true},
      'period_result': 'needs_review',
    };
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Column(
      children: [
        PeriodOverview(kind: 'overtime', data: data),
        PeriodFacts(kind: 'overtime', data: data),
      ],
    )))));
    expect(find.text('۰۱:۰۰ (روز بعد)'), findsOneWidget);
    expect(find.text('درخواست نیازمند رسیدگی منابع انسانی است.'), findsOneWidget);
    expect(find.text('ثبت یا تأیید درخواست به معنی محاسبه یا پرداخت اضافه‌کار نیست.'), findsOneWidget);
  });

  testWidgets('equipment switches between catalog items and returnable assets',
      (tester) async {
    tester.view.physicalSize = const Size(320, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    final client = _FakeManagerClient(forms: [{
      'name': 'EQUIPMENT-1', 'builtin_key': 'equipment', 'kind': 'Request', 'schema': hrEquipmentPreset(),
    }]);
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company), client));
    await tester.pumpAndSettle();
    final entry = find.text('درخواست تحویل یا عودت تجهیزات');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('تجهیزات مورد درخواست *'), findsOneWidget);
    expect(find.textContaining('تومان'), findsNothing);
    await tester.tap(find.text('عودت تجهیزات'));
    await tester.pumpAndSettle();
    expect(find.text('تجهیزات قابل عودت *'), findsOneWidget);
    expect(find.text('تجهیزات مورد درخواست *'), findsNothing);
    await tester.ensureVisible(find.text('افزودن ردیف تجهیزات'));
    await tester.tap(find.text('افزودن ردیف تجهیزات'));
    await tester.pumpAndSettle();
    expect(find.text('ردیف ۱'), findsOneWidget);
    expect(find.textContaining('تجهیز در اختیار شما'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('equipment detail distinguishes a draft from confirmed movement', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: EquipmentFacts(data: {
      'schema': hrEquipmentPreset(),
      'values': {'equipment_request_type': 'return_equipment',
        'returnable_equipment': [{'equipment_reference': 'ASSET-TEST', 'quantity': 2}]},
      'equipment_movement': {'state': 'draft'},
    }))));
    expect(find.textContaining('ASSET-TEST'), findsOneWidget);
    expect(find.text('عودت قطعی'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(2));
  });

  testWidgets('training proposal reviews then shows no invented budget or enrollment',
      (tester) async {
    tester.view.physicalSize = const Size(320, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    final client = _FakeManagerClient(forms: [{
      'name': 'TRAINING-1', 'builtin_key': 'training', 'kind': 'Request', 'schema': hrTrainingPreset(),
    }]);
    await FormRepository(client, company).saveEntryDraft('TRAINING-1', {
      'revision': 'REV-BUILTIN', 'subject': '', 'request_key': 'training-test',
      'values': {'request_type': 'new_training', 'proposed_training_title': 'کارگاه عملی',
        'training_goal': 'job_skill', 'delivery_method': 'online', 'cost_status': 'no_cost'},
    });
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company), client));
    await tester.pumpAndSettle();
    final entry = find.text('درخواست آموزش کارکنان');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('عنوان ثبت *'), findsNothing);
    expect(find.text('عنوان آموزش پیشنهادی *'), findsOneWidget);
    expect(find.text('دوره آموزشی *'), findsNothing);
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('بازبینی درخواست آموزش'), findsOneWidget);
    expect(find.text('عنوان آموزش پیشنهادی: کارگاه عملی'), findsOneWidget);
    await tester.tap(find.text('ثبت درخواست'));
    await tester.pump();
    await tester.runAsync(() async {
      await FormRepository(client, company).entryDraft('TRAINING-1');
    });
    await tester.pumpAndSettle();
    expect(find.text('جزئیات درخواست آموزش'), findsOneWidget);
    expect(find.text('ثبت‌نامی برای این درخواست گزارش نشده است.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settlement opens the compact form with original persisted fields',
      (tester) async {
    tester.view.physicalSize = const Size(320, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    final schema = hrSettlementPreset();
    final client = _FakeManagerClient(forms: [{
      'name': 'SETTLEMENT-1', 'builtin_key': 'settlement', 'kind': 'Request', 'schema': schema,
    }]);
    await FormRepository(client, company).saveEntryDraft('SETTLEMENT-1', {
      'revision': 'REV-BUILTIN', 'subject': '', 'request_key': 'settlement-test',
      'values': {'settlement_reason': 'resignation', 'proposed_end_date': '2026-12-20',
        'property_declaration': 'needs_review'},
    });
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company), client));
    await tester.pumpAndSettle();
    final entry = find.text('درخواست تسویه‌حساب پرسنل');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('عنوان ثبت *'), findsNothing);
    expect(find.text('کد پرسنلی'), findsOneWidget);
    expect(find.text('تاریخ شروع همکاری'), findsOneWidget);
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('بازبینی درخواست تسویه‌حساب'), findsOneWidget);
    expect(find.text('علت درخواست: استعفا'), findsOneWidget);
    expect(client.recordedCalls.any((call) => call.endsWith('submit_form')), isFalse);
    await tester.tap(find.text('ثبت درخواست'));
    await tester.pump();
    await tester.runAsync(() async {
      await FormRepository(client, company).entryDraft('SETTLEMENT-1');
    });
    await tester.pumpAndSettle();
    expect(find.text('جزئیات تسویه‌حساب'), findsOneWidget);
    expect(find.text('سند نهایی برای این درخواست در دسترس نیست.'), findsOneWidget);
    final submitted = client.recordedData[client.recordedCalls.indexWhere(
      (call) => call.endsWith('submit_form'),
    )]!;
    expect(formMap(submitted['values'])['proposed_end_date'], '2026-12-20');
    expect(formMap(submitted['values'])['property_declaration'], 'needs_review');
    expect(tester.takeException(), isNull);
  });

  testWidgets('settlement progress uses only returned clearance units', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: SettlementUnitProgress(data: {'settlement_units': [
        {'name': 'واحد آزمایشی', 'status': 'Open'},
      ]}),
    )));
    expect(find.text('۰ از ۱ واحد ثبت‌شده بررسی شده‌اند.'), findsOneWidget);
    expect(find.text('واحد آزمایشی'), findsOneWidget);
    expect(find.text('انبار و اموال'), findsNothing);
  });

  testWidgets('shift one-day picker preserves saved table and opens role-aware detail',
      (tester) async {
    tester.view.physicalSize = const Size(320, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    const name = 'درخواست تغییر شیفت';
    final schema = hrShiftChangePreset();
    final applicant = (schema['sections'] as List).first as Map;
    ((applicant['fields'] as List).first as Map)['default'] = 'EMP-TEST';
    final client = _FakeManagerClient(forms: [{
      'name': 'SHIFT-1', 'builtin_key': 'shift_change', 'kind': 'Request', 'schema': schema,
    }]);
    await FormRepository(client, company).saveEntryDraft('SHIFT-1', {
      'revision': 'REV-BUILTIN', 'subject': '', 'request_key': 'shift-request-key',
      'values': {
        'change_date': '2026-10-23',
        'reason': 'personal',
        'requested_shifts': [{'date': '2026-10-23', 'shift_type': 'شیفت عصر'}],
      },
    });
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company), client));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(name));
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
    expect(find.text('شیفت جایگزین درخواستی *'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(2));
    expect(find.text('همکار طرف جابه‌جایی *'), findsNothing);
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('بازبینی $name'), findsOneWidget);
    await tester.tap(find.text('ثبت درخواست'));
    await tester.pump();
    await tester.runAsync(() async {
      await FormRepository(client, company).entryDraft('SHIFT-1');
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    final index = client.recordedCalls.lastIndexWhere((m) => m.endsWith('submit_form'));
    expect(index, greaterThanOrEqualTo(0));
    expect(client.recordedData[index]!['values'], containsPair('requested_shifts', [
      {'date': '2026-10-23', 'shift_type': 'شیفت عصر'},
    ]));
    expect(find.text('جزئیات درخواست تغییر شیفت'), findsOneWidget);
    expect(find.text('مقایسه برنامه شیفت'), findsOneWidget);
    expect(find.textContaining('۰۸:۰۰ تا ۱۶:۰۰'), findsOneWidget);
    expect(find.text('برنامه پیشنهادی همکار'), findsNothing);
    expect(find.text('در انتظار اقدام همکار'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('employment certificate reviews fields and does not invent an issued PDF',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    const title = 'درخواست گواهی اشتغال به کار';
    final client = _FakeManagerClient(forms: [{
      'name': 'CERTIFICATE-1',
      'builtin_key': 'employment_certificate',
      'kind': 'Request',
      'schema': employmentCertificatePreset(),
    }]);
    await FormRepository(client, company).saveEntryDraft('CERTIFICATE-1', {
      'revision': 'REV-BUILTIN',
      'subject': '',
      'request_key': 'certificate-request-key',
      'values': {'recipient': 'بانک نمونه', 'purpose': 'bank'},
    });
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company), client));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(title));
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
    expect(find.text('عنوان ثبت *'), findsNothing);
    expect(find.byType(ChoiceChip), findsNWidgets(4));
    final english = find.widgetWithText(ChoiceChip, 'انگلیسی');
    await tester.ensureVisible(english);
    await tester.tap(english);
    await tester.pumpAndSettle();
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('بازبینی $title'), findsOneWidget);
    expect(find.textContaining('زبان گواهی: انگلیسی'), findsOneWidget);
    expect(client.recordedCalls.any((m) => m.endsWith('submit_form')), isFalse);
    await tester.tap(find.text('ثبت درخواست'));
    await tester.pump();
    await tester.runAsync(() async {
      await FormRepository(client, company).entryDraft('CERTIFICATE-1');
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    final index = client.recordedCalls.lastIndexWhere((m) => m.endsWith('submit_form'));
    expect(index, greaterThanOrEqualTo(0));
    expect(client.recordedData[index]!['values'], containsPair('certificate_language', 'english'));
    expect(find.text('جزئیات درخواست گواهی اشتغال'), findsOneWidget);
    expect(find.text('بانک نمونه'), findsOneWidget);
    expect(find.text('پیش‌نمایش گواهی'), findsNothing);
    expect(find.text('ثبت تصمیم'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('advance retains identifiers and currency from review into details',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    final client = _FakeManagerClient(forms: [{
      'name': 'ADVANCE-1',
      'builtin_key': 'salary_advance',
      'currency': 'IRR',
      'kind': 'Request',
      'schema': hrSalaryAdvancePreset(),
    }]);
    await FormRepository(client, company).saveEntryDraft('ADVANCE-1', {
      'revision': 'REV-BUILTIN',
      'subject': '',
      'request_key': 'salary-advance-request',
      'values': {
        'requested_amount': '20000000',
        'advance_reason': 'essential_personal_expenses',
        'repayment_method': 'payroll_deduction',
        'installment_count': 'installments_2',
      },
    });
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: company), client));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('درخواست مساعده'));
    await tester.tap(find.text('درخواست مساعده'));
    await tester.pumpAndSettle();
    expect(find.text('عنوان ثبت *'), findsNothing);
    expect(find.text('مبلغ مساعده درخواستی (ریال) *'), findsOneWidget);
    expect(find.byType(RadioListTile<String>), findsNothing);
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('بازبینی درخواست مساعده'), findsOneWidget);
    expect(find.textContaining('۲۰٬۰۰۰٬۰۰۰ ریال'), findsOneWidget);
    expect(client.recordedCalls.any((m) => m.endsWith('submit_form')), isFalse);
    await tester.tap(find.text('ثبت درخواست'));
    await tester.pump();
    await tester.runAsync(() async {
      await FormRepository(client, company).entryDraft('ADVANCE-1');
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    final index = client.recordedCalls.lastIndexWhere((m) => m.endsWith('submit_form'));
    expect(index, greaterThanOrEqualTo(0));
    expect(client.recordedData[index]!['values'], containsPair('requested_amount', '20000000'));
    expect(find.text('جزئیات درخواست مساعده'), findsOneWidget);
    expect(find.text('۲۰٬۰۰۰٬۰۰۰ ریال'), findsOneWidget);
    expect(find.text('مبلغ پرداخت‌شده'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('traffic correction reviews the existing payload before submitting',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const company = 'شرکت داده‌پردازی آسود';
    final client = _FakeManagerClient(forms: [{
      'name': 'TRAFFIC-1',
      'builtin_key': 'traffic_correction',
      'kind': 'Request',
      'schema': hrTrafficCorrectionPreset(),
    }]);
    await FormRepository(client, company).saveEntryDraft('TRAFFIC-1', {
      'revision': 'REV-BUILTIN',
      'subject': '',
      'request_key': 'existing-request-key',
      'values': {
        'correction_type': 'missing_check_in',
        'attendance_date': '2026-12-01',
        'proposed_check_in_time': '08:00',
        'correction_reason': 'ثبت ورود فراموش شده است.',
      },
    });
    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: company), client,
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('درخواست اصلاح تردد'));
    await tester.tap(find.text('درخواست اصلاح تردد'));
    await tester.pumpAndSettle();
    expect(find.text('عنوان ثبت *'), findsNothing);
    expect(find.text('ساعت صحیح مورد درخواست *'), findsOneWidget);
    expect(find.text('08:00'), findsOneWidget);
    await tester.tap(find.text('بررسی و ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('بازبینی درخواست اصلاح تردد'), findsOneWidget);
    expect(client.recordedCalls.any((m) => m.endsWith('submit_form')), isFalse);
    await tester.tap(find.text('ثبت درخواست'));
    await tester.pump();
    await tester.runAsync(() async {
      // Flush the actual preferences-backed draft transaction.
      await FormRepository(client, company).entryDraft('TRAFFIC-1');
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final index = client.recordedCalls.lastIndexWhere((m) => m.endsWith('submit_form'));
    expect(index, greaterThanOrEqualTo(0));
    final payload = client.recordedData[index]!;
    expect(payload['subject'], 'درخواست اصلاح تردد');
    expect(payload['revision_name'], 'REV-BUILTIN');
    expect(payload['values'], containsPair('proposed_check_in_time', '08:00'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('جزئیات درخواست اصلاح تردد'), findsOneWidget);
    expect(find.text('پرسنل آزمایشی'), findsOneWidget);
    expect(find.text('ثبت شده'), findsOneWidget);
    expect(find.text('در انتظار تأیید'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('builtin card opens entry rather than editor and pending menu is safe', (tester) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = _FakeManagerClient(forms: [{
      'name': 'builtin-leave', 'title': 'درخواست مرخصی', 'kind': 'Request',
      'module_key': 'HR', 'status': 'Published', 'builtin_key': 'leave',
      'builtin_pending': true,
      'schema': {'title': 'درخواست مرخصی', 'kind': 'Request', 'module': 'HR', 'sections': <Map<String, dynamic>>[]},
    }]);
    await tester.pumpWidget(_wrap(const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'), client));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('حذف از فهرست شرکت'), findsOneWidget);
    expect(find.text('نسخه‌ها'), findsNothing);
    expect(find.text('غیرفعال‌سازی'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('درخواست مرخصی'));
    await tester.pumpAndSettle();
    expect(find.byType(FormEntryPage), findsOneWidget);
    expect(client.recordedCalls.lastWhere((v) => v.endsWith('open_builtin')), endsWith('open_builtin'));
    final index = client.recordedCalls.indexWhere((v) => v.endsWith('open_builtin'));
    expect(client.recordedData[index]?['manage'], 0);
  });

  testWidgets('کاربر فاقد نقش مدیریت فرم صفحه دسترسی ندارید را می‌بیند',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrap(
        const VersionedFormsPage(company: 'شرکت تست'), _FakeEmployeeClient()));
    await tester.pumpAndSettle();

    expect(find.byType(AccessDeniedScaffold), findsOneWidget);
  });

  testWidgets(
      'کاربر مجاز صفحه مدیریت فرم‌ها، نام شرکت، جست‌وجوی قالب فرم و منوی نسخه‌ها را می‌بیند',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrap(
        const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
        _FakeManagerClient()));
    await tester.pumpAndSettle();

    expect(find.text('مدیریت فرم‌ها'), findsOneWidget);
    expect(find.text('شرکت داده‌پردازی آسود'), findsOneWidget);
    expect(find.text('درخواست‌ها'), findsOneWidget);
    expect(find.text('سندها'), findsOneWidget);

    // Search field hint check
    expect(find.text('جست‌وجوی قالب فرم...'), findsOneWidget);

    // Enter search text and verify clear icon
    await tester.enterText(find.byType(TextField).first, 'مرخصی');
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.clear), findsOneWidget);

    await tester.tap(find.byIcon(Icons.clear));
    await tester.pumpAndSettle();
    expect(find.text('مرخصی'), findsNothing);

    // 3-dot popup menu check
    final popupMenu = find.byType(PopupMenuButton<String>);
    expect(popupMenu, findsOneWidget);
    await tester.tap(popupMenu);
    await tester.pumpAndSettle();

    expect(find.text('نسخه‌ها'), findsOneWidget);
    expect(find.text('ویرایش / نسخه جدید'), findsOneWidget);
    expect(find.text('ایجاد نسخه مشابه'), findsOneWidget);
    expect(find.text('پیش‌نمایش'), findsOneWidget);

    // Tap versions to open history sheet
    await tester.tap(find.text('نسخه‌ها'));
    await tester.pumpAndSettle();
    expect(find.text('تاریخچه نسخه‌ها'), findsOneWidget);
    expect(find.text('نسخه ۱'), findsOneWidget);
  });

  testWidgets(
      'بخش ماژول‌ها و کارت‌های قالب فرم و وضعیت‌ها به‌درستی نمایش داده می‌شوند',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrap(
        const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
        _FakeManagerClient()));
    await tester.pumpAndSettle();

    // Module header and cards
    expect(find.text('ماژول‌ها'), findsOneWidget);
    expect(find.text('نمایش همه'), findsOneWidget);
    expect(find.text('همه'), findsOneWidget);
    expect(find.text('منابع انسانی'), findsAtLeastNWidgets(1));
    expect(find.text('مالی'), findsOneWidget);
    expect(find.text('فروش'), findsOneWidget);
    expect(find.text('انبار'), findsOneWidget);
    expect(find.text('اداری'), findsOneWidget);

    // Expand modules
    await tester.tap(find.text('نمایش همه'));
    await tester.pumpAndSettle();
    expect(find.text('نمایش کمتر'), findsOneWidget);
    expect(find.text('فناوری اطلاعات'), findsOneWidget);
    expect(find.text('تولید'), findsOneWidget);

    // Template section header & card
    expect(find.text('قالب فرم‌های درخواست'), findsOneWidget);
    expect(find.text('۱ مورد'), findsOneWidget);
    expect(find.text('فرم مرخصی استحقاقی'), findsOneWidget);
    expect(find.text('فعال'), findsOneWidget);

    // Filter by another module that has no forms
    await tester.tap(find.text('مالی'));
    await tester.pumpAndSettle();
    expect(find.text('۰ مورد'), findsOneWidget);
    expect(find.text('فرمی با این فیلتر پیدا نشد.'), findsOneWidget);

    // Tap 'همه' to restore
    await tester.tap(find.text('همه'));
    await tester.pumpAndSettle();
    expect(find.text('۱ مورد'), findsOneWidget);
    expect(find.text('فرم مرخصی استحقاقی'), findsOneWidget);
  });

  testWidgets('صفحه مدیریت فرم‌ها در عرض ۳۲۰ بدون سرریز رندر می‌شود',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrap(
        const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
        _FakeManagerClient()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('مدیریت فرم‌ها'), findsOneWidget);
  });

  testWidgets('آزمون ۲: عملکرد دکمه بازگشت (برگشت به صفحه قبلی معتبر هنگام فشرده‌شدن)',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(
      RepositoryProvider<FrappeApiClient>.value(
        value: client,
        child: MaterialApp(
          locale: const Locale('fa'),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const VersionedFormsPage(
                          company: 'شرکت داده‌پردازی آسود'),
                    ),
                  ),
                  child: const Text('ورود به مدیریت فرم‌ها'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap to enter
    await tester.tap(find.text('ورود به مدیریت فرم‌ها'));
    await tester.pumpAndSettle();
    expect(find.text('مدیریت فرم‌ها'), findsOneWidget);

    // Header back button exists when canPop is true
    final backBtn = find.byIcon(Icons.chevron_right_rounded);
    expect(backBtn, findsOneWidget);

    // Tap back button
    await tester.tap(backBtn);
    await tester.pumpAndSettle();

    // Verify returned to previous screen
    expect(find.text('ورود به مدیریت فرم‌ها'), findsOneWidget);
    expect(find.text('مدیریت فرم‌ها'), findsNothing);
  });

  testWidgets('آزمون ۳: عملکرد واقعی دکمه بازخوانی اطلاعات (دریافت مجدد داده‌های واقعی سرور بدون ریست فیلترها)',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Enter search filter
    await tester.enterText(find.byType(TextField).first, 'مرخصی');
    await tester.pumpAndSettle();

    final callsBefore = client.recordedCalls.where((c) => c.endsWith('list_forms')).length;

    // Tap refresh
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();

    final callsAfter = client.recordedCalls.where((c) => c.endsWith('list_forms')).length;
    expect(callsAfter, greaterThan(callsBefore));

    // Verify search text wasn't cleared
    expect(find.text('مرخصی'), findsWidgets);
  });

  testWidgets('آزمون ۴: عملکرد سوئیچ تب درخواست‌ها و سندها و تفکیک بلادرنگ قالب‌ها بر اساس نوع',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient(
      forms: [
        {
          'name': 'REQ-01',
          'title': 'قالب درخواست ماموریت',
          'kind': 'Request',
          'module_key': 'HR',
          'status': 'Published',
          'schema': {'title': 'قالب درخواست ماموریت', 'module': 'HR'},
        },
        {
          'name': 'DOC-01',
          'title': 'قالب سند تحویل کالا',
          'kind': 'Document',
          'module_key': 'Stock',
          'status': 'Published',
          'schema': {'title': 'قالب سند تحویل کالا', 'module': 'Stock'},
        },
      ],
    );

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Initial tab: Request
    expect(find.text('قالب درخواست ماموریت'), findsOneWidget);
    expect(find.text('قالب قرارداد کار'), findsNothing);
    expect(find.byTooltip('ویرایش قالب درخواست'), findsOneWidget);
    expect(find.text('قالب سند تحویل کالا'), findsNothing);

    // Switch tab to Document
    await tester.tap(find.text('سندها'));
    await tester.pumpAndSettle();

    expect(find.text('قالب سند تحویل کالا'), findsOneWidget);
    expect(find.text('قالب درخواست ماموریت'), findsNothing);
    expect(find.text('قالب فرم‌های سند'), findsOneWidget);
    expect(find.text('قالب قرارداد کار'), findsOneWidget);
    expect(find.byTooltip('ویرایش قالب'), findsWidgets);
  });

  testWidgets('آزمون ۹: ترکیب همزمان فیلتر جست‌وجو، فیلتر ماژول و نوع قالب و صحت لیست خروجی',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient(
      forms: [
        {
          'name': 'REQ-01',
          'title': 'مرخصی سالانه',
          'kind': 'Request',
          'module_key': 'HR',
          'status': 'Published',
          'schema': {'title': 'مرخصی سالانه', 'module': 'HR'},
        },
        {
          'name': 'REQ-02',
          'title': 'مرخصی استعلاجی',
          'kind': 'Request',
          'module_key': 'HR',
          'status': 'Published',
          'schema': {'title': 'مرخصی استعلاجی', 'module': 'HR'},
        },
        {
          'name': 'REQ-03',
          'title': 'تنخواه امور جاری',
          'kind': 'Request',
          'module_key': 'Finance',
          'status': 'Published',
          'schema': {'title': 'تنخواه امور جاری', 'module': 'Finance'},
        },
      ],
    );

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Select module HR
    await tester.tap(find.text('منابع انسانی').first);
    await tester.pumpAndSettle();

    expect(find.text('مرخصی سالانه'), findsOneWidget);
    expect(find.text('مرخصی استعلاجی'), findsOneWidget);
    expect(find.text('تنخواه امور جاری'), findsNothing);

    // Search for 'استعلاجی'
    await tester.enterText(find.byType(TextField).first, 'استعلاجی');
    await tester.pumpAndSettle();

    expect(find.text('مرخصی استعلاجی'), findsOneWidget);
    expect(find.text('مرخصی سالانه'), findsNothing);

    // Search non-existing
    await tester.enterText(find.byType(TextField).first, 'غیرموجود');
    await tester.pumpAndSettle();
    expect(find.text('فرمی با این فیلتر پیدا نشد.'), findsOneWidget);
  });

  testWidgets('آزمون ۱۲: باز شدن پیش‌نمایش قالب از منوی سه‌نقطه در حالت فقط‌خواندنی',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Tap 3-dot popup menu
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();

    // Tap 'پیش‌نمایش'
    await tester.tap(find.text('پیش‌نمایش'));
    await tester.pumpAndSettle();

    expect(find.byType(FormEntryPage), findsOneWidget);
    expect(find.text('بررسی فرم'), findsOneWidget);
  });

  testWidgets('آزمون ۱۳: عملکرد گزینه ویرایش قالب از منوی سه‌نقطه و ورود به ویرایشگر با شناسه صحیح',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Tap 3-dot popup menu
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();

    // Tap 'ویرایش / نسخه جدید'
    await tester.tap(find.text('ویرایش / نسخه جدید'));
    await tester.pumpAndSettle();

    expect(find.byType(FormEditorPage), findsOneWidget);
  });

  testWidgets('آزمون ۱۵: عملکرد منوی فعال‌سازی و غیرفعال‌سازی، بررسی دیالوگ تایید، و ارسال اکشن به سرور',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Tap 3-dot popup menu
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();

    // Tap 'غیرفعال‌سازی'
    await tester.tap(find.text('غیرفعال‌سازی'));
    await tester.pumpAndSettle();

    // Confirmation dialog appears
    expect(find.text('فرم غیرفعال شود؟ ثبت‌های قبلی باقی می‌مانند.'), findsOneWidget);
    expect(find.text('انصراف'), findsOneWidget);
    expect(find.text('تأیید'), findsOneWidget);

    // Cancel first
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    expect(client.recordedCalls.where((c) => c.endsWith('transition')), isEmpty);

    // Open menu again and confirm
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('غیرفعال‌سازی'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('تأیید'));
    await tester.pumpAndSettle();

    expect(client.recordedCalls.where((c) => c.endsWith('transition')), isNotEmpty);
  });

  testWidgets('آزمون ۱۶: عملکرد ورود دکمه ایجاد فرم جدید به فرآیند ساخت قالب خام بر اساس تب انتخابی',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Switch to Document tab
    await tester.tap(find.text('سندها'));
    await tester.pumpAndSettle();

    // Select module Finance
    await tester.tap(find.text('مالی'));
    await tester.pumpAndSettle();

    // Tap '+ ایجاد فرم جدید'
    await tester.tap(find.text('+ ایجاد فرم جدید'));
    await tester.pumpAndSettle();

    expect(find.byType(CreateFormPage), findsOneWidget);
    expect(find.text('مالی'), findsOneWidget);
  });

  testWidgets('آزمون ۱۷: اطمینان از عدم ثبت هرگونه درخواست یا سند عملیاتی در کل چرخه صفحه مدیریت فرم‌ها',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Interact with filters and refresh
    await tester.tap(find.text('سندها'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('درخواست‌ها'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();

    // Assert that no operational doctypes were called
    for (final call in client.recordedCalls) {
      expect(call.contains('Leave Application'), isFalse);
      expect(call.contains('Journal Entry'), isFalse);
      expect(call.contains('Material Request'), isFalse);
      expect(call.contains('Purchase Order'), isFalse);
    }
  });

  testWidgets('آزمون ۱۸: تست تضمین عدم نمایش نوار ناوبری پنج‌دکمه‌ای پایین در این مسیر',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    expect(find.text('خانه'), findsNothing);
    expect(find.text('عملیات'), findsNothing);
    expect(find.text('کارتابل'), findsNothing);
    expect(find.text('حساب من'), findsNothing);
  });

  testWidgets('آزمون ۱۹: عدم تاثیرپذیری فرم‌ها و ناوبری سایر بخش‌های سیستم از تغییرات صفحه فرم‌ها',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    expect(find.byType(Scaffold), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('آزمون ۲۰: تست حالت‌های بدون داده (Empty State)، خطای ۵۰۰ سرور و کلیک دکمه تلاش مجدد',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient(shouldFailList: true);

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Error state rendered
    expect(find.text('بخش نسخه‌دار نیازمند نصب نسخه جدید افزونه سرور است.'), findsOneWidget);
    expect(find.text('تلاش مجدد'), findsOneWidget);

    // Unset error and tap retry
    client.shouldFailList = false;
    await tester.tap(find.text('تلاش مجدد'));
    await tester.pumpAndSettle();

    expect(find.text('فرم مرخصی استحقاقی'), findsOneWidget);
  });

  testWidgets('شکاف ۷: نمایش آیکون و رنگ اختصاصی ذخیره‌شده فرم از اسکیما در کارت‌های فهرست',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient(
      forms: [
        {
          'name': 'FORM-CUSTOM',
          'title': 'فرم سفارشی آیکون‌دار',
          'kind': 'Request',
          'module_key': 'HR',
          'status': 'Published',
          'schema': {
            'title': 'فرم سفارشی آیکون‌دار',
            'module': 'HR',
            'icon': 'calendar',
            'color': '#7B1FA2',
          },
        },
      ],
    );

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Verify calendar icon is rendered (Icons.calendar_today_outlined)
    expect(find.byIcon(Icons.calendar_today_outlined), findsOneWidget);
    expect(find.text('فرم سفارشی آیکون‌دار'), findsOneWidget);
  });

  testWidgets('شکاف ۸: حفظ نمایش ماژول انتخاب‌شده پنهان پس از نمایش کمتر',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = _FakeManagerClient();

    await tester.pumpWidget(_wrap(
      const VersionedFormsPage(company: 'شرکت داده‌پردازی آسود'),
      client,
    ));
    await tester.pumpAndSettle();

    // Tap 'نمایش همه' to expand modules
    await tester.tap(find.text('نمایش همه'));
    await tester.pumpAndSettle();

    // Tap 'فناوری اطلاعات' (which is in the expanded set)
    expect(find.text('فناوری اطلاعات'), findsOneWidget);
    await tester.tap(find.text('فناوری اطلاعات'));
    await tester.pumpAndSettle();

    // Tap 'نمایش کمتر' to collapse
    expect(find.text('نمایش کمتر'), findsOneWidget);
    await tester.tap(find.text('نمایش کمتر'));
    await tester.pumpAndSettle();

    // 'فناوری اطلاعات' MUST remain visible in the collapsed grid!
    expect(find.text('فناوری اطلاعات'), findsOneWidget);
  });
}
