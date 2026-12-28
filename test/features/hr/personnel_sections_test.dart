import '../../helpers/authorized_test_client.dart';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/core/widgets/asoud_form.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_record_store.dart';

/// Answers the personnel endpoints with the server's envelope.
class _Client extends Fake implements FrappeApiClient {
  final profile = <String, dynamic>{
    'id': 'PARTY-1',
    'company': 'office',
    'display_name': 'سارا نمونه',
    'first_name': 'سارا',
    'last_name': 'نمونه',
    'employee_code': 'P-1',
    'needs_employee_details': false,
    'employee_status': 'Active',
    'collaboration_status': {'code': 'active', 'label': 'شاغل'},
    'birth_date': '1990-03-21',
    'residence_country': '',
    'province': '',
    'city': '',
    'address_line': 'نشانی قبلی',
    'secondary_phone': '',
    'website': '',
    'region': '',
    'neighborhood': '',
    'plaque': '',
    'unit': '',
    'latitude': null,
    'longitude': null,
    'department': 'DEP-A',
    'department_label': 'مالی',
    'job_title': 'Accountant',
    'job_title_label': 'حسابدار',
    'reports_to_label': 'مدیر نمونه',
    'manager_editable': true,
    'operational_roles': <String>[],
  };
  Map<String, dynamic> extra = {};
  Map<String, dynamic> options = {
    'countries': [
      {'name': 'Iran', 'country_name': 'Iran', 'label': 'ایران'},
    ],
  };
  final updates = <Map<String, dynamic>>[];
  var revision = 1;
  var staleOnce = false;

  @override
  bool get isAuthenticated => true;
  @override
  Stream<bool> get authenticationChanges => idleTestAuthenticationChanges();
  @override
  Future<FrappeUserContext> getCurrentUser() async => const FrappeUserContext(
      userId: 'hr', fullName: 'مدیر آزمون', roles: ['System Manager'],
      permissions: ['access.scope_checked', 'site.admin', 'access.manage']);

  @override
  Future<dynamic> callAsoudMethod(String method,
      {Map<String, dynamic>? data}) async {
    if (method == 'asoud_erp.api.v1.personnel_file.get_personnel_file') {
      throw const ApiException(kind: ApiFailureKind.protocol,
          message: 'Legacy personnel fixture', statusCode: 404);
    }
    return {
      'provinces': [
        {'name': 'تهران', 'cities': ['تهران']}
      ]
    };
  }

  @override
  Future<Map<String, dynamic>> callMethod(String method,
      {Map<String, dynamic>? data}) async {
    final Map<String, dynamic> result;
    switch (method.split('.').last) {
      case 'get_personnel':
        result = {
          'profile': {...profile},
          'records': <Map<String, dynamic>>[],
          'revision': '$revision',
          'can_edit': true,
          ...extra,
        };
      case 'get_profile_options':
        result = options;
      case 'update_personnel':
        if (staleOnce) {
          staleOnce = false;
          revision++;
          profile['address_line'] = 'تغییر دیگران';
          profile['region'] = '۵';
          throw const ApiException(
              message: 'Profile changed; reload before saving',
              statusCode: 417,
              kind: ApiFailureKind.validation);
        }
        updates.add(data!);
        result = {...profile};
      default:
        throw const ApiException.protocol();
    }
    return {
      'message': {'data': result}
    };
  }
}

