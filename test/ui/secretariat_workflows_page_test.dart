import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/secretariats/data/secretariat_workflows.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariat_settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'secretariat_details_page_test.dart' as details;

const _frame = ValueKey('phase62-frame');
const _workflow = {
  'id': 'wf',
  'title': 'گردش مکاتبات',
  'module': 'اداری',
  'version': 2,
  'status': 'Inactive',
  'readiness': 'Pending',
  'target': 'Request',
  'selectable': true
};
const _office = {
  'title': 'دبیرخانه مرکزی',
  'company_name': 'دفتر آزمایشی',
  'code': 'SEC-001',
  'active': true
};

class _Fixture extends details.Fixture
    implements SecretariatWorkflowsRepository {
  bool saved = false;
  bool manage = true;
  bool fixedActive = true;
  String? direction, policy;
  int writes = 0;
  Completer<Map>? delayed;

  Map get _fixed => {
        'id': 'r1',
        'title': 'دفتر وارده مرکزی',
        'code': 'IN-01',
        'active': fixedActive,
        'direction': 'Incoming',
        'numbering_ready': false,
      };

  Map get _stage => {
        'id': 's',
        'title': 'ثبت دبیرخانه',
        'selectable': true,
        'revision': 'revision',
        if (saved) ...{'direction': direction, 'policy': policy},
        if (saved && policy == 'Fixed') ...{
          'register_id': 'r1',
          'register': _fixed
        },
      };

  @override
  Future<Map> workflowLinks(String company, String id, String search,
      String direction, int start) async {
    if (delayed != null) return delayed!.future;
    final visible = saved &&
        (direction == 'all' || direction == this.direction) &&
        search.isEmpty;
    return {
      'secretariat': _office,
      'can_manage': manage,
      'total': visible ? 1 : 0,
      'counts': {
        'all': saved ? 1 : 0,
        'Incoming': this.direction == 'Incoming' ? 1 : 0,
        'Outgoing': this.direction == 'Outgoing' ? 1 : 0
      },
      'items': [
        if (visible) {'workflow': _workflow, 'stage': _stage}
      ]
    };
  }

  @override
  Future<Map> workflowChoices(
          String company, String id, String search, int start) async =>
      {
        'items': [
          _workflow,
          {
            ..._workflow,
            'id': 'active',
            'title': 'صدور معرفی‌نامه',
            'selectable': false,
            'status': 'Active',
            'reason': 'نسخهٔ مستقل برای ویرایش وجود ندارد.'
          }
        ]
      };

  @override
  Future<Map> workflowContext(
          String company, String id, String definition) async =>
      {
        'workflow': _workflow,
        'secretariat': _office,
        'stages': [_stage],
        'registers': [
          _fixed,
          {
            'id': 'r2',
            'title': 'دفتر صادره مرکزی',
            'code': 'OUT-01',
            'active': true,
            'direction': 'Outgoing',
            'numbering_ready': false
          },
        ]
      };

  @override
  Future<void> saveWorkflowLink(
      String company,
      String id,
      String definition,
      String stage,
      String revision,
      String direction,
      String policy,
      String? register,
      String requestKey) async {
    writes++;
    saved = true;
    this.direction = direction;
    this.policy = policy;
    expect(register, policy == 'Fixed' ? 'r1' : null);
    expect(revision, 'revision');
  }
}

class _RecoveryFixture extends _Fixture
    implements SecretariatRecoveryDesignRepository {
  Map<String, Object>? recorded;

  @override
  Future<Map> workflowContext(
          String company, String id, String definition) async =>
      {
        ...await super.workflowContext(company, id, definition),
        'can_nominate_recovery': true
      };

  @override
  Future<Map> recoveryPeople(String company, String id, String definition,
          String stage, String search, int start) async =>
      {
        'company': company,
        'items': [
          {'id': 'EMP-1', 'title': 'پرسنل آزمایشی اول', 'has_permission': true},
          {
            'id': 'EMP-2',
            'title': 'پرسنل آزمایشی دوم',
            'has_permission': false
          },
        ],
      };

  @override
  Future<void> saveWorkflowLinkWithRecovery(
      String company,
      String id,
      String definition,
      String stage,
      String revision,
      String direction,
      String policy,
      String? register,
      String requestKey,
      Map<String, Object> recoveryPolicy) async {
    recorded = recoveryPolicy;
    await saveWorkflowLink(company, id, definition, stage, revision, direction,
        policy, register, requestKey);
  }
}

Future<void> _open(WidgetTester tester, _Fixture repository, double width,
    {ValueNotifier<String>? office}) async {
  await tester.binding.setSurfaceSize(Size(width, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(RepaintBoundary(
      key: _frame,
      child: MaterialApp(
          theme: AsoudTheme.light,
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    onPressed: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => SecretariatSettingsPage(
                                company: details.initialOffice,
                                repository: repository,
                                currentOffice: office ?? ValueNotifier(details.initialOffice)))),
                    child: const Text('باز کردن دبیرخانه'))),
          ))));
  await tester.tap(find.text('باز کردن دبیرخانه'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('اتصال گردش‌کارهای مکاتبات'));
  await tester.tap(find.text('اتصال گردش‌کارهای مکاتبات'));
  await tester.pump();
}

