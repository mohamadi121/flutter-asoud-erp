import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/core/widgets/asoud_form.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:asoud_erp/features/parties/domain/entities/party_profile.dart';
import 'package:asoud_erp/features/parties/domain/repositories/party_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_record_store.dart';

class _Client extends Fake implements FrappeApiClient {
  _Client({this.modern = false, this.allowOverride = true,
    this.canAssignManual = true, this.optionsFail = false, this.candidateFirstName = 'رضا'});

  final bool modern, allowOverride, canAssignManual, optionsFail;
  final String? candidateFirstName;
  final registrations = <Map<String, dynamic>>[];
  final searches = <Map<String, dynamic>>[];
  final accountRequests = <Map<String, dynamic>>[];

  @override
  bool get isAuthenticated => true;
  @override
  Future<dynamic> callAsoudMethod(String method,
          {Map<String, dynamic>? data}) async {
    if (method.endsWith('list_offices')) {
      return {'offices': [
        {'company': 'office', 'company_name': 'دفتر فعال'},
        {'company': 'office-2', 'company_name': 'شرکت مقصد', 'branches': ['شعبه نمونه']},
      ]};
    }
    if (optionsFail) throw const ApiException(kind: ApiFailureKind.network, message: 'قطع ارتباط');
    return {
      'gender': ['Female', 'Male'],
      if (!modern) ...{'personnel_registration': false, 'personnel_registration_version': 1},
      if (modern) ...{
        'personnel_registration': true,
        'personnel_registration_version': 2,
        'employment_type': ['Full-time'],
        'employment_type_labels': {'Full-time': 'تمام‌وقت'},
        'coding_policy': {
          'allow_override': allowOverride,
          'can_assign_manual': canAssignManual,
        },
      },
    };
  }

  @override
  Future<Map<String, dynamic>> callMethod(String method,
      {Map<String, dynamic>? data}) async {
    if (method.endsWith('search_verified_personnel')) {
      searches.add(data!);
      return {'message': {'ok': true, 'data': [
        {'profile_id': 'PARTY-12', 'display_name': 'رضا تأییدشده',
          if (candidateFirstName != null) 'first_name': candidateFirstName,
          'employee_id': 'EMP-12',
          'gender': 'Male', 'birth_date': '1990-01-01'},
      ]}};
    }
    if (method.endsWith('manage_personnel_account')) {
      accountRequests.add(data!);
      if (accountRequests.length == 1) {
        throw const ApiException(kind: ApiFailureKind.network, message: 'قطع ارتباط');
      }
      return {'message': {'ok': true, 'data': {
        'employee_id': 'EMP-14', 'company_id': 'office-2',
        'user_id': 'new.user@example.test', 'account_created': true,
        'activation': {'method': 'invite', 'sent_to': 'new.user@example.test'},
      }}};
    }
    expect(method, 'asoud_erp.api.v1.hr_onboarding.register_personnel');
    registrations.add(data!);
    final number = data['personnel_number'] ?? 'EMP-TEST-0007';
    return {'message': {'ok': true, 'data': {
      'profile_id': 'PARTY-12', 'person_id': 'PERSON-12', 'shared_person_code': '0004',
      'employee_id': 'EMP-14', 'company_id': data['company'], 'branch_id': data['branch'],
      'personnel_number': number, 'effective_personnel_number': number, 'user_id': null,
    }}};
  }
}

class _People extends Fake implements PartyRepository {
  _People({this.existing = const [], this.review = false, this.queued = false});
  final List<PartyProfile> existing;
  final bool review;
  final bool queued;
  final saved = <PartyProfile>[];

  @override
  Future<List<PartyProfile>> list(
          {String? company, PartyRole? role, String? search}) async =>
      existing;

  @override
  Future<PartyProfile> save(PartyProfile profile,
      {PartyRole? primaryRole, Set<String> detailGroups = const {}}) async {
    saved.add(profile);
    return PartyProfile(
        id: 'PARTY-9',
        company: profile.company,
        kind: profile.kind,
        displayName: profile.displayName,
        roles: profile.roles,
        identityReviewRequired: review,
        pendingSync: queued);
  }
}

Future<void> _open(WidgetTester tester, _People people,
    {double width = 390, double scale = 1, double height = 900,
      _Client? client}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(RepositoryProvider<PartyRepository>.value(
      value: people,
      child: MaterialApp(
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: Directionality(
                  textDirection: TextDirection.rtl, child: child!)),
          home: PersonnelCreatePage(
              company: 'office',
              repository: PersonnelRepository(client ?? _Client(),
                  local: FakeLocalRecordStore())))));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _input(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is AppTextField && w.label == label),
    matching: find.byType(TextFormField));

