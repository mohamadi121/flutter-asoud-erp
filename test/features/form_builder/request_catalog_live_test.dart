import 'dart:io';

import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/form_builder/form_repository.dart';
import 'package:asoud_erp/features/workflows/data/generic_request_repository.dart';
import 'package:asoud_erp/features/workflows/presentation/pages/generic_request_page.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_local_record_store.dart';

class _Network extends HttpOverrides {}

/// Opt-in; the existing isolated HTTP runner supplies a synthetic fixture.
void main() {
  String? env(String key) => Platform.environment['ASOUD_LIVE_CATALOG_$key'];

  testWidgets('a real catalog selection starts its configured workflow',
      (tester) async {
    final server = Uri.parse(env('URL')!);
    expect(server.host, anyOf('127.0.0.1', 'localhost'));
    expect(server.port, 8011);
    final company = env('COMPANY')!;
    final subject = 'E2E Flutter catalog ${GenericRequestRepository.requestId().substring(8, 24)}';
    SharedPreferences.setMockInitialValues({});
    debugPrint('Live catalog: signing in');
    final client = (await tester.runAsync(() async {
      final dio = Dio(BaseOptions(baseUrl: server.toString()));
      dio.httpClientAdapter = IOHttpClientAdapter(createHttpClient: () =>
          HttpOverrides.runWithHttpOverrides(HttpClient.new, _Network())
            ..findProxy = (_) => 'DIRECT');
      final client = FrappeClient(baseUrl: server.toString(), apiKey: '',
          apiSecret: '', dio: dio);
      addTearDown(() => dio.close(force: true));
      await client.login(username: env('USER')!, password: env('PASSWORD')!)
          .timeout(const Duration(seconds: 25));
      return client;
    }))!;
    final repo = GenericRequestRepository(client, company,
        store: FakeLocalRecordStore());
    addTearDown(repo.dispose);

    expect(client.isAuthenticated, isTrue);
    debugPrint('Live catalog: reading fixture');
    final fixtureTitle = await tester.runAsync(() async {
      final catalog = await FormRepository(client, company).registrationList('Request');
      expect(catalog.allowed, isTrue);
      return catalog.rows.firstWhere((row) =>
          '${row['title']}'.startsWith('E2E- فرم آزمایشی ثبت ') &&
          '${row['title']}'.endsWith(' catalog'))['title'] as String;
    });
    expect(fixtureTitle, isNotNull);
    await tester.binding.setSurfaceSize(const Size(390, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(RepositoryProvider<FrappeApiClient>.value(
      value: client,
      child: MaterialApp(
        theme: AsoudTheme.light,
        home: GenericRequestsPage(company: company,
            personalWorkspace: true, repository: repo),
      ),
    ));

    Future<void> waitFor(Finder finder) async {
      for (var attempt = 0; attempt < 120; attempt++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (finder.evaluate().isNotEmpty) return;
        await tester.runAsync(() => Future<void>.delayed(
            const Duration(milliseconds: 90)));
      }
      expect(finder, findsOneWidget);
    }

    final create = find.text('ثبت درخواست جدید');
    await waitFor(create);
    await tester.tap(create);
    final title = find.byWidgetPredicate((widget) =>
        widget is Text && widget.data == fixtureTitle);
    final search = find.widgetWithText(TextField, 'جست‌وجوی قالب فرم...');
    await waitFor(search);
    await tester.enterText(search, fixtureTitle!);
    await waitFor(title);
    await tester.ensureVisible(title);
    await tester.tap(title);
    debugPrint('Live catalog: opening the selected form');

    final subjectField = find.widgetWithText(TextFormField, 'عنوان ثبت *');
    await waitFor(subjectField);
    await tester.enterText(subjectField, subject);
    await tester.enterText(find.descendant(
      of: find.byKey(const ValueKey('amount')), matching: find.byType(TextFormField),
    ), '2700');
    await tester.enterText(find.descendant(
      of: find.byKey(const ValueKey('reason')), matching: find.byType(TextFormField),
    ), 'E2E live Flutter');
    final review = find.text('بررسی و ادامه');
    await tester.ensureVisible(review);
    await tester.tap(review);
    final send = find.text('ارسال درخواست');
    await waitFor(send);
    await tester.tap(send);
    await waitFor(find.text('درخواست ثبت شد.'));
    debugPrint('Live catalog: checking created workflow');

    await tester.runAsync(() async {
      final page = await repo.workspacePage(search: subject);
      final request = page.items.singleWhere((row) => row.subject == subject);
      final detail = await repo.detail(request.name);
      expect(detail['workflow_definition'], env('DEFINITION'));
      expect(detail['workflow_instance'], startsWith('WFI-'));
    });
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: env('URL') == null);
}
