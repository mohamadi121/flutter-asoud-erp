import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/core/widgets/bank_fields.dart';
import 'package:asoud_erp/core/widgets/states.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_page.dart';
import 'package:asoud_erp/features/parties/presentation/pages/party_form_page.dart';
import 'package:asoud_erp/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e.dart';

// Run only against a disposable local site: it creates a person each time.
// The account needs System Manager, the only role the app lets write personnel.
const _company = String.fromEnvironment('ASOUD_E2E_COMPANY');
const _unit = String.fromEnvironment('ASOUD_E2E_UNIT');
const _job = String.fromEnvironment('ASOUD_E2E_JOB');

/// Seconds to hold each screen so that the host can capture it.
const _hold = int.fromEnvironment('ASOUD_E2E_SHOTS');

Future<void> shot(WidgetTester tester, String name) async {
  if (_hold == 0) return;
  await tester.pumpAndSettle();
  debugPrint('SHOT:$name');
  await Future<void>.delayed(const Duration(seconds: _hold));
  await tester.pump();
}

/// The page finished loading, without an error state or a raw failure.
Future<void> settled(WidgetTester tester) async {
  final busy = find.byWidgetPredicate((w) =>
      w is CircularProgressIndicator || w is LinearProgressIndicator);
  final deadline = DateTime.now().add(const Duration(seconds: 45));
  await tester.pump(const Duration(milliseconds: 300));
  while (busy.evaluate().isNotEmpty && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(busy, findsNothing, reason: 'still loading');
  await tester.pumpAndSettle();
  expect(find.byType(ErrorState), findsNothing);
  for (final raw in ['Exception', 'Error', 'Traceback', 'null']) {
    expect(find.textContaining(raw), findsNothing);
  }
}

Finder input(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is AppTextField && w.label == label),
    matching: find.byType(TextFormField));
Finder select(String label) =>
    find.byWidgetPredicate((w) => w is AppSelectField && w.label == label);
String textOf(WidgetTester tester, String label) =>
    tester.widget<TextFormField>(input(label)).controller!.text;
String valueOf(WidgetTester tester, String label) =>
    tester.widget<AppSelectField>(select(label)).value ?? '';

Future<void> type(WidgetTester tester, String label, String value) async {
  await waitFor(tester, input(label));
  await tester.ensureVisible(input(label));
  await tester.enterText(input(label), value);
  await tester.pumpAndSettle();
}

