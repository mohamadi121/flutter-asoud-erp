import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/widgets/states.dart';
import 'package:asoud_erp/features/reports/presentation/pages/ledger_page.dart';
import 'package:asoud_erp/features/reports/presentation/pages/reports_hub_page.dart';
import 'package:asoud_erp/features/reports/presentation/pages/trial_balance_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements FrappeApiClient {}

Widget _app(Widget page, _Client client) => RepositoryProvider<FrappeApiClient>.value(
      value: client,
      child: MaterialApp(
        theme: AsoudTheme.light,
        builder: (_, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: page,
      ),
    );

const _administrator = FrappeUserContext(
  userId: 'admin@asoud-demo.local',
  fullName: 'مدیر سیستم',
  roles: ['Administrator', 'System Manager'],
        permissions: ['site.admin'],
);

const _hrManager = FrappeUserContext(
  userId: 'hr@asoud-demo.local',
  fullName: 'مدیر منابع انسانی',
  roles: ['HR Manager', 'Desk User'],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  late _Client client;

  setUp(() {
    client = _Client();
    when(() => client.isAuthenticated).thenReturn(true);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets(
        'administrator sees the ledger and trial-balance cards and each opens its page at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      when(() => client.getCurrentUser())
          .thenAnswer((_) async => _administrator);

      await tester.pumpWidget(_app(const ReportsHubPage(), client));
      await tester.pumpAndSettle();

      expect(find.text('دفتر کل'), findsOneWidget);
      expect(find.text('تراز آزمایشی'), findsOneWidget);
      // Reports with no real page must not appear as dead cards.
      expect(find.text('مرور حساب‌ها'), findsNothing);
      expect(find.text('گزارش‌های مالی'), findsNothing);

      await tester.tap(find.text('دفتر کل'));
      await tester.pumpAndSettle();
      expect(find.byType(LedgerPage), findsOneWidget);
    });

    testWidgets('trial-balance card opens its page at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      when(() => client.getCurrentUser())
          .thenAnswer((_) async => _administrator);

      await tester.pumpWidget(_app(const ReportsHubPage(), client));
      await tester.pumpAndSettle();

      await tester.tap(find.text('تراز آزمایشی'));
      await tester.pumpAndSettle();
      expect(find.byType(TrialBalancePage), findsOneWidget);
    });

    testWidgets(
        'hr-manager without accounting access sees the empty state at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      when(() => client.getCurrentUser()).thenAnswer((_) async => _hrManager);

      await tester.pumpWidget(_app(const ReportsHubPage(), client));
      await tester.pumpAndSettle();

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('دفتر کل'), findsNothing);
      expect(find.text('تراز آزمایشی'), findsNothing);
    });
  }

  testWidgets('an office-scoped refusal overrides a global accounting role', (tester) async {
    when(() => client.callAsoudMethod(
      'asoud_erp.api.v1.hr_operations.get_management_reports',
      data: {'company': 'Office B', 'group_by': 'department', 'start': 0, 'length': 20},
    )).thenAnswer((_) async => {
      'reports': <Map<String, dynamic>>[],
      'operations': {'attendance': false, 'leave': false, 'reviews': false},
      'today': DateTime.now().toIso8601String().substring(0, 10),
    });
    when(() => client.getCurrentUser()).thenAnswer((_) async => const FrappeUserContext(
      userId: 'accounts@example.com', fullName: 'حسابدار', roles: ['Accounts User'],
      permissions: ['reports.scope_checked'],
    ));
    await tester.pumpWidget(_app(const ReportsHubPage(company: 'Office B'), client));
    await tester.pumpAndSettle();
    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.text('دفتر کل'), findsNothing);
  });

  testWidgets('reports hub does not offer financial reports in offline preview',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    when(() => client.isAuthenticated).thenReturn(false);

    await tester.pumpWidget(_app(const ReportsHubPage(), client));
    await tester.pumpAndSettle();

    expect(find.byType(ReportsHubPage), findsOneWidget);
    expect(find.byType(ComingSoonState), findsOneWidget);
    expect(find.text('دفتر کل'), findsNothing);
    expect(find.text('تراز آزمایشی'), findsNothing);
  });
}
