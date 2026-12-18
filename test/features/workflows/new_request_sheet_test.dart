import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/workflows/data/new_request_catalog.dart';
import 'package:asoud_erp/features/workflows/presentation/widgets/new_request_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _types = <Map<String, dynamic>>[
  {
    'workflow_title': 'درخواست خرید کالا',
    'short_title': 'تهیه کالا',
    'module_key': 'Purchase',
    'icon_key': 'purchase',
  },
  {
    'workflow_title': 'درخواست معرفی تأمین‌کننده',
    'short_title': 'ثبت فروشنده',
    'module_key': 'Purchase',
    'icon_key': 'purchase',
  },
  {
    'workflow_title': 'درخواست مرخصی',
    'short_title': 'مرخصی سالانه',
    'module_key': 'HR',
    'template_key': 'leave',
    'icon_key': 'leave',
  },
  {'workflow_title': 'پیش‌نویس', 'active': false},
];

Widget _host(Future<List<Map<String, dynamic>>> Function() load) => MaterialApp(
      theme: AsoudTheme.light,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
      home: Builder(
          builder: (context) => Scaffold(
              body: Center(
                  child: FilledButton(
                      onPressed: () =>
                          showNewRequestSheet(context, loadTypes: load),
                      child: const Text('باز کردن'))))),
    );

