import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/offline/queued_offline_exception.dart';
import 'package:asoud_erp/core/utils/failure_message.dart';
import 'package:asoud_erp/features/parties/data/repositories/server_first_party_repository.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/features/accounting/domain/entities/detail_group.dart';
import 'package:asoud_erp/features/accounting/domain/repositories/detail_group_repository.dart';
import 'package:asoud_erp/features/parties/domain/entities/party_profile.dart';
import 'package:asoud_erp/features/parties/domain/repositories/party_repository.dart';
import 'package:asoud_erp/features/parties/presentation/pages/party_form_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_local_record_store.dart';

class _CapturingPartyRepository implements PartyRepository {
  PartyProfile? saved;
  Object? failure;
  List<PartyProfile> matches = const [];
  String? searchedCompany, searchedText;
  @override
  Future<PartyProfile> save(PartyProfile profile,
      {PartyRole? primaryRole, Set<String> detailGroups = const {}}) async {
    saved = profile;
    if (failure != null) throw failure!;
    return profile;
  }

  @override
  Future<FloatingDetail> createDetail(
          {required String title,
          required String type,
          required String detailGroup,
          required String profileId}) async =>
      FloatingDetail(
          id: '1',
          code: '${detailGroup}00001',
          title: title,
          type: type,
          groupId: detailGroup);

  @override
  Future<void> linkDetail(
      {required String detailId, required String profileId}) async {}

  @override
  Future<void> disableParty(String id) async {}

  @override
  Future<List<PartyProfile>> list(
      {String? company, PartyRole? role, String? search}) async {
    searchedCompany = company;
    searchedText = search;
    return matches;
  }

  @override
  Future<List<FloatingDetail>> listDetails(
          {String? detailGroup, String? search}) async =>
      const [];

  @override
  Future<String> previewNextCode(String detailGroup) async =>
      '${detailGroup}00001';
}

class _Client extends Mock implements FrappeApiClient {}

class _Groups implements DetailGroupRepository {
  @override
  Future<void> disableGroup(String id) async {}
  @override
  Future<List<DetailGroup>> getGroups() async => const [
        DetailGroup(id: 'people', code: '01000', title: 'اشخاص و شرکت‌ها'),
        DetailGroup(id: '30000', code: '30000', title: 'پرسنل'),
      ];
  @override
  Future<DetailGroup> saveGroup(
          {required String code, required String title, String? id}) async =>
      DetailGroup(id: id ?? code, code: code, title: title);
  @override
  Future<List<DetailGroup>> seedDefaults() => getGroups();
}

Future<void> _open(
    WidgetTester tester, PartyRole role, PartyRepository repository,
    {double width = 390,
    PartyProfile? profile,
    bool canEditFinancial = true,
    Map<String, dynamic> formOptions = const {}}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = _Client();
  when(() => client.isAuthenticated).thenReturn(false);
  when(() => client.callAsoudMethod(any(), data: any(named: 'data')))
      .thenAnswer((_) async => {
            'can_edit_financial': canEditFinancial,
            'gender': ['Male', 'Female'],
            'employment_type': ['Full-time', 'Part-time'],
            'department': ['Sales', 'Support'],
            'job_title': ['Sales Specialist'],
            'chart_jobs': [
              {'code': 'P-1', 'title': 'کارشناس فروش', 'department': 'Sales'},
              {'code': 'P-2', 'title': 'کارشناس فروش', 'department': 'Sales'},
              {
                'code': 'P-3',
                'title': 'کارشناس پشتیبانی',
                'department': 'Support'
              },
            ],
            'bank': ['Bank'],
            ...formOptions,
          });
  await tester.pumpWidget(MultiRepositoryProvider(
    providers: [
      RepositoryProvider<FrappeApiClient>.value(value: client),
      RepositoryProvider<PartyRepository>.value(value: repository),
      RepositoryProvider<DetailGroupRepository>.value(value: _Groups()),
    ],
    child: MaterialApp(
      theme: AsoudTheme.light,
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => PartyFormPage(
                        company: 'شرکت نمونه',
                        initialRole: role,
                        profile: profile))),
                child: const Text('باز کردن'),
              ),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('باز کردن'));
  await tester.pumpAndSettle();
}

