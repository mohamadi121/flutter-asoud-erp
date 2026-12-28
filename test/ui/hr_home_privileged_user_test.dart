import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/hr/data/frappe_hr_repository.dart';
import 'package:asoud_erp/features/hr/domain/hr_models.dart';
import 'package:asoud_erp/features/hr/domain/hr_repository.dart';
import 'package:asoud_erp/features/hr/presentation/pages/hr_home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements FrappeApiClient {}

class _FailedHrRepository extends Fake implements HrRepository {
  @override
  Future<HrDashboard> dashboard(String company) => throw const ApiException(
        kind: ApiFailureKind.validation,
        message: 'No active Employee is linked to this user',
      );
}

Widget _app(FrappeApiClient client, HrRepository repository) =>
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<FrappeApiClient>.value(value: client),
        RepositoryProvider<HrRepository>.value(value: repository),
      ],
      child: MaterialApp(
        theme: AsoudTheme.light,
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: HrHomePage(company: 'شرکت نمونه آسود'),
        ),
      ),
    );

Future<void> _expectGroupEntries(
  WidgetTester tester,
  String group,
  List<String> entries,
) async {
  final category = find.text(group);
  await tester.ensureVisible(category);
  // A scroll jump needs a frame before tap uses the updated hit-test position.
  await tester.pumpAndSettle();
  expect(category.hitTestable(), findsOneWidget);
  await tester.tap(category.hitTestable());
  await tester.pumpAndSettle();
  for (final entry in entries) {
    expect(
      find.descendant(of: find.byType(ListTile), matching: find.text(entry)),
      findsOneWidget,
    );
  }
  await tester.tap(find.byIcon(Icons.chevron_right_rounded));
  await tester.pumpAndSettle();
  expect(category, findsOneWidget);
}

void main() {
  testWidgets('مدیر سیستم بدون پرونده کارمند همه خدمات منابع انسانی را می‌بیند',
      (tester) async {
    final client = _Client();
    when(() => client.isAuthenticated).thenReturn(true);
    final currentUserResponse = {
      'message': {
        'ok': true,
        'data': {
          'user_id': 'Administrator',
          'full_name': 'Administrator',
          'roles': ['System Manager'],
          'employee': null,
        },
        'meta': {'api_version': 'v1'},
      },
    };
    when(client.getCurrentUser).thenAnswer(
      (_) async => FrappeUserContext.fromJson(
        Map<String, dynamic>.from(
          currentUserResponse['message']!['data']! as Map,
        ),
      ),
    );

    when(() => client.callAsoudMethod('asoud_erp.api.v1.hr.get_dashboard', data: any(named: 'data')))
        .thenAnswer((_) async => {
          'employee': null, 'manager_access': true, 'office_roles': ['System Manager'],
          'access': {'personnel': true, 'organization': true, 'attendance': true,
            'references': true, 'leave_requests': true,
            'salary.orders.view': true, 'salary.orders.design': true, 'salary.settings.read': true},
          'pending_tasks': 2, 'unread_notifications': 3, 'unread_communications': 1,
        });

    await tester.binding.setSurfaceSize(const Size(390, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app(client, FrappeHrRepository(client)));
    await tester.pumpAndSettle();

    await _expectGroupEntries(tester, 'پرسنل و سازمان', ['مدیریت پرسنل']);
    await _expectGroupEntries(tester, 'مرخصی و پیگیری',
        ['درخواست‌های مرخصی', 'گزارش کار روزانه']);
    await _expectGroupEntries(tester, 'حضور و کارکرد', ['حضور و غیاب']);
    await _expectGroupEntries(tester, 'حقوق و مزایا',
        ['احکام تغییر حقوق و مزایا', 'تنظیمات حقوق و مزایا']);
    await tester.ensureVisible(find.text('اعلان‌ها'));
    expect(find.text('اعلان‌ها'), findsOneWidget);
    expect(find.text('پرونده من'), findsNothing);
    verify(() => client.callAsoudMethod(
          'asoud_erp.api.v1.hr.get_dashboard',
          data: any(named: 'data'),
        )).called(1);
  });

  testWidgets('مدیر منابع انسانی دارای پرونده نیز مرخصی و حضور را می‌بیند', (
    tester,
  ) async {
    final client = _Client();
    when(() => client.isAuthenticated).thenReturn(true);
    when(client.getCurrentUser).thenAnswer(
      (_) async => const FrappeUserContext(
        userId: 'hr-manager',
        fullName: 'مدیر منابع انسانی',
        roles: ['HR Manager', 'Employee'],
        employeeId: 'HR-EMP-0001',
      ),
    );
    when(
      () => client.callAsoudMethod(
        'asoud_erp.api.v1.hr.get_dashboard',
        data: any(named: 'data'),
      ),
    ).thenAnswer(
      (_) async => {
        'employee': {
          'name': 'مدیر منابع انسانی',
          'employee': 'HR-EMP-0001',
          'company': 'شرکت نمونه آسود',
        },
        'manager_access': true, 'office_roles': ['HR Manager', 'Employee'],
        'access': {'personnel': true, 'organization': true, 'attendance': true, 'leave_requests': true},
        'pending_tasks': 0,
        'unread_notifications': 0,
        'unread_communications': 0,
      },
    );

    await tester.pumpWidget(_app(client, FrappeHrRepository(client)));
    await tester.pumpAndSettle();

    await _expectGroupEntries(tester, 'مرخصی و پیگیری', ['درخواست‌های مرخصی']);
    await _expectGroupEntries(tester, 'حضور و کارکرد', ['حضور و غیاب']);
    expect(find.text('حقوق و مزایا'), findsNothing);
    expect(find.text('احکام تغییر حقوق و مزایا'), findsNothing);
    expect(find.text('تنظیمات حقوق و مزایا'), findsNothing);
  });

  testWidgets('خطای واقعی داشبورد دلیل فارسی و تلاش دوباره را نشان می‌دهد', (
    tester,
  ) async {
    final client = _Client();
    when(() => client.isAuthenticated).thenReturn(true);
    await tester.pumpWidget(_app(client, _FailedHrRepository()));
    await tester.pumpAndSettle();

    expect(find.text('تلاش دوباره'), findsOneWidget);
    expect(find.textContaining('حساب کاربری شما به پرسنل فعال متصل نیست'),
        findsOneWidget);
  });
}
