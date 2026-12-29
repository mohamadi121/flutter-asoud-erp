import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/features/secretariats/data/secretariat_registers.dart';
import 'package:asoud_erp/features/secretariats/data/secretariat_repository.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariat_home_page.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariat_registers_page.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariat_settings_page.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariats_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'secretariat_details_page_test.dart' as directory;
import 'secretariat_registers_page_test.dart' show RegisterFixture;

class _HomeFixture extends RegisterFixture {
  bool multiple = false, offline = false, forbidden = false;
  final offsets = <int>[];

  Map<String, Object?> _second(String company) => {
        ...row(company),
        'id': 'internal-b',
        'title': 'دبیرخانه پشتیبانی',
      };

  @override
  Future<SecretariatPageData> list(
      {required String company,
      required SecretariatStatus status,
      required String search,
      int start = 0}) async {
    if (status == SecretariatStatus.inactive || search.isNotEmpty) {
      return super
          .list(company: company, status: status, search: search, start: start);
    }
    offsets.add(start);
    if (forbidden) {
      throw const ApiException(
          kind: ApiFailureKind.forbidden, message: 'denied');
    }
    final visible = active
        ? multiple
            ? 2
            : 1
        : 0;
    return SecretariatPageData.fromMap({
      'company': company,
      'can_create': false,
      'counts': {'all': visible, 'active': visible, 'inactive': 0},
      'total': visible,
      'next_start': multiple && start == 0 ? 1 : null,
      'items': [if (active) start == 0 ? row(company) : _second(company)],
    }, offline: offline, cached: offline);
  }

  @override
  Future<SecretariatDetails> details(String company, String id) {
    if (id != 'internal-b') return super.details(company, id);
    calls.add((company, id));
    return Future.value(SecretariatDetails.fromMap({
      ..._second(company),
      'company_name': company,
      'branches': <String>[],
      'can_edit': canEdit,
    }));
  }
}

Future<void> _open(WidgetTester tester, _HomeFixture fixture,
    {double width = 390}) async {
  await tester.binding.setSurfaceSize(Size(width, 1200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
      home: Builder(
          builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) => SecretariatHomePage(
                                company: directory.initialOffice,
                                repository: fixture))),
                    child: const Text('ورود آزمایشی')),
              ))));
  await tester.tap(find.text('ورود آزمایشی'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('settings grid uses RTL and selects the target register at $width',
        (tester) async {
      final fixture = _HomeFixture()..multiple = true;
      await _open(tester, fixture, width: width);
      await _tap(tester, 'تنظیمات دبیرخانه');
      expect(find.byType(SecretariatSettingsPage), findsOneWidget);
      expect(tester.getCenter(find.text('مدیریت دبیرخانه‌ها')).dx,
          greaterThan(tester.getCenter(find.text('مدیریت اعضا')).dx));
      expect(tester.getCenter(find.text('حوزه فعالیت')).dx,
          greaterThan(tester.getCenter(find.text('مدیریت دفاتر ثبت')).dx));
      expect(find.text('تنظیم شماره‌گذاری'), findsNothing);
      expect(tester.getCenter(find.text('اتصال گردش‌کارهای مکاتبات')).dx, closeTo(width / 2, 1));
      expect(find.byType(BottomNavigationBar), findsNothing);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await _tap(tester, 'دبیرخانه پشتیبانی');
      await _tap(tester, 'مدیریت دفاتر ثبت');
      expect(find.byType(SecretariatRegistersPage), findsOneWidget);
      expect(fixture.registerCalls.single.$2, 'internal-b');
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(SecretariatSettingsPage), findsOneWidget);
      expect(find.text('دبیرخانه پشتیبانی'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'sole eligible secretariat is selected and no operational total is invented at 320px',
      (tester) async {
    final fixture = _HomeFixture();
    await _open(tester, fixture, width: 320);
    expect(fixture.calls, [(directory.initialOffice, 'internal-a')]);
    expect(find.text('دبیرخانه مرکزی'), findsOneWidget);
    expect(find.text('دفتر کار: ${directory.initialOffice}'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(4));
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
    expect(tester.getCenter(find.text('نامه‌های وارده')).dx,
        greaterThan(tester.getCenter(find.text('مکاتبات داخلی')).dx));
    await _tap(tester, 'نامه‌های وارده');
    expect(find.text('ثبت نامه وارده'), findsOneWidget);
    // Formal operations require the signed-in server repository and its grants.
    expect(find.text('در دسترس نیست'), findsNWidgets(3));
    expect(find.text('به‌زودی'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'multiple active rows are paged and switching refreshes the scoped register filter',
      (tester) async {
    final fixture = _HomeFixture()..multiple = true;
    await _open(tester, fixture);
    expect(fixture.offsets, [0, 1]);
    expect(fixture.calls, isEmpty);
    await _tap(tester, 'انتخاب دبیرخانه');
    await _tap(tester, 'دبیرخانه مرکزی');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await _tap(tester, 'دبیرخانه پشتیبانی');
    expect(fixture.calls, [
      (directory.initialOffice, 'internal-a'),
      (directory.initialOffice, 'internal-b')
    ]);
    await _tap(tester, 'دفاتر ثبت');
    await _tap(tester, 'دفتر ثبت صادره');
    expect(find.byType(SecretariatRegistersPage), findsOneWidget);
    expect(fixture.registerCalls.single.$2, 'internal-b');
    expect(fixture.registerCalls.single.$4, RegisterType.outgoing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'existing directory remains reachable without an active secretariat',
      (tester) async {
    final fixture = _HomeFixture()..active = false;
    await _open(tester, fixture);
    expect(find.text('دبیرخانهٔ فعال و مجازی در این دفتر یافت نشد.'),
        findsOneWidget);
    await _tap(tester, 'تنظیمات دبیرخانه');
    await _tap(tester, 'مدیریت دبیرخانه‌ها');
    expect(find.byType(SecretariatsPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final forbidden in [false, true]) {
    testWidgets(
        'cached records or denied responses do not enable secretariat routes: $forbidden',
        (tester) async {
      final fixture = _HomeFixture()
        ..forbidden = forbidden
        ..offline = !forbidden;
      await _open(tester, fixture);
      expect(fixture.calls, isEmpty);
      expect(find.text('دبیرخانه مرکزی'), findsNothing);
      expect(
          find.text('تلاش دوباره'), forbidden ? findsNothing : findsOneWidget);
      await _tap(tester, 'تنظیمات دبیرخانه');
      await _tap(tester, 'مدیریت دبیرخانه‌ها');
      expect(find.byType(SecretariatsPage), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