void main() {
  test('every module has its own subgroups and the bank maps into them', () {
    for (final module in [
      'منابع انسانی',
      'مالی',
      'خرید',
      'انبار',
      'فروش',
      'فناوری اطلاعات',
      'سایر'
    ]) {
      final list = subgroupsForModule(module);
      expect(list.first, 'همه درخواست‌ها');
      expect(list.last, 'سایر');
    }
    expect(subgroupsForModule('همه'), ['همه درخواست‌ها']);
    expect(subgroupsForModule('منابع انسانی'), [
      'همه درخواست‌ها',
      'مرخصی و مأموریت',
      'حضور و غیاب',
      'مالی پرسنلی',
      'گواهی و مدارک',
      'آموزش و تجهیزات',
      'سایر'
    ]);
    expect(hrRequestBank.length, 10);
    for (final row in [...hrRequestBank, ...purchaseRequestBank]) {
      expect(subgroupsForModule(row.module), contains(row.subgroup));
      expect(row.description, isNotEmpty);
    }
    expect(
        requestSubgroup({'workflow_title': 'درخواست مساعده'}), 'مالی پرسنلی');
    expect(requestModule({'workflow_title': 'درخواست مساعده'}), 'منابع انسانی');
    // server types: unknown or missing subgroup falls back to «سایر».
    expect(
        requestSubgroup(
            {'workflow_title': 'x', 'module_key': 'HR', 'request_subgroup': 'حضور و غیاب'}),
        'حضور و غیاب');
    expect(
        requestSubgroup(
            {'workflow_title': 'x', 'module_key': 'HR', 'request_subgroup': 'نامعتبر'}),
        'سایر');
    expect(requestSubgroup({'workflow_title': 'x', 'module_key': 'Stock'}),
        'سایر');
  });

  testWidgets('selecting منابع انسانی shows its subgroups and filters',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final types = [
      for (final (index, row) in hrRequestBank.indexed)
        {
          'workflow_title': row.title,
          'short_title': row.description,
          'icon_key': 'leave',
          'template_key': approvedHrRequestKeys[index],
        },
    ];
    await tester.pumpWidget(_host(() async => types));
    await tester.tap(find.text('باز کردن'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-request-module-منابع انسانی')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.descendant(
        of: find.byKey(const Key('new-request-count')),
        matching: find.byType(Text))).data, '10');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    for (final name in subgroupsForModule('منابع انسانی').skip(1).take(4)) {
      expect(find.text(name), findsWidgets);
    }
    await tester.tap(find.text('حضور و غیاب').last);
    await tester.pumpAndSettle();
    expect(find.text('درخواست اضافه‌کاری'), findsOneWidget);
    expect(tester.widget<Text>(find.descendant(
        of: find.byKey(const Key('new-request-count')),
        matching: find.byType(Text))).data, '3');
    expect(find.text('درخواست مساعده'), findsNothing);
    expect(find.text('اصلاح ورود یا خروج ثبت‌نشده یا نادرست'), findsOneWidget);
  });

  test('filter applies visibility, module, subgroup, keywords and count', () {
    expect(filterNewRequestTypes(_types).length, 1);
    expect(filterNewRequestTypes(_types, module: 'خرید'), isEmpty);
    expect(filterNewRequestTypes(_types, query: 'فروشنده'), isEmpty);
    expect(
        filterNewRequestTypes(_types, query: 'سالانه').single['workflow_title'],
        'درخواست مرخصی');
    expect(
        filterNewRequestTypes([
          {
            'workflow_title': 'نوع دیگر',
            'template_key': 'supply',
            'module_key': 'Stock'
          },
        ]),
        isEmpty);
  });

  test('only the ten approved HR keys qualify, independently of display titles', () {
    final approved = [
      for (final id in approvedHrRequestKeys) {'builtin_key': id, 'module_key': 'HR'},
    ];
    expect(approved, hasLength(10));
    expect(filterNewRequestTypes([
      {'template_key': 'leave', 'module_key': 'HR', 'request_category': 'Purchase'},
      ...approved,
      {'template_key': 'leave', 'module_key': 'HR'},
      {'template_key': 'leave', 'module_key': 'Finance'},
      {'template_key': 'unapproved', 'module_key': 'HR', 'workflow_title': 'درخواست مرخصی'},
      {'module_key': 'Stock', 'workflow_title': 'درخواست اضافه‌کاری'},
    ]), approved);
    expect(isApprovedHrRequestType({'template_key': 'leave', 'module_key': 'Finance'}), isFalse);
    expect(isApprovedHrRequestType({'template_key': 'extra', 'module_key': 'HR'}), isFalse);
  });

  test('isProcurementRequestType covers the purchase and supply templates', () {
    // The two system templates, whatever module the server reports.
    for (final key in ['purchase', 'supply', 'PURCHASE', ' Supply ']) {
      expect(isProcurementRequestType({'template_key': key, 'module_key': 'HR'}),
          isTrue,
          reason: key);
    }
    // A purchase module row is procurement too, even without a template_key.
    expect(isProcurementRequestType({'module_key': 'Purchase'}), isTrue);
    // Other HR types stay creatable.
    for (final row in <Map<String, dynamic>>[
      {'template_key': 'leave', 'module_key': 'HR'},
      {'module_key': 'HR'},
      {'module_key': 'Finance'},
      {'module_key': 'Stock'},
      {},
    ]) {
      expect(isProcurementRequestType(row), isFalse, reason: '$row');
    }
    // Every HR bank row is still creatable through the catalog.
    expect(filterNewRequestTypes([
      for (final (index, row) in hrRequestBank.indexed)
        {
          'workflow_title': row.title,
          'short_title': row.description,
          'module_key': 'HR',
          'template_key': approvedHrRequestKeys[index],
        },
    ]).length, hrRequestBank.length);
  });

  testWidgets('procurement types from the API are not offered for creation',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_host(() async => _types));
    await tester.tap(find.text('باز کردن'));
    await tester.pumpAndSettle();
    expect(find.text('انتخاب درخواست جدید'), findsOneWidget);
    expect(find.text('پیش‌نویس'), findsNothing);
    expect(find.byKey(const Key('new-request-module-خرید')), findsNothing);
    expect(find.text('درخواست خرید کالا'), findsNothing);
    expect(find.text('درخواست معرفی تأمین‌کننده'), findsNothing);
    expect(find.text('درخواست مرخصی'), findsOneWidget);
  });

  testWidgets('offline HR row shows a message and keeps the sheet open',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Object? picked;
    final types = <Map<String, dynamic>>[
      {
        'workflow_title': 'درخواست اصلاح تردد',
        'short_title': 'اصلاح ورود یا خروج',
        'template_key': 'traffic_correction',
        'offline_unavailable': true,
      },
      {
        'workflow_title': 'درخواست خرید کالا',
        'short_title': 'تهیه کالا',
        'template_key': 'purchase',
      },
    ];
    await tester.pumpWidget(MaterialApp(
        theme: AsoudTheme.light,
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: Builder(
            builder: (context) => Scaffold(
                body: Center(
                    child: FilledButton(
                        onPressed: () async => picked = await showNewRequestSheet(
                            context,
                            loadTypes: () async => types),
                        child: const Text('باز کردن')))))));
    await tester.tap(find.text('باز کردن'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('درخواست اصلاح تردد'));
    await tester.pumpAndSettle();
    expect(find.text('این فرم فقط با اتصال به سرور در دسترس است.'),
        findsOneWidget);
    expect(find.text('انتخاب درخواست جدید'), findsOneWidget);
    expect(picked, isNull);
    expect(find.text('درخواست خرید کالا'), findsNothing);
    expect(find.text('انتخاب درخواست جدید'), findsOneWidget);
    expect(picked, isNull);
  });

  test('only purchase-family bank rows open a form offline', () {
    expect(
        [for (final r in purchaseRequestBank) if (r.offlineForm) r.title], [
      'درخواست خرید کالا',
      'درخواست خرید خدمات',
      'درخواست خرید فوری',
    ]);
    expect(hrRequestBank.any((r) => r.offlineForm), isFalse);
  });

  testWidgets('close and retry error state work', (tester) async {
    var attempts = 0;
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_host(() async {
      attempts++;
      if (attempts == 1) throw StateError('network');
      return _types;
    }));
    await tester.tap(find.text('باز کردن'));
    await tester.pumpAndSettle();
    expect(find.text('دریافت درخواست‌ها ممکن نشد.'), findsOneWidget);
    await tester.tap(find.text('تلاش دوباره'));
    await tester.pumpAndSettle();
    expect(find.text('درخواست مرخصی'), findsOneWidget);
    await tester.tap(find.byKey(const Key('new-request-close')));
    await tester.pumpAndSettle();
    expect(find.text('انتخاب درخواست جدید'), findsNothing);
  });

  testWidgets('subgroup shows only for a module and resets on module change',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_host(() async => _types));
    await tester.tap(find.text('باز کردن'));
    await tester.pumpAndSettle();
    expect(find.text('زیرگروه درخواست'), findsNothing);
    expect(find.text('همه درخواست‌ها'), findsOneWidget);
    expect(tester.widget<Text>(find.descendant(
        of: find.byKey(const Key('new-request-count')),
        matching: find.byType(Text))).data, '1');
    expect(find.byKey(const Key('new-request-module-خرید')), findsNothing);
    await tester.tap(find.byKey(const Key('new-request-module-منابع انسانی')));
    await tester.pump();
    expect(find.text('درخواست مرخصی'), findsOneWidget);
  });

  testWidgets('empty state and keyboard inset do not overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(() async => _types));
    await tester.tap(find.text('باز کردن'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pump();
    await tester.dragUntilVisible(find.text('درخواستی پیدا نشد'),
        find.byType(ListView).first, const Offset(0, -120));
    expect(find.text('درخواستی پیدا نشد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrim tap closes the sheet', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_host(() async => _types));
    await tester.tap(find.text('باز کردن'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(180, 10));
    await tester.pumpAndSettle();
    expect(find.text('انتخاب درخواست جدید'), findsNothing);
  });
}
