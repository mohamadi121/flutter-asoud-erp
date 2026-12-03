import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/features/secretariats/data/secretariat_repository.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariat_coverage_page.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariats_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'secretariat_details_page_test.dart' as directory;

class CoverageFixture extends directory.Fixture
    implements SecretariatCoverageRepository {
  final choices = <String, String>{
    'a': 'امور اداری',
    'b': 'منابع انسانی',
    'c': 'امور مالی',
    'd': 'فناوری اطلاعات',
    'e': 'پشتیبانی',
  };
  var current = <String>[];
  var changes = <Map>[];
  int saves = 0;
  String revision = 'initial';
  bool legacy = false, branch = false, fail = false;
  Completer<SecretariatCoverageData>? delayed;

  Map<String, dynamic> snapshot(List<String> ids) => {
        'coverage': ids.isEmpty && !legacy && !branch ? 'Company' : 'Selected',
        'units': [
          for (final id in ids) {'id': id, 'title': choices[id]},
          if (legacy)
            {'id': null, 'title': 'واحد ثبت‌شده قدیمی', 'issue': 'unavailable'},
          if (branch) {'id': null, 'title': 'شعبهٔ ثبت‌شده', 'issue': 'branch'},
        ],
      };

  String get mode => snapshot(current)['coverage'] as String;

  @override
  Map<String, Object?> row(String office) => {
        ...super.row(office),
        'coverage': mode,
        'units': [for (final id in current) choices[id]!],
      };

  SecretariatCoverageData make(String company) =>
      SecretariatCoverageData.fromMap({
        ...row(company),
        ...snapshot(current),
        'company_name': company,
        'revision': revision,
        'can_edit': canEdit && !branch,
        'has_branch': branch,
        'options': [
          for (final entry in choices.entries)
            {'id': entry.key, 'title': entry.value}
        ],
      });

  @override
  Future<SecretariatCoverageData> coverage(String company, String id) async {
    expect(id, 'internal-a');
    final pending = delayed;
    return pending == null ? make(company) : pending.future;
  }

  @override
  Future<SecretariatCoverageData> updateCoverage(String company, String id,
      {required String revision,
      required bool wholeOffice,
      required List<String> departments}) async {
    saves++;
    expect(id, 'internal-a');
    expect(company, directory.initialOffice);
    expect(revision, this.revision);
    expect(wholeOffice, departments.isEmpty);
    if (fail) {
      throw const ApiException(
          kind: ApiFailureKind.timeout, message: 'پاسخ سرور دریافت نشد.');
    }
    final before = snapshot(current);
    current = [...departments];
    legacy = false;
    changes.insert(0, {
      'before': before,
      'after': snapshot(current),
      'actor': 'مدیر دبیرخانه',
      'at': '2026-11-27 10:30:00'
    });
    this.revision = 'revision-$saves';
    return make(company);
  }

  @override
  Future<Map> coverageHistory(String company, String id) async => {
        'company': company,
        'id': id,
        'title': 'دبیرخانه مرکزی',
        'code': 'SEC-021',
        'events': changes,
        'partial': false,
      };
}

