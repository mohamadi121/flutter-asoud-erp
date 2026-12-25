import 'package:asoud_erp/features/office_setup/data/models/office_model.dart';
import 'package:asoud_erp/features/office_setup/presentation/pages/office_details_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