Future<void> _expand(WidgetTester tester, String title) async {
  await tester.ensureVisible(find.text(title));
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('personnel edit loads the stored compound names', (tester) async {
    await _open(tester, PartyRole.employee, _CapturingPartyRepository(),
        profile: const PartyProfile(
          id: 'existing',
          kind: PartyKind.individual,
          displayName: 'نام‌نمایشی',
          firstName: 'محمد رضا',
          lastName: 'نوری زاده',
          roles: {PartyRole.employee},
        ));
    await _expand(tester, 'اطلاعات اصلی');
    final inputs = tester.widgetList<TextFormField>(find.byType(TextFormField));
    final values = inputs.map((field) => field.controller?.text).toList();
    expect(values, containsAll(['محمد رضا', 'نوری زاده']));
    expect(values, isNot(contains('رضا نوری زاده')));
  });

  testWidgets(
      'person edit shows missing shared code instead of guessing a detail',
      (tester) async {
    await _open(tester, PartyRole.employee, _CapturingPartyRepository(),
        profile: const PartyProfile(
          id: 'existing',
          kind: PartyKind.individual,
          displayName: 'پرسنل آزمایشی',
          roles: {PartyRole.employee},
          detailGroups: {'people', '30000'},
          floatingDetails: [
            FloatingDetail(
                id: '1',
                code: '800001',
                title: 'اول',
                type: 'Employee',
                groupId: 'people'),
            FloatingDetail(
                id: '2',
                code: '800002',
                title: 'دوم',
                type: 'Employee',
                groupId: '30000'),
          ],
        ));
    expect(find.text('ثبت نشده'), findsWidgets);
    expect(find.text('دریافت کد ممکن نشد'), findsNothing);
    expect(find.text('800001'), findsNothing);
  });
  testWidgets('person edit without picking a group sends no group',
      (tester) async {
    final repository = _CapturingPartyRepository();
    // An individual whose loaded detail_groups is empty: no floating detail.
    await _open(tester, PartyRole.customer, repository,
        profile: const PartyProfile(
          id: 'existing',
          kind: PartyKind.individual,
          displayName: 'علی رضایی',
          roles: {PartyRole.customer},
        ));
    await _expand(tester, 'اطلاعات اصلی');
    await tester.tap(find.text('ذخیره'));
    await tester.pumpAndSettle();
    expect(repository.saved, isNotNull);
    expect(repository.saved!.detailGroups, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('person edit keeps no group after adding the personnel role',
      (tester) async {
    final repository = _CapturingPartyRepository();
    await _open(tester, PartyRole.customer, repository,
        profile: const PartyProfile(
          id: 'existing',
          kind: PartyKind.individual,
          displayName: 'علی رضایی',
          roles: {PartyRole.customer},
        ));
    final grid = find.byType(GridView).first;
    await tester.ensureVisible(grid);
    await tester.tap(find.text('پرسنل').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ذخیره'));
    await tester.pumpAndSettle();
    expect(repository.saved, isNotNull);
    expect(repository.saved!.detailGroups, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'personnel can choose an existing person without entering a national ID',
      (tester) async {
    final repository = _CapturingPartyRepository()
      ..matches = const [
        PartyProfile(
            id: 'P-1',
            company: 'شرکت نمونه',
            kind: PartyKind.individual,
            displayName: 'علی اکبری',
            roles: {PartyRole.customer}),
        PartyProfile(
            id: 'P-2',
            company: 'دفتر دیگر',
            kind: PartyKind.individual,
            displayName: 'علی دفتر دیگر',
            roles: {PartyRole.customer}),
        PartyProfile(
            id: 'P-3',
            company: 'شرکت نمونه',
            kind: PartyKind.organization,
            displayName: 'شرکت علی',
            roles: {PartyRole.customer}),
      ];
    await _open(tester, PartyRole.employee, repository);
    await _expand(tester, 'اطلاعات اصلی و هویتی');
    final select = find.text('استفاده از شخص موجود در همین دفتر');
    await tester.ensureVisible(select);
    await tester.tap(select);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'نام یا کد ملی'), 'علی');
    await tester.tap(find.widgetWithText(FilledButton, 'جست‌وجو'));
    await tester.pumpAndSettle();
    expect(repository.searchedText, 'علی');
    expect(repository.searchedCompany, 'شرکت نمونه');
    expect(find.text('علی دفتر دیگر'), findsNothing);
    expect(find.text('شرکت علی'), findsNothing);
    await tester.tap(find.text('علی اکبری'));
    await tester.pumpAndSettle();
    final form = tester.widget<PartyFormPage>(find.byType(PartyFormPage));
    expect(form.profile?.id, 'P-1');
    expect(form.profile?.roles, contains(PartyRole.customer));
    expect(form.initialRole, PartyRole.employee);
    expect(repository.saved, isNull);
  });

  testWidgets(
      'personnel creation includes every reference field without opening-balance edits',
      (tester) async {
    await _open(tester, PartyRole.employee, _CapturingPartyRepository(),
        width: 320);
    for (final label in [
      'کد تفصیلی',
      'پرسنل',
      'مشتری',
      'تأمین‌کننده',
      'بازاریاب',
      'تنخواه‌گردان',
      'فروشنده',
      'صندوق'
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    const sections = <String, List<String>>{
      'اطلاعات اصلی و هویتی': [
        'نام *',
        'نام خانوادگی *',
        'نام مستعار',
        'کد ملی',
        'جنسیت',
        'تاریخ تولد',
        'شماره شناسنامه',
        'نام پدر',
        'محل صدور',
      ],
      'اطلاعات شغلی و سازمانی': [
        'نوع همکاری',
        'تاریخ شروع همکاری',
        'واحد سازمانی',
        'جایگاه سازمانی',
      ],
      'راه‌های ارتباطی': ['تلفن ثابت', 'تلفن دوم', 'ایمیل اصلی', 'وب‌سایت'],
      'آدرس و موقعیت': [
        'استان',
        'شهر',
        'نشانی کامل',
        'منطقه',
        'محله',
        'پلاک',
        'واحد',
        'کد پستی',
        'عرض جغرافیایی',
        'طول جغرافیایی',
      ],
      'اطلاعات مالی': [
        'سقف اعتبار (ریال)',
        'مانده اول دوره هنگام استقرار',
        'ندارد',
        'مانده بدهکار',
        'مانده بستانکار',
        'مبلغ',
      ],
      'اطلاعات بانکی': [
        'نام بانک',
        'نام صاحب حساب',
        'شماره شبا',
        'شماره حساب',
        'شماره کارت',
      ],
      'توضیحات': ['توضیحات تکمیلی (اختیاری)'],
    };
    for (final section in sections.entries) {
      await _expand(tester, section.key);
      for (final label in section.value) {
        expect(find.text(label), findsOneWidget,
            reason: '${section.key}: $label');
      }
      if (section.key == 'اطلاعات مالی') {
        expect(find.text('مانده بدهکار').hitTestable(), findsNothing);
        final amount = find.byWidgetPredicate(
          (widget) => widget is AppTextField && widget.label == 'مبلغ',
        );
        expect(tester.widget<AppTextField>(amount).readOnly, isTrue);
      }
      await _expand(tester, section.key);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'personnel financial and bank fields remain hidden without permission',
      (tester) async {
    await _open(tester, PartyRole.employee, _CapturingPartyRepository(),
        canEditFinancial: false);
    expect(find.text('اطلاعات مالی'), findsNothing);
    expect(find.text('اطلاعات بانکی'), findsNothing);
  });

  testWidgets('new personnel can save with only first and last names',
      (tester) async {
    final repository = _CapturingPartyRepository();
    await _open(tester, PartyRole.employee, repository, width: 320);
    expect(find.text('راه‌های ارتباطی'), findsOneWidget);
    expect(find.text('آدرس و موقعیت'), findsOneWidget);
    expect(find.text('اطلاعات مالی'), findsOneWidget);
    await _expand(tester, 'اطلاعات اصلی و هویتی');
    Finder input(String label) => find.descendant(
          of: find.byWidgetPredicate(
              (widget) => widget is AppTextField && widget.label == label),
          matching: find.byType(TextFormField),
        );
    expect(tester.widget<TextFormField>(input('شماره موبایل')).controller!.text, isEmpty);
    await tester.enterText(input('نام'), 'سارا');
    await tester.enterText(input('نام خانوادگی'), 'احمدی');
    repository.failure = StateError('test retry');
    await tester.tap(find.text('ذخیره'));
    await tester.pumpAndSettle();
    final requestId = repository.saved?.identityRequestId;
    expect(requestId, matches(RegExp(r'^[0-9a-f]{32}$')));
    repository.failure = null;
    await tester.tap(find.text('ذخیره'));
    await tester.pumpAndSettle();
    expect(repository.saved?.displayName, 'سارا احمدی');
    expect(repository.saved?.identityRequestId, requestId);
    expect(repository.saved?.employeeGender, isNull);
    expect(repository.saved?.birthDate, isNull);
    expect(repository.saved?.dateOfJoining, isNull);
    expect(repository.saved?.province, isNull);
    expect(repository.saved?.city, isNull);
  });
  for (final width in [320.0, 390.0, 430.0]) {
    for (final queued in ['exception', 'pending new', 'pending existing']) {
      testWidgets('$queued save waits for notice then closes at $width',
          (tester) async {
        final remote = _CapturingPartyRepository()
          ..failure = queued == 'exception'
              ? const QueuedOfflineException(localId: 'queued-party')
              : const ApiException(
                  kind: ApiFailureKind.network, message: 'offline');
        final repository = queued == 'exception'
            ? remote
            : ServerFirstPartyRepository(remote, local: FakeLocalRecordStore());
        await _open(tester, PartyRole.employee, repository,
            width: width,
            profile:
                _validProfile(queued == 'pending existing' ? 'PARTY-1' : null));
        await tester.tap(find.text('ذخیره'));
        // The saving spinner remains active behind the modal notice.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(_queuedNotice), findsOneWidget);
        expect(find.byType(PartyFormPage), findsOneWidget);
        await tester.tap(find.text('باشه'));
        await tester.pumpAndSettle();
        expect(find.byType(PartyFormPage), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
    for (final kind in [ApiFailureKind.forbidden, ApiFailureKind.validation]) {
      testWidgets('$kind keeps personnel form and values at $width',
          (tester) async {
        final failure = ApiException(
            kind: kind,
            statusCode: kind == ApiFailureKind.forbidden ? 403 : 417,
            message: 'سمت شغلی ثبت نشده است.');
        final repository = _CapturingPartyRepository()..failure = failure;
        await _open(tester, PartyRole.employee, repository,
            width: width, profile: _validProfile('PARTY-1'));
        await tester.tap(find.text('ذخیره'));
        await tester.pumpAndSettle();
        expect(find.byType(PartyFormPage), findsOneWidget);
        expect(find.text(failureMessage(failure)), findsOneWidget);
        await _expand(tester, 'اطلاعات اصلی');
        expect(find.widgetWithText(TextFormField, 'علی'), findsOneWidget);
        expect(find.text(_queuedNotice), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
    testWidgets('designation hint fits below both fields at $width',
        (tester) async {
      await _open(tester, PartyRole.employee, _CapturingPartyRepository(),
          width: width);
      await _expand(tester, 'اطلاعات شغلی و سازمانی');
      final hint = find.text(
          'ثبت اولیه بدون جایگاه امکان‌پذیر است. برای انتساب جایگاه، جنسیت، تاریخ تولد و تاریخ شروع همکاری را تکمیل کنید.');
      expect(hint, findsOneWidget);
      expect(
          tester.getTopLeft(hint).dy,
          greaterThanOrEqualTo(
              tester.getBottomLeft(find.byType(AppSelectField).last).dy));
      expect(tester.takeException(), isNull);
    });
    testWidgets('gender selection rebuilds at $width', (tester) async {
      await _open(tester, PartyRole.employee, _CapturingPartyRepository(),
          width: width);
      await tester.pumpAndSettle();
      await _expand(tester, 'اطلاعات اصلی و هویتی');
      final field = find.byWidgetPredicate(
          (widget) => widget is AppSelectField && widget.label == 'جنسیت');
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.text('مرد').last);
      await tester.pumpAndSettle();
      expect(tester.widget<AppSelectField>(field).displayValue, 'مرد');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the employee party form uses AppTextField and AppSelectField',
      (tester) async {
    await _open(tester, PartyRole.employee, _CapturingPartyRepository());
    await _expand(tester, 'اطلاعات شغلی و سازمانی');

    expect(find.text('واحد سازمانی'), findsOneWidget);
    expect(find.text('جایگاه سازمانی'), findsOneWidget);
    expect(find.byType(AppSelectField), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the shared party form selects a department-scoped position by ID',
      (tester) async {
    await _open(tester, PartyRole.employee, _CapturingPartyRepository());
    await _expand(tester, 'اطلاعات شغلی و سازمانی');
    final unit = find.widgetWithText(AppSelectField, 'واحد سازمانی');
    final position = find.widgetWithText(AppSelectField, 'جایگاه سازمانی');
    expect(tester.widget<AppSelectField>(position).enabled, isFalse);
    await tester.tap(unit);
    await tester.pumpAndSettle();
    await tester.tap(find.text('فروش').last);
    await tester.pumpAndSettle();
    await tester.tap(position);
    await tester.pumpAndSettle();
    expect(find.text('کارشناس پشتیبانی'), findsNothing);
    await tester.tap(find.text('کارشناس فروش').last);
    await tester.pumpAndSettle();
    expect(tester.widget<AppSelectField>(position).value, 'P-2');
    await tester.tap(unit);
    await tester.pumpAndSettle();
    await tester.tap(find.text('پشتیبانی').last);
    await tester.pumpAndSettle();
    expect(tester.widget<AppSelectField>(position).value, isEmpty);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('new assignments hide full and disabled positions at $width',
        (tester) async {
      await _open(tester, PartyRole.employee, _CapturingPartyRepository(),
          width: width, formOptions: {
        'chart_jobs': [
          {'code': 'FULL', 'title': 'تکمیل ظرفیت', 'department': 'Sales',
            'available_capacity': 0, 'department_disabled': false},
          {'code': 'DISABLED', 'title': 'واحد غیرفعال', 'department': 'Sales',
            'available_capacity': 1, 'department_disabled': true},
          {'code': 'OPEN', 'title': 'جایگاه آزاد', 'department': 'Sales',
            'designation': 'حسابدار', 'available_capacity': 1,
            'department_disabled': false},
        ],
        'job_title_labels': {'حسابدار': 'حسابدار'},
      });
      await _expand(tester, 'اطلاعات شغلی و سازمانی');
      final unit = find.widgetWithText(AppSelectField, 'واحد سازمانی');
      await tester.ensureVisible(unit);
      await tester.tap(unit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('فروش').last);
      await tester.pumpAndSettle();
      final position = find.widgetWithText(AppSelectField, 'جایگاه سازمانی');
      await tester.ensureVisible(position);
      await tester.tap(position);
      await tester.pumpAndSettle();
      expect(find.textContaining('تکمیل ظرفیت'), findsNothing);
      expect(find.textContaining('واحد غیرفعال'), findsNothing);
      await tester.tap(find.text('جایگاه آزاد'));
      await tester.pumpAndSettle();
      expect(tester.widget<AppSelectField>(position).value, 'OPEN');
      expect(find.text('سمت (عنوان شغلی): حسابدار'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the party form normalises Persian digits in the credit limit',
      (tester) async {
    final repository = _CapturingPartyRepository();
    await _open(tester, PartyRole.customer, repository);
    await _expand(tester, 'اطلاعات اصلی');
    Finder input(String label) => find.descendant(
          of: find.byWidgetPredicate(
              (widget) => widget is AppTextField && widget.label == label),
          matching: find.byType(TextFormField),
        );
    await tester.enterText(input('نام'), 'علی');
    await tester.enterText(input('نام خانوادگی'), 'رضایی');

    await _expand(tester, 'اطلاعات اصلی');
    await _expand(tester, 'اطلاعات مالی');
    // Persian digits must be parsed, otherwise creditLimit would be null.
    final creditField = find.byWidgetPredicate((widget) =>
        widget is AppTextField && widget.label.contains('سقف اعتبار'));
    await tester.enterText(
        find.descendant(of: creditField, matching: find.byType(TextFormField)),
        '۲۵۰۰۰۰۰۰');

    await tester.tap(find.text('ذخیره'));
    await tester.pumpAndSettle();

    expect(repository.saved, isNotNull);
    expect(repository.saved!.displayName, 'علی رضایی');
    expect(repository.saved!.creditLimit, 25000000);
    expect(tester.takeException(), isNull);
  });
}

const _queuedNotice = 'ذخیره روی گوشی انجام شد و هنوز به سرور ارسال نشده است';
PartyProfile _validProfile(String? id) => PartyProfile(
      id: id,
      kind: PartyKind.individual,
      displayName: 'علی رضایی',
      roles: const {PartyRole.employee},
      employeeGender: 'Male',
      birthDate: '1992-05-11',
      dateOfJoining: '2024-04-21',
    );
