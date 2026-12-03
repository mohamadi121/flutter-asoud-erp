import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/secretariats/data/secretariat_repository.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariats_page.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fixture implements SecretariatRepository {
  _Fixture(
      {this.canCreate = true,
      this.empty = false,
      this.failure,
      this.beforeReply});

  final bool canCreate, empty;
  final Object? failure;
  final Future<void> Function(String, String)? beforeReply;
  final calls = <String>[];
  String lastSearch = '';

  static final rows = <(String, String, String, bool, List<String>, String?)>[
    ('دبیرخانه مرکزی', 'SEC-001', 'دفتر آسود', true, <String>[], 'مریم محمدی'),
    (
      'دبیرخانه شعبه غرب',
      'SEC-002',
      'دفتر آسود',
      true,
      ['واحد غرب'],
      'علی رضایی'
    ),
    (
      'دبیرخانه محرمانه',
      'SEC-003',
      'دفتر آسود',
      true,
      ['واحد مدیریت'],
      'سارا احمدی'
    ),
    (
      'دبیرخانه پروژه‌ها',
      'SEC-004',
      'دفتر آسود',
      false,
      ['واحد پروژه‌ها'],
      null
    ),
    ('دبیرخانه دفتر دوم', 'SEC-005', 'دفتر دوم', true, <String>[], null),
  ];

  @override
  Future<SecretariatPageData> list(
      {required String company,
      required SecretariatStatus status,
      required String search,
      int start = 0}) async {
    calls.add(company);
    await beforeReply?.call(company, search);
    if (failure != null) throw failure!;
    lastSearch = search;
    final scoped = rows.where((row) => !empty && company == row.$3);
    final visible = scoped.where((row) =>
        (status == SecretariatStatus.all ||
            row.$4 == (status == SecretariatStatus.active)) &&
        (row.$1.contains(search) || row.$2.contains(search)));
    return SecretariatPageData.fromMap({
      'company': company,
      'can_create': canCreate,
      'counts': {
        'all': scoped.length,
        'active': scoped.where((row) => row.$4).length,
        'inactive': scoped.where((row) => !row.$4).length,
      },
      'total': visible.length,
      'next_start': null,
      'items': [
        for (final row in visible)
          {
            'id': row.$2,
            'title': row.$1,
            'code': row.$2,
            'company': row.$3,
            'active': row.$4,
            'coverage': row.$5.isEmpty ? 'Company' : 'Selected',
            'units': row.$5,
            'primary_contact': row.$6,
          }
      ],
    });
  }
}

