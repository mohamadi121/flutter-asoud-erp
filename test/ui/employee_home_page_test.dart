import '../helpers/authorized_test_client.dart';
import 'dart:async';

import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/auth/data/account_repository.dart';
import 'package:asoud_erp/features/auth/domain/entities/login_state.dart';
import 'package:asoud_erp/features/auth/presentation/pages/admin_profile_page.dart';
import 'package:asoud_erp/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:asoud_erp/features/employee/data/self_service_repository.dart';
import 'package:asoud_erp/features/employee/presentation/pages/employee_home_page.dart';
import 'package:asoud_erp/features/employee/presentation/pages/employee_shell.dart';
import 'package:asoud_erp/features/employee/presentation/pages/my_attendance_page.dart';
import 'package:asoud_erp/features/hr/data/personnel_file_repository.dart';
import 'package:asoud_erp/features/hr/data/personnel_repository.dart';
import 'package:asoud_erp/features/hr/domain/personnel_file.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:asoud_erp/features/employee/presentation/pages/my_info_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_account_repository.dart';

class _Client extends Mock implements FrappeApiClient {}

class _OfficeFiles extends _Files {
  final pending = <String, Completer<EmployeeHome>>{};

  @override
  Future<EmployeeHome> myDailyWork(String company) =>
      pending.putIfAbsent(company, Completer<EmployeeHome>.new).future;

  void finish(String company) => pending[company]!.complete(
        EmployeeHome.fromJson({'name': 'Staff $company'}),
      );
}

class _Files extends Fake implements PersonnelFileRepository {
  @override
  void clearDailyWork() {}
  @override
  Future<EmployeeHome> myDailyWork(String company) async =>
      EmployeeHome.fromJson({
        'name': 'امیر موفق',
        'date': '2026-09-25',
        'employment_link': 'linked',
        'attendance_today': {
          'status': 'checked_in',
          'in': '2026-09-25T08:02:00+03:30'
        },
        'work_report_today': 'Under Review',
        'pending_requests': 2,
        'daily_links': {'profile': true, 'attendance': true, 'report': true},
        'notifications': {
          'unread': 1,
          'items': [
            {'title': 'اعلان نمونه', 'read': false}
          ]
        },
      });

  @override
  Future<EmployeeHome> myHome() async => EmployeeHome.fromJson({
        'profile_id': 'PARTY-1',
        'employee': 'HR-EMP-00042',
        'name': 'امیر موفق',
        'designation': 'کارشناس فروش',
        'department_name': 'فروش',
        'company': 'Tabaan',
        'date': '2026-09-25',
        'counts': {
          'open_requests': 2,
          'open_tasks': 1,
          'unread_notifications': 3,
          'pending_leave_applications': 0,
          'leave_remaining': 8,
        },
        'announcements': [
          {
            'name': 'N1',
            'title': 'جلسه عمومی',
            'summary': 'پنجشنبه ساعت ۱۰ در سالن اجتماعات',
            'date': '2026-09-24 09:00:00',
          }
        ],
      });

  @override
  Future<PersonnelFile> myFile() async => PersonnelFile.fromJson({
        'profile_id': 'PARTY-1',
        'header': {'name': 'امیر موفق', 'employee_code': 'HR-EMP-00042'},
      });

  @override
  Future<List<Announcement>> announcements() async => [];
}

class _AttendanceClient extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => true;
  @override
  Stream<bool> get authenticationChanges => idleTestAuthenticationChanges();
  @override
  Future<FrappeUserContext> getCurrentUser() async =>
      const FrappeUserContext(userId: 'staff@example.com', fullName: 'Staff', roles: [], company: 'Tabaan');
  @override
  Future<dynamic> callAsoudMethod(String method, {Map<String, dynamic>? data}) async => {
    'company': 'Tabaan', 'daily_links': {'attendance': true, 'attendance_create': true},
  };
}

class _SelfService extends Fake implements SelfServiceRepository {
  @override
  FrappeApiClient get client => _AttendanceClient();
  @override
  bool get isLocal => false;
  final calls = <String>[];
  @override
  DateTime? get attendanceToday => null;

  @override
  String? get attendanceState => 'ok';

  @override
  Map<String, dynamic>? get workSummary => null;

  @override
  Future<CheckinResult> checkin(String logType, {DateTime? occurredAt, String? requestId}) async {
    calls.add(logType);
    return CheckinResult.accepted;
  }

  @override
  Future<List<Map<String, dynamic>>> checkins(
          {String? fromDate, String? toDate}) async =>
      [
        {'log_type': 'IN', 'time': '2026-09-25 08:02:00'}
      ];
  @override
  Future<List<Map<String, dynamic>>> checkinReviews() async => [];

  @override
  Future<List<Map<String, dynamic>>> pendingCheckins() async => [];

  @override
  Future<List<Map<String, dynamic>>> attendance(
          String fromDate, String toDate) async =>
      [
        {'attendance_date': '2026-09-24', 'status': 'Present'}
      ];
}

class _AdminFiles extends _Files {
  String name = 'مریم احمدی';

