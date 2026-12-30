import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:asoud_erp/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:asoud_erp/features/dashboard/presentation/pages/operations_page.dart';
import 'package:asoud_erp/features/dashboard/presentation/pages/settings_dashboard_content.dart';
import 'package:asoud_erp/features/roles/presentation/access_profiles_page.dart';
import 'package:asoud_erp/features/base_setup/presentation/pages/base_accounting_setup_page.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariat_settings_page.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariats_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_role_client.dart';

class _SettingsClient extends Fake implements FrappeApiClient {
  _SettingsClient(this.roles);
  final List<String> roles;
  @override
  Stream<bool> get authenticationChanges => const Stream.empty();
  @override
  bool get isAuthenticated => true;
  @override
  Future<dynamic> callAsoudMethod(String method, {Map<String, dynamic>? data}) async {
    if (method != 'asoud_erp.api.v1.secretariats.list_secretariats') {
      throw UnsupportedError(method);
    }
    return {
      'company': 'دفتر نمونه',
      'counts': {'all': 0, 'active': 0, 'inactive': 0},
      'can_create': true, 'total': 0, 'next_start': null, 'items': [],
    };
  }
  @override
  Future<FrappeUserContext> getCurrentUser() async => FrappeUserContext(
        userId: 'user@asoud-demo.local',
        fullName: roles.contains('System Manager')
            ? 'مدیر سیستم'
            : 'مدیر منابع انسانی',
        roles: roles, permissions: [if (roles.contains('Administrator')) 'site.admin'],
      );
}

Widget settingsApp(
        List<String> roles) =>
    RepositoryProvider<FrappeApiClient>.value(
        value: _SettingsClient(roles),
        child: MaterialApp(
            theme: AsoudTheme.light,
            home: const Directionality(
                textDirection: TextDirection.rtl,
                child: SettingsDashboardContent(company: 'دفتر نمونه'))));

Widget app(Widget page, {FrappeApiClient? client}) =>
    RepositoryProvider<FrappeApiClient>.value(
        value: client ?? FakeRoleClient(),
        child: MaterialApp(
            theme: AsoudTheme.light,
            home:
                Directionality(textDirection: TextDirection.rtl, child: page)));

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('settings layout, roles and base setup routes at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final client = FakeRoleClient();
      await tester.pumpWidget(app(
          const DashboardPage(officeName: 'دفتر نمونه', offlinePreview: true),
          client: client));
      await tester.tap(find.widgetWithText(NavigationDestination, 'بیشتر'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsDashboardContent), findsOneWidget);
      expect(find.text('۱۲۴'), findsNothing);
      expect(find.text('Admin'), findsNothing);
      expect(tester.takeException(), isNull);
      for (var i = 0;
          i < 12 && find.text('کارتابل دسترسی').hitTestable().evaluate().isEmpty;
          i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -180));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('کارتابل دسترسی'));
      await tester.pumpAndSettle();
      // The destination remains navigable offline; the repository explains
      // that permission changes require an authenticated session.
      expect(find.byType(AccessProfilesPage), findsOneWidget);
      expect(find.text('مدیریت نقش‌ها'), findsNothing);
      expect(client.methods, isEmpty);
      expect(tester.takeException(), isNull);
      // Base setup remains available through Modules, not the renamed role card.
      await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsDashboardContent), findsOneWidget);
      await tester.ensureVisible(find.text('ماژول‌ها'));
      await tester.tap(find.text('ماژول‌ها'));
      await tester.pumpAndSettle();
      expect(find.byType(BaseAccountingSetupPage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'عملیات'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsDashboardContent), findsNothing);
      expect(find.byType(OperationsPage), findsOneWidget);
      expect(find.text('گزارش‌ها'), findsNothing);
      final navigation = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navigation.selectedIndex, 1);
      expect(navigation.destinations.cast<NavigationDestination>().map((item) => item.label),
          ['خانه', 'عملیات', 'کارهای من', 'کارتابل', 'بیشتر']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('settings remains accessible before office creation',
      (tester) async {
    await tester.pumpWidget(app(const DashboardPage(),
        client: _SettingsClient(const [
          'System Manager',
          'Accounts Manager',
          'HR Manager',
          'Employee',
        ])));
    await tester.tap(find.widgetWithText(NavigationDestination, 'بیشتر'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsDashboardContent), findsOneWidget);
    expect(find.text('انتخاب دفتر'), findsOneWidget);
    // The system-status cards are hidden outside the offline preview, so the
    // actions grid now fits inside the initial viewport.
    expect(find.text('مدیریت کاربران'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.widgetWithText(NavigationDestination, 'عملیات'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'گزارش‌ها'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsDashboardContent), findsOneWidget);
  });

  testWidgets('payment and sales quick actions open their destinations',
      (tester) async {
    await tester.pumpWidget(
      app(const DashboardPage(
          officeName: 'دفتر نمونه',
          offlinePreview: true,
          operationsOnly: true)),
    );
    await tester.pumpAndSettle();

    for (final title in ['دریافت و پرداخت', 'فاکتور فروش']) {
      await tester.dragUntilVisible(
        find.text(title),
        find.byType(Scrollable).first,
        const Offset(0, -180),
      );
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(find.text('به‌زودی'), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('hr-manager sees organization but no administrative settings tile',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(settingsApp(const ['HR Manager', 'Employee']));
    await tester.pumpAndSettle();
    for (final tile in [
      'مدیریت کاربران',
      'ماژول‌ها',
      'انواع درخواست',
      'کارتابل دسترسی',
      'گردش کار',
      'دبیرخانه',
      'منابع انسانی',
    ]) {
      expect(find.text(tile), findsNothing);
    }
    for (final tile in [
      'دفترها',
      'ساختار سازمانی',
      'ثبت درخواست‌ها',
      'کارتابل'
    ]) {
      expect(find.text(tile), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('administrator keeps the administrative settings tiles',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(settingsApp(const [
      'Administrator',
      'System Manager',
      'Accounts Manager',
      'HR Manager',
      'Employee',
    ]));
    await tester.pumpAndSettle();
    for (final tile in [
      'مدیریت کاربران',
      'ساختار سازمانی',
      'ماژول‌ها',
      'انواع درخواست',
      'کارتابل دسترسی',
      'گردش کار',
      'دبیرخانه',
    ]) {
      expect(find.text(tile), findsOneWidget);
    }
    await tester.ensureVisible(find.text('دبیرخانه'));
    await tester.tap(find.text('دبیرخانه'));
    await tester.pumpAndSettle();
    // The tile opens the secretariat home; the list lives under
    // «تنظیمات دبیرخانه» › «مدیریت دبیرخانه‌ها».
    expect(find.text('تنظیمات دبیرخانه'), findsOneWidget);
    await tester.tap(find.text('تنظیمات دبیرخانه'));
    await tester.pumpAndSettle();
    expect(find.byType(SecretariatSettingsPage), findsOneWidget);
    await tester.tap(find.text('مدیریت دبیرخانه‌ها'));
    await tester.pumpAndSettle();
    expect(find.byType(SecretariatsPage), findsOneWidget);
    expect(find.text('فهرست دبیرخانه‌ها'), findsOneWidget);
    expect(find.text('هنوز دبیرخانه‌ای تعریف نشده است.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