const frame = ValueKey('secretariat-coverage-capture');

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

  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('ASOUD_COVERAGE_CAPTURE')) return;
    await tester.runAsync(() async {
      final layer =
          tester.renderObject<RenderRepaintBoundary>(find.byKey(frame));
      final image = await layer.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('../runtime-checks/secretariat-coverage-$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> mount(WidgetTester tester, Widget page, double width) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 1050);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
        theme: AsoudTheme.light,
        builder: (_, child) => RepaintBoundary(
            key: frame,
            child: Directionality(
                textDirection: TextDirection.rtl, child: child!)),
        home: page));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(FilledButton, label);
  bool enabled(WidgetTester tester) =>
      tester.widget<FilledButton>(button('ذخیره تغییرات')).onPressed != null;
  Future<void> back(WidgetTester tester) =>
      tap(tester, find.byIcon(Icons.chevron_right_rounded));

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
        'shared picker, staged selection, history and refresh at $width',
        (tester) async {
      final fixture = CoverageFixture();
      await mount(
          tester,
          SecretariatsPage(
              company: directory.initialOffice, repository: fixture),
          width);
      await tester.enterText(find.byType(TextField), 'مرکزی');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tap(tester, find.text('دبیرخانه مرکزی'));
      await tap(tester, find.text('مدیریت واحدهای سازمانی تحت پوشش'));
      expect(enabled(tester), isFalse);
      await capture(tester, 'initial-${width.toInt()}');
      await tap(tester, find.widgetWithText(ListTile, 'پوشش انتخابی'));
      expect(find.text('حداقل یک واحد سازمانی انتخاب کنید.'), findsOneWidget);
      expect(enabled(tester), isFalse);
      if (width == 390) await capture(tester, 'empty-selection');
      await tap(tester, find.byType(AppSelectField));
      if (width == 390) await capture(tester, 'picker');
      final search = find.byType(TextField);
      await tester.enterText(search, 'اداري');
      await tester.pumpAndSettle();
      await tap(tester, find.widgetWithText(CheckboxListTile, 'امور اداری'));
      await tester.enterText(search, 'منابع‌انسانی');
      await tester.pumpAndSettle();
      await tap(tester, find.widgetWithText(CheckboxListTile, 'منابع انسانی'));
      await tap(tester, button('تأیید انتخاب'));
      expect(fixture.saves, 0);
      expect(find.text('۲ واحد انتخاب شده'), findsOneWidget);
      if (width == 390) await capture(tester, 'proposed');
      await tap(tester, find.widgetWithText(ListTile, 'کل دفتر کار'));
      expect(enabled(tester), isFalse);
      await tap(tester, find.widgetWithText(ListTile, 'پوشش انتخابی'));
      expect(find.text('۲ واحد انتخاب شده'), findsOneWidget);
      await tap(tester, find.text('تاریخچه تغییرات حوزه فعالیت'));
      expect(find.textContaining('تغییری برای حوزه فعالیت پیدا نشد'),
          findsOneWidget);
      await back(tester);
      expect(find.text('۲ واحد انتخاب شده'), findsOneWidget);
      await back(tester);
      expect(find.text('انصراف از تغییرات؟'), findsOneWidget);
      if (width == 390) await capture(tester, 'discard');
      await tap(tester, find.text('ادامه ویرایش'));
      await tap(tester, button('ذخیره تغییرات'));
      if (width == 390) await capture(tester, 'confirm');
      expect(fixture.saves, 0);
      await tap(tester, button('تأیید تغییر'));
      expect(fixture.current, ['a', 'b']);
      expect(find.text('حوزه فعالیت با موفقیت به‌روزرسانی شد'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      if (width == 390) await capture(tester, 'details-updated');
      await tap(tester, find.text('مدیریت واحدهای سازمانی تحت پوشش'));
      if (width == 390) await capture(tester, 'selected');
      await tap(tester, find.text('تاریخچه تغییرات حوزه فعالیت'));
      expect(find.text('انجام‌دهنده: مدیر دبیرخانه'), findsOneWidget);
      if (width == 390) await capture(tester, 'history');
      await back(tester);
      await back(tester);
      await back(tester);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'مرکزی');
      expect(fixture.listCalls.last.$3, 'مرکزی');
      if (width == 390) await capture(tester, 'list-updated');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('legacy warning and uncertain write do not discard selections',
      (tester) async {
    final fixture = CoverageFixture()
      ..legacy = true
      ..fail = true;
    Widget page() => SecretariatCoveragePage(
        company: directory.initialOffice,
        id: 'internal-a',
        title: 'دبیرخانه مرکزی',
        repository: fixture);
    await mount(tester, page(), 390);
    expect(find.textContaining('واحد ثبت‌شده قدیمی'), findsWidgets);
    final chip = tester.widget<InputChip>(
        find.widgetWithText(InputChip, 'واحد ثبت‌شده قدیمی'));
    chip.onDeleted!();
    await tester.pumpAndSettle();
    expect(enabled(tester), isFalse);
    await tap(tester, find.widgetWithText(ListTile, 'کل دفتر کار'));
    await tap(tester, button('ذخیره تغییرات'));
    await tap(tester, button('تأیید تغییر'));
    expect(enabled(tester), isFalse);
    expect(find.text('بررسی وضعیت فعلی سرور'), findsOneWidget);
    await tap(tester, find.text('بررسی وضعیت فعلی سرور'));
    expect(enabled(tester), isTrue);
    expect(fixture.legacy, isTrue);
  });

  testWidgets('read only and legacy branch do not expose mutation controls',
      (tester) async {
    final fixture = CoverageFixture()..branch = true;
    await mount(
        tester,
        SecretariatCoveragePage(
            company: directory.initialOffice,
            id: 'internal-a',
            title: 'دبیرخانه مرکزی',
            repository: fixture),
        390);
    expect(button('ذخیره تغییرات'), findsNothing);
    expect(find.textContaining('پوشش شعبهٔ قبلی'), findsWidgets);
    expect(find.text('تاریخچه تغییرات حوزه فعالیت'), findsOneWidget);
  });

  testWidgets('late coverage response is ignored after changing offices',
      (tester) async {
    final fixture = CoverageFixture();
    final office = ValueNotifier(directory.initialOffice);
    addTearDown(office.dispose);
    final pending = Completer<SecretariatCoverageData>();
    fixture.delayed = pending;
    await tester.pumpWidget(MaterialApp(
        home: SecretariatCoveragePage(
            company: directory.initialOffice,
            id: 'internal-a',
            title: 'دبیرخانه مرکزی',
            repository: fixture,
            currentOffice: office)));
    office.value = directory.otherOffice;
    pending.complete(fixture.make(directory.initialOffice));
    await tester.pumpAndSettle();
    expect(find.textContaining('دفتر جاری تغییر کرده'), findsOneWidget);
    expect(find.text('پوشش ثبت‌شده فعلی'), findsNothing);
  });
}