Future<void> _open(WidgetTester tester, _Client client,
    {double width = 390}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(withAuthorizedTestUser(MaterialApp(
      builder: (_, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: PersonnelDetailPage(
          id: client.profile['id'] as String,
          repository:
              PersonnelRepository(client, local: FakeLocalRecordStore()))), client: client));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _edit(WidgetTester tester, String section) async {
  await _tap(tester, find.text('اطلاعات پرسنلی'));
  await _tap(tester, find.text(section));
  await _tap(tester, find.byTooltip('ویرایش $section'));
}

Finder _input(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is AppTextField && w.label == label),
    matching: find.byType(TextFormField));
Finder _select(String label) =>
    find.byWidgetPredicate((w) => w is AppSelectField && w.label == label);
AppSelectField _selected(WidgetTester tester, String label) =>
    tester.widget<AppSelectField>(_select(label));
Finder _date(String label) => find.byWidgetPredicate(
    (w) => w is AsoudFormDateField && w.label == label);

Future<void> _pick(WidgetTester tester, String label, String option) async {
  await _tap(tester,
      find.descendant(of: _select(label), matching: find.byType(InkWell)).first);
  await _tap(tester, find.text(option).last);
}

void main() {
  testWidgets('a native employee editor keeps Iranian fields read-only and sends an intentional clear',
      (tester) async {
    final client = _Client()
      ..profile['id'] = 'HR-EMP-42'
      ..profile['employee_id'] = 'HR-EMP-42'
      ..profile['national_id'] = '0012345678'
      ..extra = {'editable_fields': [
        'address_line', 'birth_date', 'blood_group', 'branch', 'company_email',
        'contract_end_date', 'date_of_joining', 'department', 'display_name',
        'email', 'emergency_contact_name', 'emergency_phone', 'emergency_relation',
        'employee_gender', 'employment_type', 'final_confirmation_date',
        'first_name', 'job_title', 'last_name', 'marital_status', 'middle_name',
        'mobile', 'notice_number_of_days', 'permanent_address', 'reports_to',
      ]};
    await _open(tester, client);
    await _edit(tester, 'اطلاعات فردی');
    tester.view.physicalSize = const Size(390, 4000);
    await tester.pumpAndSettle();
    expect(_input('کد ملی'), findsNothing);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    await _edit(tester, 'ارتباطی و نشانی');
    await tester.enterText(_input('نشانی کامل'), '');
    await _tap(tester, find.text('ذخیره'));
    expect(client.updates.single['name'], 'HR-EMP-42');
    expect(client.updates.single['revision'], '1');
    expect(client.updates.single['values'], {'address_line': ''});
  });

  testWidgets('national id and postal code are shown in Persian digits',
      (tester) async {
    final client = _Client()
      ..profile['national_id'] = '0012345678'
      ..profile['postal_code'] = '1234567890';
    await _open(tester, client);
    await _tap(tester, find.text('اطلاعات پرسنلی'));
    await _tap(tester, find.text('اطلاعات فردی'));
    tester.view.physicalSize = const Size(390, 4000);
    await tester.pumpAndSettle();
    expect(find.text('۰۰۱۲۳۴۵۶۷۸'), findsOneWidget);
    expect(find.text('0012345678'), findsNothing);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('ارتباطی و نشانی'));
    expect(find.text('۱۲۳۴۵۶۷۸۹۰'), findsOneWidget);
  });

  testWidgets('the file has no route to the comprehensive person form',
      (tester) async {
    await _open(tester, _Client());
    expect(find.text('ویرایش فرم جامع شخص'), findsNothing);
    expect(find.text('تکمیل پرونده پرسنلی'), findsNothing);
    expect(find.text('شاغل'), findsOneWidget);
  });

  testWidgets('completion sends gender, birth date and joining date together',
      (tester) async {
    final client = _Client()
      ..profile['needs_employee_details'] = true
      ..profile['collaboration_status'] = {
        'code': 'unlinked',
        'label': 'همکاری ثبت نشده'
      }
      ..extra = {'can_complete_employment': true}
      ..options = {
        'employee_gender': [
          {'name': 'Female', 'gender': 'Female'}
        ]
      };
    await _open(tester, client);
    await _tap(tester, find.text('تکمیل اطلاعات استخدام'));
    await _pick(tester, 'جنسیت', 'زن');
    tester
        .widget<AsoudFormDateField>(_date('تاریخ شروع همکاری'))
        .controller
        .text = '2026-01-01';
    await _tap(tester, find.text('ذخیره'));
    expect(client.updates.single['values'], {
      'employee_gender': 'Female',
      'birth_date': '1990-03-21',
      'date_of_joining': '2026-01-01',
    });
    expect(client.updates.single['revision'], '1');
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('individual editor shows a full birth date at $width',
        (tester) async {
      await _open(tester, _Client(), width: width);
      await _edit(tester, 'اطلاعات فردی');
      expect(tester.getSize(_date('تاریخ تولد')).width, greaterThan(200));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'address fields: only changes are sent, a cleared value is sent empty',
      (tester) async {
    final client = _Client();
    await _open(tester, client);
    await _edit(tester, 'ارتباطی و نشانی');
    await tester.enterText(_input('پلاک'), '۱۲');
    await tester.enterText(_input('نشانی کامل'), '');
    await _tap(tester, find.text('ذخیره'));
    // The preselected country is a display default, not an edit.
    expect(client.updates.single['values'],
        {'plaque': '۱۲', 'address_line': ''});
  });

  testWidgets('saving an untouched form writes nothing', (tester) async {
    final client = _Client()..profile['residence_country'] = 'Iran';
    await _open(tester, client);
    await _edit(tester, 'اطلاعات فردی');
    await _tap(tester, find.text('ذخیره'));
    expect(client.updates, isEmpty);
  });

  testWidgets('a stale revision keeps the typed value and offers a reload',
      (tester) async {
    final client = _Client()
      ..profile['residence_country'] = 'Iran'
      ..staleOnce = true;
    await _open(tester, client);
    await _edit(tester, 'ارتباطی و نشانی');
    await tester.enterText(_input('پلاک'), '7');
    await _tap(tester, find.text('ذخیره'));
    expect(find.textContaining('نسخهٔ تازه را دریافت کنید'), findsOneWidget);
    await _tap(tester, find.text('دریافت نسخه تازه'));
    expect(find.text('7'), findsOneWidget);
    expect(find.text('تغییر دیگران'), findsOneWidget);
    await _tap(tester, find.text('ذخیره'));
    expect(client.updates.single['values'], {'plaque': '7'});
    expect(client.updates.single['revision'], '2');
  });

  Map<String, dynamic> chart(List<Map<String, dynamic>> jobs) => {
        'department': [
          {'name': 'DEP-A', 'label': 'مالی'},
          {'name': 'DEP-B', 'label': 'فروش'},
        ],
        'job_title': [
          {'name': 'Accountant', 'label': 'حسابدار'},
          {'name': 'Seller', 'label': 'کارشناس فروش'},
        ],
        'chart_jobs': jobs,
      };

  testWidgets('a unit change clears a position of another unit',
      (tester) async {
    final client = _Client()
      ..options = chart([
        {
          'code': '1',
          'title': 'حسابدار',
          'department': 'DEP-A',
          'designation': 'Accountant'
        },
      ]);
    await _open(tester, client);
    await _edit(tester, 'اطلاعات سازمانی');
    await _pick(tester, 'واحد سازمانی', 'فروش');
    expect(_selected(tester, 'سمت (عنوان شغلی)').value, '');
    expect(_selected(tester, 'سمت (عنوان شغلی)').helperText, contains('پاک شد'));
  });

  testWidgets('designation choices use the master label, not a position title',
      (tester) async {
    final client = _Client()..options = chart([
      {'code': '1', 'title': 'مسئول حساب‌های شعبه',
        'department': 'DEP-A', 'designation': 'Accountant'},
    ]);
    await _open(tester, client);
    await _edit(tester, 'اطلاعات سازمانی');
    expect(_selected(tester, 'سمت (عنوان شغلی)').displayValue, 'حسابدار');
  });

  testWidgets('a job without a chart position is not shown as unrecorded',
      (tester) async {
    await _open(tester, _Client()..profile.remove('position_label'));
    await _tap(tester, find.text('اطلاعات پرسنلی'));
    await _tap(tester, find.text('اطلاعات سازمانی'));
    expect(find.text('در ساختار سازمانی تخصیص نیافته'), findsOneWidget);
  });

  testWidgets('a missing chart is named', (tester) async {
    await _open(tester, _Client()..options = chart([]));
    await _edit(tester, 'اطلاعات سازمانی');
    expect(_selected(tester, 'سمت (عنوان شغلی)').helperText,
        contains('ساختار سازمانی این دفتر هنوز تعریف نشده'));
  });

  testWidgets('a manager from the chart is read-only and shows its source',
      (tester) async {
    final client = _Client()
      ..profile['manager_editable'] = false
      ..profile['manager_source'] = 'chart';
    await _open(tester, client);
    await _edit(tester, 'اطلاعات سازمانی');
    expect(_select('مدیر مستقیم'), findsNothing);
    expect(find.text('ساختار سازمانی'), findsWidgets);
    expect(find.textContaining('تاریخ تخصیص مدیر'), findsNothing);
  });
}