  @override
  Future<EmployeeHome> myDailyWork(String company) async =>
      EmployeeHome.fromJson({
        'name': name,
        'admin_identity': true,
        'employment_link': 'unlinked',
        'daily_links': {'profile': true},
      });

  @override
  Future<EmployeeHome> myHome() async => EmployeeHome.fromJson({
        'profile_id': 'PERSON-ADMIN',
        'admin_identity': true,
        'name': name,
        'designation': 'مدیر کل سیستم',
        'company': 'Tabaan',
      });

  @override
  Future<PersonnelFile> myFile() async => PersonnelFile.fromJson({
        'profile_id': 'PERSON-ADMIN',
        'admin_identity': true,
        'can_edit': true,
        'detail': {
          'profile': {
            'id': 'PERSON-ADMIN',
            'display_name': name,
            'company': 'Tabaan',
            'needs_employee_details': true,
          },
          'records': [],
          'revision': 'admin-revision',
          'can_edit': true,
        },
        'header': {
          'name': name,
          'designation': 'مدیر کل سیستم',
          'company': 'Tabaan'
        },
      });

  @override
  Future<PersonnelFile> file(String profileId) => myFile();
}

class _AdminPeople extends Fake implements PersonnelRepository {
  _AdminPeople(this.files);
  final _AdminFiles files;
  String? savedProfile;
  @override
  bool get localDemo => false;
  @override
  Future<Map<String, dynamic>> profileOptions(String id) async => {};
  @override
  Future<Map<String, dynamic>> update(
      String id, Map<String, dynamic> values, String revision) async {
    expect(revision, 'admin-revision');
    savedProfile = id;
    files.name = values['display_name'] as String;
    return {};
  }
}

