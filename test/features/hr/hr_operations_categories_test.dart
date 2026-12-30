import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/hr/domain/hr_models.dart';
import 'package:asoud_erp/features/hr/domain/hr_repository.dart';
import 'package:asoud_erp/features/hr/presentation/pages/hr_home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client extends Fake implements FrappeApiClient {
  @override
  bool get isAuthenticated => true;
}

class _Hr extends Fake implements HrRepository {
  _Hr(this.value);
  final HrDashboard value;
  @override
  Future<HrDashboard> dashboard(String company) async => value;
}

const _employee = HrEmployee(id: 'EMP-TEST', name: 'کارمند نمونه', company: 'دفتر نمونه');

Widget _app(HrDashboard dashboard) => MultiRepositoryProvider(
      providers: [
        RepositoryProvider<FrappeApiClient>.value(value: _Client()),
        RepositoryProvider<HrRepository>.value(value: _Hr(dashboard)),
      ],
      child: const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: HrHomePage(company: 'دفتر نمونه'),
        ),
      ),
    );

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('HR categories preserve allowed entries at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(const HrDashboard(
        employee: _employee,
        managerAccess: true,
        officeRoles: ['System Manager'],
        access: {
          'personnel': true,
          'organization': true,
          'attendance': true,
          'leave_requests': true,
          'references': true,
          'hr.contract.issue': true,
          'hr.certificate.issue': true,
          'hr.introduction.issue': true,
          'hr.hiring.issue': true,
          'salary.settings.read': true,
          'salary.orders.view': true,
        },
      )));
      await tester.pumpAndSettle();
      expect(find.text('پرسنل و سازمان'), findsOneWidget);
      expect(find.text('حضور و کارکرد'), findsOneWidget);
      expect(find.text('مرخصی و پیگیری'), findsOneWidget);
      expect(find.text('اسناد کارگزینی'), findsOneWidget);
      expect(find.text('حقوق و مزایا'), findsOneWidget);
      expect(find.text('تنظیمات و مراجع'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('پرسنل و سازمان'));
      await tester.pumpAndSettle();
      expect(find.text('مدیریت پرسنل'), findsOneWidget);
      expect(find.text('ساختار سازمانی'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(find.text('پرسنل و سازمان'), findsOneWidget);
    });
  }

  testWidgets('essential entries follow explicit office access flags', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app(const HrDashboard(
      employee: _employee,
      access: {
        'hr.shifts': true,
        'hr.checkin_reviews': true,
        'hr.leave_balances': true,
        'hr.report_reviews': true,
      },
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حضور و کارکرد'));
    await tester.pumpAndSettle();
    expect(find.text('شیفت و برنامه کاری'), findsOneWidget);
    expect(find.text('بازبینی مغایرت تردد'), findsOneWidget);
    expect(find.text('حضور و غیاب'), findsNothing);
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مرخصی و پیگیری'));
    await tester.pumpAndSettle();
    expect(find.text('مانده و سوابق مرخصی'), findsOneWidget);
    expect(find.text('بررسی گزارش کار'), findsOneWidget);
    expect(find.text('درخواست‌های مرخصی'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no empty or unauthorized management categories', (tester) async {
    await tester.pumpWidget(_app(const HrDashboard(
      employee: _employee,
      officeRoles: ['Employee'],
      employmentState: 'linked',
    )));
    await tester.pumpAndSettle();
    expect(find.text('پرسنل و سازمان'), findsNothing);
    expect(find.text('حضور و کارکرد'), findsNothing);
    expect(find.text('اسناد کارگزینی'), findsNothing);
    expect(find.text('حقوق و مزایا'), findsNothing);
    expect(find.text('تنظیمات و مراجع'), findsNothing);
    await tester.tap(find.text('مرخصی و پیگیری'));
    await tester.pumpAndSettle();
    expect(find.text('گزارش کار روزانه'), findsOneWidget);
    expect(find.text('درخواست‌های مرخصی'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
