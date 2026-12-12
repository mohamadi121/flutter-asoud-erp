import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:asoud_erp/core/offline/queued_offline_exception.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/widgets/app_fields.dart';
import 'package:asoud_erp/features/secretariats/data/secretariat_repository.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariats_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class Fixture implements SecretariatRepository, SecretariatCreateRepository {
  Fixture({this.offline = false});

  final bool offline;
  int loads = 0;
  final saves = <Map<String, Object?>>[];
  Completer<String>? response;
  bool saved = false;

  @override
  Future<SecretariatPageData> list(
      {required String company,
      required SecretariatStatus status,
      required String search,
      int start = 0}) async {
    loads++;
    return SecretariatPageData.fromMap({
      'company': company,
      'can_create': true,
      'total': saved ? 1 : 0,
      'counts': {'all': saved ? 1 : 0, 'active': 0, 'inactive': saved ? 1 : 0},
      'items': [
        if (saved)
          {
            'company': company,
            'title': 'دبیرخانه مرکزی',
            'id': 'row-1',
            'code': 'SEC-001',
            'active': false,
            'coverage': 'Selected',
            'units': ['منابع انسانی', 'امور مالی'],
            'primary_contact': 'مریم محمدی',
          }
      ],
    }, offline: offline);
  }

  @override
  Future<List<SecretariatChoice>> createOptions(String company) async => [
      if (!offline) ...[
        SecretariatChoice.fromMap({'id': 'finance', 'title': 'امور مالی'}),
        SecretariatChoice.fromMap({'id': 'hr', 'title': 'منابع انسانی'}),
      ]];

  @override
  Future<SecretariatPeople> people(String company, String search,
          {int start = 0}) async =>
      (
        items: [
          if (search.isEmpty || search == 'مریم')
            SecretariatChoice.fromMap({
              'id': 'person',
              'title': 'مریم محمدی',
              'code': '1001',
              'unit': 'منابع انسانی'
            }),
        ],
        next: null
      );

  @override
  Future<String> create(String company,
      {required String title,
      required bool wholeOffice,
      required List<String> departments,
      String? contact,
      required bool active,
      required String requestKey}) async {
    saves.add({
      'company': company,
      'title': title,
      'whole': wholeOffice,
      'departments': departments,
      'contact': contact,
      'active': active,
      'key': requestKey
    });
    if (offline) throw const QueuedOfflineException(localId: 'offline-create');
    final code = response == null ? 'SEC-001' : await response!.future;
    saved = true;
    return code;
  }
}

