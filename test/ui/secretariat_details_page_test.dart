import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/secretariats/data/secretariat_repository.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariat_details_page.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariats_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const initialOffice = 'دفتر آسود';
const otherOffice = 'دفتر دوم';
const captureKey = ValueKey('secretariat-details-capture');

class Fixture implements SecretariatRepository, SecretariatDetailsRepository {
  final calls = <(String, String)>[];
  final listCalls = <(String, SecretariatStatus, String)>[];
  bool active = true, selected = false, withContact = true, canEdit = true;
  int unitCount = 2;
  Object? failure;
  Completer<SecretariatDetails>? pending;

  Map<String, Object?> row(String office) => {
        'id': office == initialOffice ? 'internal-a' : 'internal-b',
        'title': office == initialOffice ? 'دبیرخانه مرکزی' : 'دبیرخانه دوم',
        'code': 'SEC-021',
        'member_count': 17,
        'active': active,
        'company': office,
        'coverage': selected ? 'Selected' : 'Company',
        'units': [
          if (selected) ...['منابع انسانی', 'امور مالی'],
          if (selected)
            for (var i = 2; i < unitCount; i++) 'واحد آزمایشی $i',
        ],
        'primary_contact': withContact ? 'مریم محمدی' : null,
      };

  SecretariatDetails detail(String office) => SecretariatDetails.fromMap({
        ...row(office),
        'company_name': office,
        'branches': <String>[],
        'can_edit': canEdit,
        'active_unit_count': unitCount,
        'active_register_count': 3,
        'linked_workflow_count': 1,
      });

  @override
  Future<SecretariatPageData> list(
      {required String company,
      required SecretariatStatus status,
      required String search,
      int start = 0}) async {
    listCalls.add((company, status, search));
    final visible = (row(company)['title'] as String).contains(search) &&
        (status == SecretariatStatus.all ||
            active == (status == SecretariatStatus.active));
    return SecretariatPageData.fromMap({
      'company': company,
      'can_create': false,
      'counts': {
        'all': 1,
        'active': active ? 1 : 0,
        'inactive': active ? 0 : 1
      },
      'total': visible ? 1 : 0,
      'next_start': null,
      'items': [if (visible) row(company)],
    });
  }

