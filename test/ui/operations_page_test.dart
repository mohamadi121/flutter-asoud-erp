import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/accounting/presentation/pages/accounting_home_page.dart';
import 'package:asoud_erp/features/dashboard/presentation/pages/operations_page.dart';
import 'package:asoud_erp/features/hr/presentation/pages/hr_home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client implements FrappeApiClient {
  List<String> roles = ['System Manager'];
  String currentOffice = 'دفتر الف';
  bool secretariatAllowed = true;
  bool hrAllowed = true;
  bool hrForbidden = false;
  String? hrResponseOffice;
  bool online = true;

  @override
  bool get isAuthenticated => true;

  @override
  Future<dynamic> callAsoudMethod(String method,
      {Map<String, dynamic>? data}) async {
    if (!online) {
      throw const ApiException(
          kind: ApiFailureKind.network, message: 'offline');
    }
    return switch (method) {
      'asoud_erp.api.v1.auth.current_user' => {
          'user_id': 'operator@example.test',
          'full_name': 'کاربر آزمایشی',
          'roles': roles,
          'permissions': [if (roles.contains('System Manager')) 'site.admin'],
          'employee': null,
        },
      'asoud_erp.api.v1.setup.list_offices' => {
          'selected_office': currentOffice,
          'offices': [
            {'company': currentOffice, 'office_type': 'Legal'},
          ],
        },
      'asoud_erp.api.v1.hr.get_navigation_access' => hrForbidden
          ? throw const ApiException(
              kind: ApiFailureKind.forbidden, message: 'denied')
          : {
              'company': hrResponseOffice ?? currentOffice,
              'allowed': hrAllowed,
            },
      'asoud_erp.api.v1.secretariats.list_secretariats' => secretariatAllowed
          ? {
              'company': currentOffice,
              'can_create': false,
              'counts': {'all': 0, 'active': 0, 'inactive': 0},
              'total': 0,
              'next_start': null,
              'items': [],
            }
          : throw const ApiException(
              kind: ApiFailureKind.forbidden, message: 'denied'),
      _ => throw StateError(method),
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(_Client client) => RepositoryProvider<FrappeApiClient>.value(
      value: client,
      child: const MaterialApp(
        home: Scaffold(body: OperationsPage(company: 'دفتر الف')),
      ),
    );

void main() {
  for (final width in [320.0, 390.0, 430.0, 760.0]) {
    testWidgets('keeps module cards in one RTL row at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(_Client()));
      await tester.pumpAndSettle();
      Finder card(String label) =>
          find.ancestor(of: find.text(label), matching: find.byType(Card));
      final hr = tester.getCenter(card('منابع انسانی'));
      final finance = tester.getCenter(card('مالی و حسابداری'));
      expect(hr.dx, greaterThan(finance.dx));
      expect(hr.dy, finance.dy);
      expect(find.text('۳ ماژول'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Arabic search matches Persian and persists after navigation',
      (tester) async {
    await tester.pumpWidget(_app(_Client()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'حسابداري');
    await tester.pump();
    expect(find.text('۱ ماژول'), findsOneWidget);
    expect(find.text('دبیرخانه'), findsNothing);
    await tester.tap(find.text('مالی و حسابداری'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountingHomePage), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();
    expect(find.text('نتایج جست‌وجو'), findsOneWidget);
    await tester.tap(find.byTooltip('پاک کردن جست‌وجو'));
    await tester.pump();
    expect(find.text('تمام ماژول‌ها'), findsOneWidget);
  });

  testWidgets('rechecks access before opening a previously visible card',
      (tester) async {
    final client = _Client();
    await tester.pumpWidget(_app(client));
    await tester.pumpAndSettle();
    client.roles = ['HR Manager'];
    await tester.tap(find.text('مالی و حسابداری'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountingHomePage), findsNothing);
    expect(find.text('منابع انسانی'), findsOneWidget);
    expect(find.text('مالی و حسابداری'), findsNothing);
  });

  testWidgets('HR entry uses the server decision without an Employee or manager role',
      (tester) async {
    final client = _Client()..roles = ['HR User'];
    await tester.pumpWidget(_app(client));
    await tester.pumpAndSettle();
    expect(find.text('منابع انسانی'), findsOneWidget);
    expect(find.text('۱ ماژول'), findsOneWidget);

    // A grant can be revoked while the Operations page is open.
    client.hrAllowed = false;
    await tester.tap(find.text('منابع انسانی'));
    await tester.pumpAndSettle();
    expect(find.byType(HrHomePage), findsNothing);
    expect(find.text('منابع انسانی'), findsNothing);
    expect(find.text('دسترسی به این ماژول تغییر کرده است.'), findsOneWidget);
  });

  testWidgets('HR server denial overrides manager roles without hiding other modules',
      (tester) async {
    for (final forbidden in [false, true]) {
      final client = _Client()
        ..hrAllowed = false
        ..hrForbidden = forbidden;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_app(client));
      await tester.pumpAndSettle();
      expect(find.text('منابع انسانی'), findsNothing);
      expect(find.text('مالی و حسابداری'), findsOneWidget);
      expect(find.text('دبیرخانه'), findsOneWidget);
    }
  });

  testWidgets('rejects an HR decision for a different office', (tester) async {
    final client = _Client()..hrResponseOffice = 'دفتر ب';
    await tester.pumpWidget(_app(client));
    await tester.pumpAndSettle();
    expect(find.text('منابع انسانی'), findsNothing);
    expect(find.text('دریافت اطلاعات ناموفق بود'), findsOneWidget);
  });

  testWidgets('respects secretariat server denial and rejects a stale office',
      (tester) async {
    final client = _Client()..secretariatAllowed = false;
    await tester.pumpWidget(_app(client));
    await tester.pumpAndSettle();
    expect(find.text('دبیرخانه'), findsNothing);
    expect(find.text('۲ ماژول'), findsOneWidget);
    client.currentOffice = 'دفتر ب';
    await tester.tap(find.text('مالی و حسابداری'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountingHomePage), findsNothing);
    expect(find.text('مالی و حسابداری'), findsNothing);
    expect(find.textContaining('دفتر جاری تغییر کرده'), findsOneWidget);
  });

  testWidgets('network error is not an empty catalog and can be retried',
      (tester) async {
    final client = _Client()..online = false;
    await tester.pumpWidget(_app(client));
    await tester.pumpAndSettle();
    expect(find.text('دریافت اطلاعات ناموفق بود'), findsOneWidget);
    expect(find.text('ماژول مجازی در دسترس نیست'), findsNothing);
    client.online = true;
    await tester.tap(find.text('تلاش دوباره'));
    await tester.pumpAndSettle();
    expect(find.text('۳ ماژول'), findsOneWidget);
  });
}
