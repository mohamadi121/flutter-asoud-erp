import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/office_setup/data/repositories/frappe_office_repository.dart';
import 'package:asoud_erp/features/office_setup/presentation/pages/person_policy_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const company = String.fromEnvironment('ASOUD_E2E_COMPANY');
  testWidgets('ذخیرهٔ سیاست شرکت آزمایشی و بازیابی نسخهٔ قبلی', (tester) async {
    final client = FrappeClient(baseUrl: E2e.url, apiKey: '', apiSecret: '');
    await client.login(username: E2e.user, password: E2e.password);
    addTearDown(client.logout);
    final repo = FrappeOfficeRepository(client);
    Future<Map<String, dynamic>> current() async => (await repo.listOffices())
        .singleWhere((o) => o.name == company)
        .codingPolicy;
    final original = await current();
    expect(original['can_edit'], isTrue);
    final prefix = original['prefix'] == 'QA-' ? 'TEST-' : 'QA-';
    Map<String, dynamic>? updated;
    addTearDown(() async {
      if (updated == null) return;
      await repo.savePolicy(company, {
        'revision': updated!['revision'],
        for (final k in [
          'prefix',
          'suffix',
          'allocation',
          'width',
          'start',
          'allow_override',
          'manual_role'
        ])
          k: original[k],
      });
      expect((await current())['revision'], original['revision']);
    });
    await tester.pumpWidget(MaterialApp(
        home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          body: SingleChildScrollView(
              child: PersonPolicyEditor(
        policy: original,
        save: (values) async {
          final result = await repo.savePolicy(company, values);
          updated = result;
          return result;
        },
      ))),
    )));
    await tester.enterText(find.byKey(const Key('prefix')), prefix);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tapVisible(tester, find.text('ذخیرهٔ سیاست'));
    await waitFor(tester, find.text('سیاست شرکت برای ثبت‌های جدید ذخیره شد.'));
    expect((await current())['prefix'], prefix);
  }, skip: E2e.skipReason != null || company.isEmpty);
}