Future<void> _capture(WidgetTester tester, String name,
    {String phase = 'phase62', String flag = 'ASOUD_CAPTURE_PHASE62'}) async {
  if (Platform.environment[flag] != '1') return;
  await tester.runAsync(() async {
    final boundary =
        tester.renderObject<RenderRepaintBoundary>(find.byKey(_frame));
    final image = await boundary.toImage();
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('../runtime-checks/$phase-$name.png')
          .writeAsBytes(data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).last;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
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
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('office links, valid selection and inert save at $width',
        (tester) async {
      final fixture = _Fixture();
      await _open(tester, fixture, width);
      await tester.pumpAndSettle();
      expect(find.text('هنوز ارتباطی با گردش کار تعریف نشده است.'),
          findsOneWidget);
      await _capture(tester, 'empty-${width.toInt()}');
      await _tap(tester, 'اتصال به گردش کار موجود');
      expect(find.text('نسخهٔ مستقل برای ویرایش وجود ندارد.'), findsOneWidget);
      await _capture(tester, 'picker-${width.toInt()}');
      await _tap(tester, 'گردش مکاتبات');
      await _tap(tester, 'انتخاب مرحله موجود *');
      await _tap(tester, 'ثبت دبیرخانه');
      await _tap(tester, 'جهت ثبت رسمی *');
      await _tap(tester, width == 320 ? 'دفتر وارده' : 'دفتر صادره');
      if (width == 320) {
        await _tap(tester, 'انتخاب دفتر ثبت *');
        await _tap(tester, 'دفتر وارده مرکزی — IN-01');
      } else {
        await _tap(tester, 'دفتر ثبت مشخص');
        await _tap(tester, 'انتخاب توسط کاربر مجاز هنگام اقدام');
      }
      await _capture(tester, 'form-${width.toInt()}');
      await _tap(tester, 'ذخیره تنظیمات');
      await _capture(tester, 'confirm-${width.toInt()}');
      await _tap(tester, 'تأیید');
      expect(fixture.writes, 1);
      expect(find.text('تنظیم غیرعملیاتی'), findsOneWidget);
      await _capture(tester, 'saved-${width.toInt()}');
      await _tap(tester, width == 320 ? 'صادره' : 'وارده');
      expect(find.textContaining('نتیجه‌ای برای'), findsOneWidget);
      await _capture(tester, 'filtered-${width.toInt()}');
      expect(tester.takeException(), isNull);
    });
    testWidgets('nomination takes two explicit selections at $width',
        (tester) async {
      final fixture = _RecoveryFixture()
        ..saved = true
        ..direction = 'Incoming'
        ..policy = 'DuringAction';
      await _open(tester, fixture, width);
      await tester.pumpAndSettle();
      await _tap(tester, 'گردش مکاتبات');
      Future<void> pick(Finder target) async {
        await Scrollable.ensureVisible(tester.element(target), alignment: .35);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await pick(
          find.widgetWithText(SwitchListTile, 'امکان تعیین تکلیف مدیریتی'));
      expect(
          tester
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'ذخیره تنظیمات'))
              .onPressed,
          isNull);
      await pick(find.widgetWithText(CheckboxListTile, 'پرسنل آزمایشی اول'));
      await pick(find.widgetWithText(CheckboxListTile, 'پرسنل آزمایشی دوم'));
      expect(find.text('فعلاً فاقد مجوز تخصصی'), findsOneWidget);
      expect(fixture.writes, 0);
      await Scrollable.ensureVisible(
          tester.element(find.text('تعیین تکلیف وظایف')),
          alignment: .05);
      await tester.pumpAndSettle();
      await _capture(tester, 'nomination-${width.toInt()}',
          phase: 'phase652b', flag: 'ASOUD_CAPTURE_PHASE652B');
      await _tap(tester, 'ذخیره تنظیمات');
      await _tap(tester, 'تأیید');
      expect(fixture.recorded, {
        'schema_version': 1,
        'enabled': true,
        'manager_employees': ['EMP-1', 'EMP-2']
      });
      expect(fixture.writes, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'an inactive fixed register is preserved until an explicit edit; cancelling writes nothing',
      (tester) async {
    final fixture = _Fixture()
      ..saved = true
      ..direction = 'Incoming'
      ..policy = 'Fixed'
      ..fixedActive = false;
    await _open(tester, fixture, 390);
    await tester.pumpAndSettle();
    await _tap(tester, 'گردش مکاتبات');
    expect(find.text('ویرایش ارتباط مرحله'), findsOneWidget);
    expect(find.textContaining('دفتر مقصد غیرفعال است'), findsOneWidget);
    await _capture(tester, 'inactive-register');
    await _tap(tester, 'دفتر ثبت مشخص');
    await _tap(tester, 'انتخاب توسط کاربر مجاز هنگام اقدام');
    await _tap(tester, 'انصراف');
    expect(find.text('انصراف از تغییرات؟'), findsOneWidget);
    await _capture(tester, 'cancel');
    await _tap(tester, 'انصراف');
    expect(fixture.writes, 0);
    expect(find.textContaining('دفتر وارده مرکزی (غیرفعال)'), findsOneWidget);
  });

  testWidgets('read only and office change discard late response',
      (tester) async {
    final office = ValueNotifier(details.initialOffice);
    addTearDown(office.dispose);
    final fixture = _Fixture()..manage = false;
    await _open(tester, fixture, 390, office: office);
    await tester.pumpAndSettle();
    expect(find.text('اتصال به گردش کار موجود'), findsNothing);
    fixture.delayed = Completer();
    await tester.enterText(find.byType(TextField), 'گواهی');
    await tester.pump(const Duration(milliseconds: 400));
    office.value = 'second';
    fixture.delayed!.complete({
      'secretariat': _office,
      'items': [],
      'total': 0,
      'can_manage': true,
      'counts': {'all': 0, 'Incoming': 0, 'Outgoing': 0}
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('دفتر جاری تغییر کرده'), findsOneWidget);
    expect(find.text('دفتر آزمایشی'), findsNothing);
    expect(fixture.writes, 0);
  });
}
