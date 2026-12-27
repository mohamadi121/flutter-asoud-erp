import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/hr/presentation/pages/salary_structure_settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements FrappeApiClient {}

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('persisted salary drafts load again in RTL at $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _Client();
      when(() => client.isAuthenticated).thenReturn(true);
      when(() => client.authenticationChanges).thenAnswer((_) => const Stream<bool>.empty());
      when(() => client.callAsoudMethod('asoud_erp.api.v1.payroll.payroll_options', data: {'company': 'Office'}))
        .thenAnswer((_) async => {'can_read_structures': true, 'can_read_components': false,
          'can_create_salary_preset': false, 'salary_presets': []});
      Future<Map<String, dynamic>> call() => client.callMethod('asoud_erp.api.v1.payroll.get_salary_setup', data: {
        'company': 'Office', 'kind': 'structure', 'search': '', 'state': '', 'start': 0,
      });
      when(call).thenAnswer((_) async => {'message': {'ok': true, 'data': {
        'company_id': 'Office', 'rows': [{'name': 'ساختار پیش‌نویس', 'docstatus': 0,
          'is_active': 'No', 'currency': 'IRR', 'revision': 'revision'}],
        'next_start': null, 'permissions': {'read': true, 'create': false},
      }}});
      Widget page() => MaterialApp(home: Directionality(textDirection: TextDirection.rtl,
        child: SalaryStructureSettingsPage(company: 'Office', client: client)));
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      expect(find.text('ساختار پیش‌نویس'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      expect(find.text('ساختار پیش‌نویس'), findsOneWidget);
      verify(call).called(2);
      expect(tester.takeException(), isNull);
    });
  }
}