void main() {
  setUpAll(() async {
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });

  Future<void> open(
      WidgetTester tester, SecretariatRepository repo, double width,
      {double height = 850,
      bool withBack = false,
      String? company = 'دفتر آسود',
      bool settle = true}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: AsoudTheme.light,
      builder: (_, child) => RepaintBoundary(
          key: const ValueKey('secretariat-preview'),
          child:
              Directionality(textDirection: TextDirection.rtl, child: child!)),
      home: withBack
          ? Builder(
              builder: (context) => Scaffold(
                      body: TextButton(
                    onPressed: () =>
                        Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) =>
                          SecretariatsPage(repository: repo, company: company),
                    )),
                    child: const Text('ورود به فهرست'),
                  )))
          : SecretariatsPage(repository: repo, company: company),
    ));
    if (settle) await tester.pumpAndSettle();
    if (withBack) {
      await tester.tap(find.text('ورود به فهرست'));
      await tester.pumpAndSettle();
    }
  }

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('RTL active office, status and search at $width',
        (tester) async {
      final repo = _Fixture();
      await open(tester, repo, width);
      expect(find.text('۴ دبیرخانه'), findsOneWidget);
      expect(find.textContaining('دفتر آسود'), findsOneWidget);
      expect(find.byTooltip('فیلتر شرکت'), findsNothing);
      expect(find.text('شرکت'), findsNothing);
      expect(find.text('پوشش کل دفتر کار'), findsOneWidget);
      expect(find.text('ایجاد دبیرخانه جدید'), findsOneWidget);
      expect(tester.getCenter(find.text('کل دبیرخانه‌ها')).dx,
          greaterThan(tester.getCenter(find.text('فعال').first).dx));
      await tester.tap(find.text('غیرفعال').first);
      await tester.pumpAndSettle();
      expect(find.text('۱ دبیرخانه'), findsOneWidget);
      expect(find.text('دبیرخانه پروژه‌ها'), findsOneWidget);
      expect(find.text('۴'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'ناموجود');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text('دبیرخانه‌ای یافت نشد.'), findsOneWidget);
      await tester.tap(find.text('پاک‌کردن فیلترها'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'SEC-001');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(repo.lastSearch, 'SEC-001');
      expect(find.text('۱ دبیرخانه'), findsOneWidget);
      expect(find.text('دبیرخانه مرکزی'), findsOneWidget);
      expect(find.text('۴'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'switching office clears previous rows and discards a late response',
      (tester) async {
    final previous = Completer<void>();
    final next = Completer<void>();
    final repo = _Fixture(beforeReply: (company, query) async {
      if (company == 'دفتر دوم') await next.future;
      if (query == 'SEC-001') await previous.future;
    });
    await open(tester, repo, 390);
    expect(find.text('۴ دبیرخانه'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'SEC-001');
    await tester.pump(const Duration(milliseconds: 350));
    await open(tester, repo, 390, company: 'دفتر دوم', settle: false);
    expect(find.textContaining('دفتر دوم'), findsOneWidget);
    expect(find.text('۴ دبیرخانه'), findsNothing);
    expect(find.text('دبیرخانه مرکزی'), findsNothing);
    next.complete();
    await tester.pumpAndSettle();
    expect(find.text('دبیرخانه دفتر دوم'), findsOneWidget);
    expect(find.text('۱ دبیرخانه'), findsOneWidget);
    previous.complete();
    await tester.pumpAndSettle();
    expect(find.text('دبیرخانه دفتر دوم'), findsOneWidget);
    expect(find.text('دبیرخانه مرکزی'), findsNothing);
    expect(repo.calls, ['دفتر آسود', 'دفتر آسود', 'دفتر دوم']);
  });

  testWidgets('missing office does not fetch any other office', (tester) async {
    final repo = _Fixture();
    await open(tester, repo, 390, company: null);
    expect(repo.calls, isEmpty);
    expect(find.text('دفتر کار انتخاب نشده است.'), findsOneWidget);
    expect(find.text('کل دبیرخانه‌ها'), findsNothing);
  });

  testWidgets('stale office rejection asks the user to select a new office',
      (tester) async {
    const message =
        'دفتر جاری تغییر کرده یا انتخاب نشده است. از «دفترهای من» دوباره دفتر را انتخاب کنید.';
    await open(
        tester,
        _Fixture(
            failure: const ApiException(
                kind: ApiFailureKind.validation, message: message)),
        390);
    expect(find.text(message), findsOneWidget);
    expect(find.text('تلاش دوباره'), findsNothing);
    expect(find.text('کل دبیرخانه‌ها'), findsNothing);
  });

  testWidgets('empty read-only directory hides create', (tester) async {
    await open(tester, _Fixture(canCreate: false, empty: true), 390);
    expect(find.text('هنوز دبیرخانه‌ای تعریف نشده است.'), findsOneWidget);
    expect(find.text('ایجاد دبیرخانه جدید'), findsNothing);
  });

  testWidgets('forbidden is distinct from disconnected', (tester) async {
    await open(
        tester,
        _Fixture(
            failure: const ApiException(
                kind: ApiFailureKind.forbidden, message: '')),
        390);
    expect(find.text('دسترسی محدود است'), findsOneWidget);
    expect(find.text('تلاش دوباره'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await open(
        tester,
        _Fixture(
            failure:
                const ApiException(kind: ApiFailureKind.network, message: '')),
        390);
    expect(find.textContaining('ارتباط با سرور'), findsOneWidget);
    expect(find.text('تلاش دوباره'), findsOneWidget);
  });

  if (const bool.fromEnvironment('ASOUD_SECRETARIAT_CAPTURE')) {
    testWidgets('capture 390px office list with test data', (tester) async {
      await open(tester, _Fixture(), 390, height: 1010, withBack: true);
      Future<void> capture(String suffix) async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('secretariat-preview')));
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('../runtime-checks/secretariats-$suffix.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await capture('list-v1.1');
    });
  }
}
