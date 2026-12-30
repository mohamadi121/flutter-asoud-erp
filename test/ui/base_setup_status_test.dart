import 'package:asoud_erp/core/auth/capabilities.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/base_setup/presentation/pages/base_accounting_setup_page.dart';
import 'package:asoud_erp/features/office_setup/domain/entities/office.dart';
import 'package:asoud_erp/features/office_setup/domain/repositories/office_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final partyAccess in [true, false]) {
    testWidgets('base accounting shortcuts honor separate access and party grants $partyAccess', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final caps = Capabilities.fromRoles(const ['Accounts Manager'], permissions: [
        'access.scope_checked', 'business.scope_checked',
        if (partyAccess) 'party.read' else 'access.manage',
      ]);
      await tester.pumpWidget(MaterialApp(home: AccountingBaseSetupPage(
        officeName: 'دفتر آزمایشی', capabilities: caps,
        status: Office(name: 'دفتر آزمایشی', type: OfficeType.legal, fiscalYearStart: DateTime(2026)),
      )));
      await tester.pumpAndSettle();
      expect(find.text('اشخاص و شرکت‌ها'), partyAccess ? findsOneWidget : findsNothing);
      expect(find.text('کارتابل دسترسی'), partyAccess ? findsNothing : findsOneWidget);
    });
  }

  testWidgets('future purchase and sales modules do not redirect to parties', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: BaseAccountingSetupPage(
      officeName: 'دفتر آزمایشی', offlinePreview: true)));
    await tester.pumpAndSettle();
    for (final title in ['خرید و تدارکات', 'فروش و درآمد']) {
      final tile = find.ancestor(of: find.text(title), matching: find.byType(InkWell));
      expect(tester.widget<InkWell>(tile).onTap, isNull);
    }
  });

  testWidgets('وضعیت راه‌اندازی پس از خطا با تلاش دوباره تکمیل می‌شود',
      (tester) async {
    final repository = _RetryOfficeRepository();
    await tester.pumpWidget(
      RepositoryProvider<OfficeRepository>.value(
        value: repository,
        child: MaterialApp(
          locale: const Locale('fa'),
          theme: AsoudTheme.light,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: BaseAccountingSetupPage(officeName: 'شرکت نمونه آسود'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('دریافت وضعیت راه‌اندازی ناموفق بود.'), findsOneWidget);
    expect(find.text('تلاش دوباره'), findsOneWidget);

    await tester.tap(find.text('تلاش دوباره'));
    await tester.pumpAndSettle();

    expect(repository.statusCalls, 2);
    expect(find.text('راه‌اندازی دفتر کامل شده است.'), findsOneWidget);
    expect(find.textContaining('وضعیت تکمیل از'), findsNothing);
    expect(find.text('33,'), findsNothing);
    final progress = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(progress.value, 1);
  });
}

class _RetryOfficeRepository implements OfficeRepository {
  int statusCalls = 0;

  @override
  Future<Office?> getDefaultOffice() async {
    statusCalls++;
    if (statusCalls == 1) throw Exception('network');
    return Office(
      name: 'شرکت نمونه آسود',
      type: OfficeType.legal,
      fiscalYearStart: DateTime(2026),
      setupComplete: true,
    );
  }

  @override
  Future<Office> createOffice(Office office) => throw UnimplementedError();

  @override
  Future<List<Office>> listOffices() => throw UnimplementedError();

  @override
  Future<Office> setDefaultOffice(Office office) => throw UnimplementedError();

  @override
  Future<Office> updateOffice(String id, Office office) =>
      throw UnimplementedError();
}