  @override
  Future<SecretariatDetails> details(String company, String id) async {
    calls.add((company, id));
    if (pending != null) return pending!.future;
    if (failure != null) throw failure!;
    return detail(company);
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

  Future<void> mount(WidgetTester tester, Fixture fixture, double width,
      {ValueNotifier<String>? office}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 860);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: AsoudTheme.light,
      builder: (_, child) => RepaintBoundary(
          key: captureKey,
          child:
              Directionality(textDirection: TextDirection.rtl, child: child!)),
      home: office == null
          ? SecretariatsPage(company: initialOffice, repository: fixture)
          : ValueListenableBuilder(
              valueListenable: office,
              builder: (_, value, __) =>
                  SecretariatsPage(company: value, repository: fixture)),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, {bool settle = true}) async {
    await tester.tap(find.text('دبیرخانه مرکزی'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> goBack(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
        'opens exact record, renders RTL and preserves filters at $width',
        (tester) async {
      final fixture = Fixture()
        ..active = false
        ..selected = true
        ..canEdit = width != 320;
      await mount(tester, fixture, width);
      await tester.tap(find.text('غیرفعال').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'مرکزی');
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      await open(tester);
      expect(fixture.calls.single, (initialOffice, 'internal-a'));
      expect(find.text('SEC-۰۲۱'), findsOneWidget);
      expect(find.text('غیرفعال'), findsOneWidget);
      expect(find.text('پوشش انتخابی'), findsOneWidget);
      expect(find.text('منابع انسانی'), findsOneWidget);
      expect(find.text('امور مالی'), findsOneWidget);
      expect(find.text('مریم محمدی'), findsOneWidget);
      expect(find.text('تعداد اعضای فعال'), findsOneWidget);
      expect(find.text('۱۷'), findsOneWidget);
      expect(find.text('خلاصه وضعیت دبیرخانه'), findsOneWidget);
      expect(find.text('واحدهای تحت پوشش'), findsOneWidget);
      expect(find.text('دفاتر ثبت فعال'), findsOneWidget);
      expect(find.text('گردش‌کارهای متصل'), findsOneWidget);
      expect(find.text('ویرایش مشخصات'),
          width == 320 ? findsNothing : findsOneWidget);
      for (final label in [
        'مدیریت اعضا',
        'حوزه فعالیت',
        'مدیریت دفاتر ثبت',
        'تنظیم شماره‌گذاری',
        'تنظیمات گردش کار'
      ]) {
        expect(find.text(label), findsNothing);
      }
      expect(find.byType(SecretariatDetailsPage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await goBack(tester);
      expect(find.byType(SecretariatDetailsPage), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'مرکزی');
      expect(fixture.listCalls.last,
          (initialOffice, SecretariatStatus.inactive, 'مرکزی'));
      expect(find.text('دبیرخانه مرکزی'), findsOneWidget);
    });
  }

  testWidgets('a late response is discarded after the current office changes',
      (tester) async {
    final fixture = Fixture()..pending = Completer<SecretariatDetails>();
    final office = ValueNotifier(initialOffice);
    addTearDown(office.dispose);
    await mount(tester, fixture, 390, office: office);
    await open(tester, settle: false);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    office.value = otherOffice;
    await tester.pump();
    await tester.pumpAndSettle();
    fixture.pending!.complete(fixture.detail(initialOffice));
    await tester.pumpAndSettle();
    expect(find.text('دبیرخانه مرکزی'), findsNothing);
    expect(find.textContaining('دفتر جاری تغییر کرده است'), findsOneWidget);
    await goBack(tester);
    expect(find.text('دبیرخانه دوم'), findsOneWidget);
  });

  testWidgets('network retry, whole office, without a contact', (tester) async {
    final fixture = Fixture()
      ..failure = const ApiException(kind: ApiFailureKind.network, message: '')
      ..withContact = false;
    await mount(tester, fixture, 390);
    await open(tester);
    expect(find.textContaining('ارتباط با سرور'), findsOneWidget);
    fixture.failure = null;
    await tester.tap(find.text('تلاش دوباره'));
    await tester.pumpAndSettle();
    expect(find.text('کل دفتر کار'), findsOneWidget);
    expect(find.text('تعیین نشده'), findsOneWidget);
    expect(find.text('فعال'), findsOneWidget);
  });

  testWidgets('missing record and forbidden are terminal', (tester) async {
    final fixture = Fixture()
      ..failure = const ApiException(
          kind: ApiFailureKind.validation,
          code: 'SECRETARIAT_NOT_FOUND',
          message: '');
    await mount(tester, fixture, 390);
    await open(tester);
    expect(find.text('دبیرخانه پیدا نشد'), findsOneWidget);
    expect(find.text('تلاش دوباره'), findsNothing);
    await goBack(tester);
    fixture.failure =
        const ApiException(kind: ApiFailureKind.forbidden, message: '');
    await open(tester);
    expect(find.text('دسترسی محدود است'), findsOneWidget);
    expect(find.text('تلاش دوباره'), findsNothing);
  });

  testWidgets('many coverage chips wrap without overflow', (tester) async {
    final fixture = Fixture()
      ..selected = true
      ..unitCount = 24;
    await mount(tester, fixture, 320);
    await open(tester);
    expect(find.text('پوشش انتخابی'), findsOneWidget);
    expect(find.text('واحد آزمایشی 23'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  if (const bool.fromEnvironment('ASOUD_SECRETARIAT_CAPTURE')) {
    testWidgets('capture four details states', (tester) async {
      final fixture = Fixture();
      await mount(tester, fixture, 390);
      for (final variant in ['active', 'inactive', 'selected', 'no-contact']) {
        fixture.active = variant != 'inactive';
        fixture.selected = variant == 'selected';
        fixture.withContact = variant != 'no-contact';
        await open(tester);
        final boundary =
            tester.renderObject<RenderRepaintBoundary>(find.byKey(captureKey));
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('../runtime-checks/secretariat-details-$variant.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
        await goBack(tester);
      }
    });
  }
}