void main() {
  const boundaryKey = ValueKey('secretariat-create-capture');
  final save = find.widgetWithText(FilledButton, 'ذخیره دبیرخانه');
  final name = find.byType(TextFormField).at(1);

  setUpAll(() async {
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });

  Future<void> open(WidgetTester tester, Fixture fixture, double width,
      {double height = 950}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: AsoudTheme.light,
      builder: (_, child) => RepaintBoundary(
          key: boundaryKey,
          child:
              Directionality(textDirection: TextDirection.rtl, child: child!)),
      home: SecretariatsPage(company: 'دفتر آسود', repository: fixture),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ایجاد دبیرخانه جدید'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final text = find.text(label).last;
    final selector =
        find.ancestor(of: text, matching: find.byType(AppSelectField));
    final target = selector.evaluate().isNotEmpty ? selector.first : text;
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> selectUnits(WidgetTester tester) async {
    await tap(tester, 'پوشش انتخابی');
    await tap(tester, 'انتخاب واحدهای سازمانی');
    await tap(tester, 'امور مالی');
    await tap(tester, 'منابع انسانی');
    await tap(tester, 'تأیید انتخاب');
  }

  testWidgets('first offline visit can save a draft without claiming it was created', (tester) async {
    final fixture = Fixture(offline: true);
    await open(tester, fixture, 390);
    expect(find.text('پوشش انتخابی'), findsNothing);
    await tester.enterText(name, 'دبیرخانه آفلاین');
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(fixture.saves.single['whole'], true);
    expect(find.text('روی دستگاه ذخیره شد؛ در انتظار ارسال به سرور است.'), findsOneWidget);
    expect(find.text('دبیرخانه با موفقیت ایجاد شد.'), findsNothing);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
        'RTL form at $width selects two departments and optional contact',
        (tester) async {
      final fixture = Fixture();
      await open(tester, fixture, width);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(name, '  دبیرخانه مرکزی  ');
      await tester.pumpAndSettle();
      await tap(tester, 'پوشش انتخابی');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await selectUnits(tester);
      await tap(tester, 'انتخاب از پرسنل دفتر جاری');
      await tap(tester, 'مریم محمدی');
      final toggle = find.widgetWithText(CheckboxListTile, 'دبیرخانه فعال باشد');
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(fixture.saves.single, containsPair('whole', false));
      expect(
          fixture.saves.single, containsPair('departments', ['finance', 'hr']));
      expect(fixture.saves.single, containsPair('contact', 'person'));
      expect(fixture.saves.single, containsPair('active', false));
      expect(fixture.saves.single, containsPair('title', 'دبیرخانه مرکزی'));
      expect(fixture.loads, 2);
      expect(find.text('دبیرخانه مرکزی'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('discard guard and retry preserve input and block duplicate taps',
      (tester) async {
    final fixture = Fixture()..response = Completer<String>();
    await open(tester, fixture, 390);
    await tester.enterText(name, 'دبیرخانه مرکزی');
    await tester.pumpAndSettle();
    await tap(tester, 'انصراف');
    expect(find.text('انصراف از ایجاد دبیرخانه؟'), findsOneWidget);
    await tap(tester, 'ادامه ویرایش');
    await tester.tap(save);
    await tester.pump();
    expect(fixture.saves, hasLength(1));
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'در حال ذخیره'))
            .onPressed,
        isNull);
    fixture.response!.completeError(StateError('connection'));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('secretariat-save-error')), findsOneWidget);
    expect(find.text('دبیرخانه مرکزی'), findsOneWidget);
    fixture.response = null;
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(fixture.saves, hasLength(2));
    expect(fixture.saves[0]['key'], fixture.saves[1]['key']);
    expect(fixture.saves[1], containsPair('whole', true));
    expect(fixture.saves[1], containsPair('contact', null));
  });

  testWidgets('search, clear selections and retain only whole-office coverage',
      (tester) async {
    final fixture = Fixture();
    await open(tester, fixture, 390);
    expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .initialValue,
        'دفتر آسود');
    expect(
        tester.widget<EditableText>(find.byType(EditableText).first).readOnly,
        isTrue);
    expect(find.textContaining('شعبه'), findsNothing);
    await tester.enterText(name, '   ');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.enterText(name, 'دبیرخانه مرکزی');
    await tester.pumpAndSettle();
    await tap(tester, 'پوشش انتخابی');
    await tap(tester, 'انتخاب واحدهای سازمانی');
    final unitSearch = find.widgetWithText(TextFormField, 'جست‌وجوی واحد');
    await tester.enterText(unitSearch, 'مال');
    await tester.pumpAndSettle();
    expect(find.text('منابع انسانی'), findsNothing);
    await tap(tester, 'امور مالی');
    await tap(tester, 'تأیید انتخاب');
    await tap(tester, 'کل دفتر کار');
    await tap(tester, 'انتخاب از پرسنل دفتر جاری');
    final peopleSearch =
        find.widgetWithText(TextFormField, 'نام، کد پرسنلی یا واحد');
    await tester.ensureVisible(peopleSearch);
    await tester.enterText(peopleSearch, 'ناموجود');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text('پرسنلی یافت نشد.'), findsOneWidget);
    await tester.enterText(peopleSearch, 'مریم');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await tap(tester, 'مریم محمدی');
    await tap(tester, 'بدون تعیین مسئول اصلی');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(fixture.saves.single, containsPair('whole', true));
    expect(fixture.saves.single, containsPair('departments', isEmpty));
    expect(fixture.saves.single, containsPair('contact', null));
  });

  if (const bool.fromEnvironment('ASOUD_SECRETARIAT_CAPTURE')) {
    testWidgets('capture five form states with isolated fixture data',
        (tester) async {
      await open(tester, Fixture(), 390, height: 1160);
      Future<void> capture(String suffix) async {
        final boundary =
            tester.renderObject<RenderRepaintBoundary>(find.byKey(boundaryKey));
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('../runtime-checks/secretariat-create-$suffix.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await capture('default');
      await tester.enterText(name, 'دبیرخانه مرکزی');
      await tester.pumpAndSettle();
      await tap(tester, 'پوشش انتخابی');
      await tap(tester, 'انتخاب واحدهای سازمانی');
      await capture('units');
      await tap(tester, 'امور مالی');
      await tap(tester, 'منابع انسانی');
      await tap(tester, 'تأیید انتخاب');
      await tap(tester, 'انتخاب از پرسنل دفتر جاری');
      await capture('people');
      await tap(tester, 'مریم محمدی');
      await capture('ready');
      await tester.tap(save);
      await tester.pumpAndSettle();
      await capture('saved');
    });
  }
}