Widget _app(Widget page, {AccountRepository? accounts, PersonnelRepository? people}) {
  final client = _Client();
  when(() => client.isAuthenticated).thenReturn(false);
  return MultiRepositoryProvider(
    providers: [
      RepositoryProvider<FrappeApiClient>.value(value: client),
      if (accounts != null)
        RepositoryProvider<AccountRepository>.value(value: accounts),
      if (people != null)
        RepositoryProvider<PersonnelRepository>.value(value: people),
    ],
    child: MaterialApp(
        theme: AsoudTheme.light,
        home: Directionality(textDirection: TextDirection.rtl, child: page)),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('daily work clears previous data on an office switch',
      (tester) async {
    final files = _OfficeFiles();
    final office = ValueNotifier('A');
    addTearDown(office.dispose);
    await tester.pumpWidget(_app(Scaffold(
      body: ValueListenableBuilder<String>(
        valueListenable: office,
        builder: (_, company, __) => EmployeeHomePage(
          company: company,
          dailyWork: true,
          files: files,
          selfService: _SelfService(),
        ),
      ),
    )));
    files.finish('A');
    await tester.pumpAndSettle();
    expect(find.text('Staff A'), findsOneWidget);

    office.value = 'B';
    await tester.pump();
    expect(find.text('Staff A'), findsNothing);
    expect(files.pending.keys, ['A', 'B']);
    files.finish('B');
    await tester.pumpAndSettle();
    expect(find.text('Staff B'), findsOneWidget);
    expect(find.text('Staff A'), findsNothing);
  });

  testWidgets('administrator opens the same read-only own dossier from daily work',
      (tester) async {
    final accounts = FakeAccountRepository(
      state: const LoginState(userId: 'Administrator', isSystemAdmin: true),
      profile: const AccountProfile(
          username: 'Administrator',
          firstName: 'مریم',
          lastName: 'احمدی',
          mobile: '09123456789'),
    );
    final files = _AdminFiles();
    final people = _AdminPeople(files);
    await tester.pumpWidget(_app(
      RepositoryProvider<PersonnelFileRepository>.value(
        value: files,
        child: const DashboardPage(officeName: 'Tabaan'),
      ),
      accounts: accounts,
      people: people,
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'کارهای من'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2);
    await tester.tap(find.text('پرونده من'));
    await tester.pumpAndSettle();
    expect(find.byType(MyInfoPage), findsOneWidget);
    expect(find.byType(PersonnelDetailPage), findsOneWidget);
    for (final tab in ['نمای کلی', 'اطلاعات پرسنلی', 'سوابق', 'مدارک']) {
      expect(find.text(tab), findsOneWidget);
    }
    await tester.tap(find.text('اطلاعات پرسنلی'));
    await tester.pumpAndSettle();
    for (final section in ['اطلاعات فردی', 'اطلاعات سازمانی', 'اطلاعات استخدامی',
        'قراردادها', 'حقوق و مزایا', 'حضور و غیاب']) {
      expect(find.text(section), findsWidgets);
    }
    await tester.tap(find.text('قراردادها'));
    await tester.pumpAndSettle();
    expect(find.textContaining('قراردادی ثبت نشده است'), findsOneWidget);
    expect(find.text('افزودن قرارداد'), findsNothing);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('اطلاعات فردی'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('ویرایش اطلاعات فردی'), findsNothing);
    expect(find.byType(AdminProfilePage), findsNothing);
    expect(accounts.lastSave, isEmpty);
    expect(people.savedProfile, isNull);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.byType(MyInfoPage), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('مریم احمدی'), findsOneWidget);
  });
  for (final width in [320.0, 390.0]) {
    testWidgets('employee home at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final opened = <int>[];
      await tester.pumpWidget(_app(Scaffold(
          body: EmployeeHomePage(
              company: 'Tabaan',
              files: _Files(),
              selfService: _SelfService(),
              onOpenTab: opened.add))));
      await tester.pumpAndSettle();
      expect(find.text('آسود'), findsOneWidget);
      expect(find.text('خانه من'), findsOneWidget);
      expect(find.text('امیر موفق'), findsOneWidget);
      expect(find.text('کارشناس فروش · فروش'), findsOneWidget);
      expect(find.textContaining('۱۴۰'), findsWidgets);
      expect(find.text('برنامه هفتگی من'), findsOneWidget);
      expect(find.descendant(of: find.byType(Badge), matching: find.text('۳')),
          findsOneWidget);
      await tester.scrollUntilVisible(find.text('نیازمند اقدام من'), 150,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('نیازمند اقدام من'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('عملیات'), 150,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('عملیات'));
      await tester.pumpAndSettle();
      for (final label in [
        'درخواست‌ها',
        'حضور و غیاب',
        'گزارش کار',
        'مکاتبات',
        'پرونده من',
        'مدارک'
      ]) {
        await tester.scrollUntilVisible(find.text(label), 150,
            scrollable: find.byType(Scrollable).first);
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await tester.scrollUntilVisible(find.text('درخواست‌ها'), -150,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(Badge), matching: find.text('۲')),
          findsOneWidget);
      await tester.tap(find.text('درخواست‌ها'));
      expect(opened, [2]);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byTooltip('پرونده من'), -150,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('پرونده من'));
      await tester.pumpAndSettle();
      expect(find.byType(MyInfoPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('shell shows the five destinations and the more tab',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app(EmployeeShell(
        company: 'Tabaan', files: _Files(), selfService: _SelfService())));
    await tester.pumpAndSettle();
    for (final label in [
      'خانه',
      'درخواست‌ها',
      'کارهای من',
      'کارتابل',
      'بیشتر'
    ]) {
      expect(find.widgetWithText(NavigationDestination, label), findsOneWidget,
          reason: label);
    }
    await tester.tap(find.widgetWithText(NavigationDestination, 'کارهای من'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2);
    expect(find.text('امیر موفق'), findsOneWidget);
    final tiles = find.byType(GridView);
    for (final label in [
      'درخواست‌ها',
      'حضور و غیاب',
      'گزارش کار',
      'مکاتبات',
      'پرونده من',
      'مدارک'
    ]) {
      expect(find.descendant(of: tiles, matching: find.text(label)),
          findsOneWidget,
          reason: label);
    }
    await tester.scrollUntilVisible(find.text('اعلان نمونه'), 180,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('اعلان نمونه'), findsOneWidget);
    expect(find.text('وضعیت کاری امروز'), findsOneWidget);
    expect(find.text('ورود ثبت شده · ۰۸:۰۲'), findsOneWidget);
    expect(find.widgetWithText(NavigationDestination, 'ایجاد'), findsNothing);
    await tester.tap(find.widgetWithText(NavigationDestination, 'بیشتر'));
    await tester.pumpAndSettle();
    for (final label in [
      'پرونده من',
      'مدارک من',
      'اعلان‌های من',
      'اطلاعیه‌های سازمان'
    ]) {
      expect(find.widgetWithText(ListTile, label), findsOneWidget,
          reason: label);
    }
    // «کارتابل» is a bottom destination, not a duplicate row in «بیشتر».
    expect(find.widgetWithText(ListTile, 'کارتابل'), findsNothing);
    await tester.tap(find.text('حضور و غیاب'));
    await tester.pumpAndSettle();
    expect(find.byType(MyAttendancePage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('more tab renders without overflow at 320 px', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app(EmployeeShell(
        company: 'Tabaan', files: _Files(), selfService: _SelfService())));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'بیشتر'));
    await tester.pumpAndSettle();
    // Every row of the more tab is visible and the tab title is present.
    for (final label in [
      'پرونده من',
      'مدارک من',
      'حضور و غیاب',
      'گزارش کار',
      'اعلان‌های من',
      'حساب کاربری · امنیت حساب',
      'اطلاعیه‌های سازمان'
    ]) {
      await tester.scrollUntilVisible(find.text(label), 150,
          scrollable: find.byType(Scrollable).first);
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('attendance page records a check-in', (tester) async {
    final service = _SelfService();
    await tester.pumpWidget(_app(
        MyAttendancePage(repository: service, today: DateTime(2026, 9, 25))));
    await tester.pumpAndSettle();
    expect(find.text('حاضر'), findsOneWidget);
    expect(find.textContaining('آخرین ثبت: ورود'), findsOneWidget);
    await tester.tap(find.text('ثبت ورود'));
    await tester.pumpAndSettle();
    expect(service.calls, ['IN']);
    expect(find.text('ورود ثبت شد.'), findsOneWidget);
  });
}