Future<void> openSheet(WidgetTester tester, String label) async {
  // The list is disabled until the server's options arrive.
  await waitFor(tester, select(label));
  final deadline = DateTime.now().add(const Duration(seconds: 45));
  while (!tester.widget<AppSelectField>(select(label)).enabled &&
      DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tapVisible(tester,
      find.descendant(of: select(label), matching: find.byType(InkWell)).first);
}

Finder get sheetOptions => find.byWidgetPredicate((w) =>
    w is ListTile &&
    w.key is ValueKey<String> &&
    (w.key! as ValueKey<String>).value.startsWith('option-'));

Future<void> choose(WidgetTester tester, String label, String value) async {
  await openSheet(tester, label);
  final search = find.widgetWithText(TextField, 'جست‌وجو');
  if (search.evaluate().isNotEmpty) {
    await tester.enterText(search, value);
    await tester.pumpAndSettle();
  }
  final option = find.byKey(ValueKey('option-$value'));
  if (option.evaluate().isEmpty) {
    await tester.scrollUntilVisible(option, 250,
        scrollable: find.byType(Scrollable).last);
  }
  await tapVisible(tester, option);
}

/// The province and city lists have their own searchable sheet.
Future<void> pickPlace(WidgetTester tester, String label, String value) async {
  await waitFor(tester, select(label));
  await openSheet(tester, label);
  await tester.enterText(
      find.widgetWithText(TextField, 'جست‌وجوی $label'), value);
  await tester.pumpAndSettle();
  await tapVisible(tester, find.widgetWithText(ListTile, value).first);
}

/// The view pages build their cards only when scrolled to.
Future<void> reveal(WidgetTester tester, Finder finder) async {
  final half = tester.view.physicalSize / tester.view.devicePixelRatio / 2;
  for (var i = 0; i < 20 && finder.evaluate().isEmpty; i++) {
    await tester.dragFrom(
        Offset(half.width, half.height), const Offset(0, -300));
    await tester.pumpAndSettle();
  }
  expect(finder, findsWidgets);
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
}

/// Back to the office's dashboard, whatever was opened on top of it.
Future<void> goHome(WidgetTester tester) async {
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  for (var i = 0; i < 8 && find.byType(NavigationBar).evaluate().isEmpty; i++) {
    navigator.pop();
    await tester.pumpAndSettle();
  }
}

Future<void> back(WidgetTester tester) async {
  await tapVisible(tester, find.byTooltip('بازگشت').last);
}

Future<void> save(WidgetTester tester) async {
  await tapVisible(tester, find.text('ذخیره').last);
}

Finder tabBar(String label) => find.descendant(
    of: find.byType(NavigationBar), matching: find.text(label));

String letters(int number) {
  const alphabet = 'ابتجدرسکلم';
  return '$number'.split('').map((d) => alphabet[int.parse(d)]).join();
}

String nationalId(int seed) {
  final digits = [
    for (final d in '$seed'.padLeft(9, '1').substring(0, 9).split(''))
      int.parse(d)
  ];
  var sum = 0;
  for (var i = 0; i < 9; i++) {
    sum += digits[i] * (10 - i);
  }
  final rest = sum % 11;
  return '${digits.join()}${rest < 2 ? rest : 11 - rest}';
}

/// A synthetic IBAN with a valid check number.
String iban(int seed) {
  final bban = '017${'$seed'.padLeft(19, '0')}';
  final check = 98 - (BigInt.parse('${bban}182700') % BigInt.from(97)).toInt();
  return '${'$check'.padLeft(2, '0')}$bban';
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final skip = E2e.skipReason != null ||
      _company.isEmpty ||
      _unit.isEmpty ||
      _job.isEmpty;

  testWidgets('personnel file against a real server', (tester) async {
    final seed = DateTime.now().millisecondsSinceEpoch % 1000000000;
    const first = 'آزمون';
    final last = 'دستگاه ${letters(seed)}';
    final name = '$first $last';
    final tail = '$seed'.padLeft(9, '0').substring(2);
    final mobile = '0912$tail';
    final secondMobile = '0935$tail';
    const address = 'خیابان آزمایشی، کوچه دوم';

    app.main();
    await waitFor(tester, find.byKey(const Key('username_field')));
    await tester.enterText(
        find.widgetWithText(TextField, 'نشانی سرور'), E2e.url);
    await tester.enterText(find.byKey(const Key('username_field')), E2e.user);
    await tester.enterText(
        find.byKey(const Key('password_field')), E2e.password);
    await tapVisible(tester, find.byKey(const Key('login_button')));
    // A fresh administrator completes a profile first; some accounts land on
    // the office list.
    final office = find.text('ورود به دفتر کار');
    final home = find.text('خانه');
    final profile = find.text('تأیید مشخصات و ورود به خانه');
    for (var step = 0; step < 3 && home.evaluate().isEmpty; step++) {
      final deadline = DateTime.now().add(const Duration(seconds: 30));
      while (home.evaluate().isEmpty &&
          office.evaluate().isEmpty &&
          profile.evaluate().isEmpty &&
          DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      if (profile.evaluate().isNotEmpty) {
        await tester.enterText(
            find.widgetWithText(TextField, 'نام خانوادگی *'), 'آزمایشی');
        await tester.pumpAndSettle();
        await tapVisible(tester, profile);
      } else if (home.evaluate().isEmpty && office.evaluate().isNotEmpty) {
        await tapVisible(tester, office.first);
      }
    }
    if (home.evaluate().isEmpty) await shot(tester, 'after_login');
    await waitFor(tester, home);

    // a. a new person with the three employment values
    await tapVisible(tester, tabBar('عملیات'));
    await tapVisible(tester, find.text('منابع انسانی').first);
    await tapVisible(tester, find.text('لیست پرسنل'));
    await tapVisible(tester, find.byTooltip('افزودن پرسنل'));
    await type(tester, 'نام', first);
    await type(tester, 'نام خانوادگی', last);
    await type(tester, 'کد ملی', nationalId(seed));
    await type(tester, 'موبایل', mobile);
    await waitFor(tester, select('جنسیت'));
    await choose(tester, 'جنسیت', 'Female');
    await type(tester, 'تاریخ تولد', '1370/01/15');
    await type(tester, 'تاریخ شروع همکاری', '1404/02/10');
    await shot(tester, 'add');
    await save(tester);
    final search = find.byWidgetPredicate((w) =>
        w is TextField &&
        (w.decoration?.hintText?.startsWith('جستجو در نام') ?? false));
    await waitFor(tester, search);
    await settled(tester);

    // b. individual data
    await tester.enterText(search, last);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text(name));
    await waitFor(tester, find.text('اطلاعات پرسنلی'));
    await settled(tester);
    expect(find.text('تکمیل اطلاعات استخدام'), findsNothing,
        reason: 'the person was not linked to an employee');
    await tapVisible(tester, find.text('اطلاعات پرسنلی'));
    await tapVisible(tester, find.text('اطلاعات فردی'));
    await tapVisible(tester, find.byTooltip('ویرایش اطلاعات فردی'));
    await settled(tester);
    await type(tester, 'موبایل', mobile);
    await pickPlace(tester, 'استان', 'تهران');
    await pickPlace(tester, 'شهر', 'تهران');
    await type(tester, 'نشانی کامل', address);
    await shot(tester, 'individual_edit');
    await save(tester);
    await waitFor(tester, find.byTooltip('ویرایش اطلاعات فردی'));
    await settled(tester);
    await shot(tester, 'individual_top');
    await reveal(tester, find.text(address));
    expect(find.text('تهران'), findsNWidgets(2));
    await shot(tester, 'individual');
    await back(tester);

    // c. unit and its own job only
    await tapVisible(tester, find.text('اطلاعات سازمانی'));
    await tapVisible(tester, find.byTooltip('ویرایش اطلاعات سازمانی'));
    await settled(tester);
    await choose(tester, 'واحد سازمانی', _unit);
    await openSheet(tester, 'جایگاه شغلی');
    final offered = [
      for (final tile in tester.widgetList<ListTile>(sheetOptions))
        (tile.key! as ValueKey<String>).value.substring('option-'.length)
    ]..remove('');
    expect(offered, [_job]);
    await tapVisible(tester, find.byKey(const ValueKey('option-$_job')));
    await shot(tester, 'organisation_edit');
    await save(tester);
    await waitFor(tester, find.byTooltip('ویرایش اطلاعات سازمانی'));
    await settled(tester);
    expect(find.textContaining('واحد الف'), findsWidgets);
    expect(find.textContaining('کارشناس الف'), findsWidgets);
    await shot(tester, 'organisation');
    await back(tester);
    await tapVisible(tester, find.text('اطلاعات استخدامی'));
    await settled(tester);
    expect(find.text('۱۴۰۴/۰۲/۱۰'), findsWidgets);
    await shot(tester, 'employment');

    // d. the same person in the general form
    await goHome(tester);
    await tapVisible(tester, tabBar('عملیات'));
    await tapVisible(tester, find.text('مالی و حسابداری'));
    // The accounting home and its first-run setup both lead to the persons.
    final persons = find.byWidgetPredicate((w) =>
        w is Text &&
        const {'مدیریت اشخاص', 'اشخاص و شرکت‌ها'}.contains(w.data));
    await tester.pumpAndSettle();
    await reveal(tester, persons);
    await tapVisible(tester, persons.first);
    await settled(tester);
    await tester.enterText(
        find.byWidgetPredicate((w) =>
            w is TextField &&
            (w.decoration?.hintText?.startsWith('جست‌وجوی نام، کد') ?? false)),
        mobile);
    // A tap made while the keyboard is still moving misses the row.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text(name));
    await settled(tester);
    await reveal(tester, find.text('ویرایش اطلاعات'));
    await tapVisible(tester, find.text('ویرایش اطلاعات'));
    await waitFor(tester, find.byType(PartyFormPage));
    await settled(tester);
    Future<void> expand(String key) async {
      final section = find.byKey(ValueKey(key));
      await reveal(tester, section);
      await tapVisible(tester,
          find.descendant(of: section, matching: find.byType(ListTile)).first);
    }

    await expand('main');
    await reveal(tester, input('شماره موبایل'));
    expect(textOf(tester, 'شماره موبایل'), mobile);
    await type(tester, 'شماره موبایل', secondMobile);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await shot(tester, 'general');
    await expand('آدرس و موقعیت');
    await reveal(tester, input('نشانی کامل'));
    expect(textOf(tester, 'نشانی کامل'), address);
    expect(find.text('تهران'), findsNWidgets(2));
    await expand('اطلاعات شغلی و سازمانی');
    expect(find.text('این اطلاعات در پرونده پرسنلی ویرایش می‌شوند.'),
        findsOneWidget);
    expect(select('واحد سازمانی'), findsNothing);
    expect(input('تاریخ شروع همکاری'), findsNothing);
    expect(find.textContaining('تاریخ شروع همکاری: ۱۴۰۴/۰۲/۱۰'),
        findsOneWidget);
    await tester.ensureVisible(
        find.text('این اطلاعات در پرونده پرسنلی ویرایش می‌شوند.'));
    await shot(tester, 'general_hr');
    await save(tester);
    await waitFor(tester, find.byType(Scaffold));
    await settled(tester);
    expect(find.byType(PartyFormPage), findsNothing, reason: 'save refused');

    // e. back in the personnel file
    await goHome(tester);
    await tapVisible(tester, tabBar('عملیات'));
    await tapVisible(tester, find.text('منابع انسانی').first);
    await tapVisible(tester, find.text('لیست پرسنل'));
    await waitFor(tester, search);
    await settled(tester);
    await tester.enterText(search, last);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text(name));
    await waitFor(tester, find.text('اطلاعات پرسنلی'));
    await settled(tester);
    await tapVisible(tester, find.text('اطلاعات پرسنلی'));
    await tapVisible(tester, find.text('اطلاعات فردی'));
    await settled(tester);
    await reveal(tester, find.textContaining('۰۹۳۵'));
    await back(tester);
    await tapVisible(tester, find.text('اطلاعات سازمانی'));
    await settled(tester);
    expect(find.textContaining('واحد الف'), findsWidgets);
    expect(find.textContaining('کارشناس الف'), findsWidgets);
    await back(tester);
    await tapVisible(tester, find.text('اطلاعات استخدامی'));
    await settled(tester);
    expect(find.text('۱۴۰۴/۰۲/۱۰'), findsWidgets);
    await back(tester);

    // f. bank: masked after saving, complete only after asking
    final number = iban(seed);
    await tapVisible(tester, find.text('اطلاعات بانکی'));
    await waitFor(tester, find.byType(PersonnelBankPage));
    await settled(tester);
    await tapVisible(tester, find.text('ثبت اطلاعات بانکی'));
    await tester.enterText(
        find.descendant(
            of: find.byType(IbanField), matching: find.byType(TextFormField)),
        number);
    await tester.pumpAndSettle();
    await save(tester);
    await waitFor(tester, find.text('نمایش کامل'));
    await settled(tester);
    expect(find.textContaining(number), findsNothing);
    expect(find.textContaining('*'), findsWidgets);
    await shot(tester, 'bank_masked');
    await tapVisible(tester, find.text('نمایش کامل'));
    await waitFor(tester, find.textContaining(number));
    await shot(tester, 'bank_revealed');
    await tapVisible(tester, find.text('پنهان کردن'));
    expect(find.textContaining(number), findsNothing);
    await back(tester);

    // g. every other part reaches a loaded or empty state
    await tapVisible(tester, find.text('قراردادها'));
    await settled(tester);
    await shot(tester, 'contracts');
    await back(tester);
    await tapVisible(tester, find.text('مدارک'));
    await settled(tester);
    await shot(tester, 'documents');
    await tapVisible(tester, find.text('سوابق'));
    await settled(tester);
    await shot(tester, 'history');
    await tapVisible(tester, find.text('نمای کلی'));
    await settled(tester);
    await shot(tester, 'overview');
    expect(tester.takeException(), isNull);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 12)));
}
