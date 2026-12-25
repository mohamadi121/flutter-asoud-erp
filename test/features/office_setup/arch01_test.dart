import 'package:asoud_erp/features/office_setup/data/models/office_model.dart';
import 'package:asoud_erp/features/office_setup/domain/repositories/office_repository.dart';
import 'package:asoud_erp/features/office_setup/presentation/cubit/offices_cubit.dart';
import 'package:asoud_erp/features/office_setup/presentation/pages/office_details_page.dart';
import 'package:asoud_erp/features/office_setup/presentation/pages/offices_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_office_repository.dart';

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('scoped branch view at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final office = OfficeModel.fromSetup({
        'company': 'شرکت', 'parent_company': 'گروه', 'branches': ['مرکز'],
        'coding_policy': {'scope': 'site', 'source': 'floating_detail'},
      });
      await tester.pumpWidget(MaterialApp(home: Directionality(
        textDirection: TextDirection.rtl, child: OfficeDetailsPage(office: office))));
      expect(find.text('شعبهٔ مرکز'), findsOneWidget);
      expect(find.text('ثبت شعبه در همین شرکت'), findsNothing);
      expect(find.text('سیاست کدگذاری'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  test('native parent and branches stay separate from legacy office', () {
    final office = OfficeModel.fromSetup({
      'company': 'A', 'parent_office': 'old', 'parent_company': 'H',
      'branches': ['north', 'south'], 'can_create_branch': true,
      'coding_policy': {'scope': 'site', 'source': 'floating_detail'},
    });
    expect(office.parentCompany, 'H');
    expect(office.parentOffice, 'old');
    expect(office.branches, ['north', 'south']);
    expect(OfficeModel.fromEntity(office).canCreateBranch, isTrue);
    expect(OfficeModel.fromSetup({'company': 'old'}).canCreateBranch, isFalse);
  });

  test('explicit company identity survives title and permission changes', () {
    final company = OfficeModel.fromSetup({
      'company': 'C-0003',
      'company_name': 'شرکت آبادی',
      'parent_company': 'G-0002',
      'branches': ['مرکز'],
      'can_create_branch': true,
    });
    final partial = OfficeModel.fromSetup({
      'company': 'C-0003',
      'office_saved': true,
    }, existing: company);
    expect(partial.companyId, 'C-0003');
    expect(partial.name, 'شرکت آبادی');
    expect(partial.parentCompany, 'G-0002');
    expect(partial.branches, ['مرکز']);
    expect(OfficeModel.fromEntity(partial).companyId, 'C-0003');
    expect(OfficeModel.fromSetup({'company': 'نسخهٔ قدیمی'}).name, 'نسخهٔ قدیمی');
  });

  testWidgets('branches are searchable under the company and groups lead the hierarchy', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final company = OfficeModel.fromSetup({
      'company': 'C-01',
      'company_name': 'شرکت آبادی',
      'parent_company': 'G-01',
      'branches': ['مرکز تهران'],
    });
    final group = OfficeModel.fromSetup({
      'company': 'G-01',
      'company_name': 'گروه آبادی',
      'is_group': true,
    });
    final offices = [company, group];
    await tester.pumpWidget(RepositoryProvider<OfficeRepository>.value(
      value: FakeOfficeRepository(offices: offices),
      child: MaterialApp(
        builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
        home: OfficesPage(initialState: OfficesState(
            status: OfficesStatus.success, offices: offices)),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('گروه آبادی')).dy,
        lessThan(tester.getTopLeft(find.text('شرکت آبادی')).dy));
    expect(find.text('زیرمجموعهٔ گروه آبادی'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('office-search')), 'مرکز تهران');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('office-card-C-01')), findsOneWidget);
    expect(find.byKey(const ValueKey('office-card-G-01')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