void main() {
  testWidgets('options failure never silently selects legacy registration', (tester) async {
    final people = _People();
    final client = _Client(modern: true, optionsFail: true);
    await _open(tester, people, height: 1900, client: client);
    expect(people.saved, isEmpty);
    expect(client.registrations, isEmpty);
    final button = tester.widget<TextButton>(find.widgetWithText(TextButton,
        'ذخیرهٔ پروندهٔ اولیه برای تکمیل بعدی'));
    expect(button.onPressed, isNotNull);
    expect(find.textContaining('تلاش دوباره'), findsWidgets);
    expect(tester.widget<AsoudFormPage>(find.byType(AsoudFormPage)).canSave, isFalse);
  });

  testWidgets(
      'a prior employment needs a dedicated number policy, and manual input needs permission',
      (tester) async {
    final client = _Client(modern: true, canAssignManual: false);
    await _open(tester, _People(), height: 1900, client: client);
    expect(_input('شماره پرسنلی اختصاصی'), findsNothing);
    await tester.enterText(_input('کد ملی'), '۰۴۹۹۳۷۰۸۹۹');
    await _tap(tester, find.text('جست‌وجوی شخص موجود'));
    await _tap(tester, find.textContaining('رضا تأییدشده').last);
    expect(
        find.text('سرور برای همکاری جدید شمارهٔ پرسنلی مستقل اختصاص می‌دهد.'),
        findsOneWidget);
    expect(_input('شماره پرسنلی اختصاصی'), findsNothing);
    final joining = find.byWidgetPredicate(
        (w) => w is AsoudFormDateField && w.label == 'تاریخ شروع همکاری');
    tester.widget<AsoudFormDateField>(joining).controller.text = '2026-03-21';
    await _tap(tester, find.text('ثبت همکاری'));
    expect(client.registrations.single, isNot(contains('personnel_number')));
    expect(find.text('همکاری ثبت شد'), findsOneWidget);
    expect(find.textContaining('EMP-TEST-'), findsOneWidget);
  });

  testWidgets(
      'a company that disallows dedicated numbers retains the prior file and blocks a second employment',
      (tester) async {
    final client = _Client(modern: true, allowOverride: false);
    await _open(tester, _People(), height: 1900, client: client);
    await tester.enterText(_input('کد ملی'), '۰۴۹۹۳۷۰۸۹۹');
    await _tap(tester, find.text('جست‌وجوی شخص موجود'));
    await _tap(tester, find.textContaining('رضا تأییدشده').last);
    expect(
        find.text(
            'سیاست شرکت برای این شخص اجازهٔ ثبت همکاری دیگری را نمی‌دهد.'),
        findsOneWidget);
    expect(find.text('بازکردن پروندهٔ همکاری قبلی'), findsOneWidget);
    expect(tester.widget<AsoudFormPage>(find.byType(AsoudFormPage)).canSave,
        isFalse);
    expect(client.registrations, isEmpty);
  });

  testWidgets('a verified identity can register in a selected company and branch without a User',
      (tester) async {
    final client = _Client(modern: true, candidateFirstName: null);
    final fallback = _People();
    await _open(tester, fallback, height: 1900, client: client);
    Future<void> pick(String label, String value) async {
      final select = find.byWidgetPredicate((w) => w is AppSelectField && w.label == label);
      await _tap(tester, find.descendant(of: select, matching: find.byType(InkWell)).first);
      await _tap(tester, find.text(value).last);
    }

    await pick('شرکت', 'شرکت مقصد');
    await tester.enterText(_input('کد ملی'), '۰۴۹۹۳۷۰۸۹۹');
    await _tap(tester, find.text('جست‌وجوی شخص موجود'));
    await _tap(tester, find.textContaining('رضا تأییدشده').last);
    expect(client.searches.single, {'company': 'office-2', 'search': '0499370899'});
    expect(_input('کد ملی'), findsNothing);
    expect(_input('نام'), findsNothing);
    await pick('شعبه', 'شعبه نمونه');
    await pick('نوع استخدام', 'تمام‌وقت');
    await tester.enterText(_input('شماره پرسنلی اختصاصی'), '۰۰۰۷');
    final joining = find.byWidgetPredicate(
        (w) => w is AsoudFormDateField && w.label == 'تاریخ شروع همکاری');
    tester.widget<AsoudFormDateField>(joining).controller.text = '2026-03-21';
    await _tap(tester, find.text('ثبت همکاری'));

    final input = client.registrations.single;
    expect(input, containsPair('company', 'office-2'));
    expect(input, containsPair('branch', 'شعبه نمونه'));
    expect(input, containsPair('employment_type', 'Full-time'));
    expect(input, containsPair('personnel_number', '0007'));
    expect(input, containsPair('profile_id', 'PARTY-12'));
    expect(input, containsPair('new_employment', true));
    expect(input, isNot(contains('first_name')));
    expect(input, containsPair('account_mode', 'none'));
    expect(input, isNot(contains('national_id')));
    expect(input, isNot(contains('email')));
    expect(input['identity_request_id'], isNotEmpty);
    expect(fallback.saved, isEmpty);
    expect(find.text('همکاری ثبت شد'), findsOneWidget);
    expect(find.text('ایجاد حساب کاربری'), findsOneWidget);
    expect(find.text('0007'), findsOneWidget);

    await _tap(tester, find.text('ایجاد حساب کاربری'));
    await tester.enterText(_input('ایمیل ورود'), 'new.user@example.test');
    await _tap(tester, find.text('ایجاد و ارسال دعوت‌نامه'));
    expect(find.text('ایجاد و ارسال دعوت‌نامه'), findsOneWidget);
    expect(client.registrations, hasLength(1));
    await _tap(tester, find.text('ایجاد و ارسال دعوت‌نامه'));
    expect(find.text('حساب کاربری ایجاد شد و دعوت‌نامه ارسال شد.'), findsOneWidget);
    expect(client.registrations, hasLength(1));
    expect(client.accountRequests, hasLength(2));
    expect(client.accountRequests.last, containsPair('employee_id', 'EMP-14'));
  });

  testWidgets('a queued initial profile never claims an assigned personnel number', (tester) async {
    final people = _People(queued: true);
    await _open(tester, people);
    await tester.enterText(_input('نام'), 'سارا');
    await tester.enterText(_input('نام خانوادگی'), 'نمونه');
    await _tap(tester, find.text('ذخیره'));
    expect(find.text('ذخیره روی گوشی انجام شد و هنوز به سرور ارسال نشده است'), findsOneWidget);
    expect(find.text('همکاری ثبت شد'), findsNothing);
    expect(find.text('شماره پرسنلی'), findsNothing);
    expect(people.saved, hasLength(1));
  });

  testWidgets('a new person is saved as personnel and identity review is told',
      (tester) async {
    final people = _People(review: true);
    await _open(tester, people);
    await tester.enterText(_input('نام'), 'سارا');
    await tester.enterText(_input('نام خانوادگی'), 'نمونه');
    await tester.enterText(_input('موبایل'), '۰۹۱۲۳۴۵۶۷۸۹');
    await _tap(tester, find.text('ذخیره'));
    expect(find.textContaining('بررسی هویت'), findsOneWidget);
    final person = people.saved.single;
    expect(person.roles, {PartyRole.employee});
    expect(person.mobile, '09123456789');
    expect(person.identityRequestId, isNotEmpty);
  });

  testWidgets('a name is required before anything is written', (tester) async {
    final people = _People();
    await _open(tester, people);
    await _tap(tester, find.text('ذخیره'));
    expect(people.saved, isEmpty);
    expect(find.text('نام را وارد کنید.'), findsOneWidget);
  });

  testWidgets('an existing person gets the role and keeps their data',
      (tester) async {
    const person = PartyProfile(
        id: 'PARTY-3',
        revision: 'r1',
        company: 'office',
        kind: PartyKind.individual,
        displayName: 'رضا نمونه',
        roles: {PartyRole.customer},
        address: 'نشانی',
        iban: 'IR000000000000000000000000');
    final people = _People(existing: [person]);
    await _open(tester, people);
    await tester.enterText(_input('کد ملی'), '0499370899');
    await _tap(tester, find.text('جست‌وجوی شخص موجود'));
    await _tap(tester, find.text('رضا نمونه'));
    await _tap(tester, find.text('افزودن'));
    final saved = people.saved.single;
    expect(saved.id, 'PARTY-3');
    expect(saved.revision, 'r1');
    expect(saved.roles, {PartyRole.customer, PartyRole.employee});
    expect(saved.address, 'نشانی');
    expect(saved.bankChanged, isFalse);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('the add screen fits $width with large text', (tester) async {
      await _open(tester, _People(), width: width, scale: 1.3);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
