import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/secretariats/data/secretariat_numbering_format.dart';
import 'package:asoud_erp/features/secretariats/data/secretariat_registers.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariat_settings_page.dart';
import 'package:asoud_erp/features/secretariats/presentation/secretariat_registers_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'secretariat_details_page_test.dart' as directory;

const frame = ValueKey('registers-frame');

class RegisterFixture extends directory.Fixture
    implements
        SecretariatRegisterEditRepository,
        SecretariatRegisterCreateRepository,
        SecretariatNumberingRepository,
        SecretariatNumberingDraftRepository {
  bool manage = true, empty = false;
  int limit = 30;
  Object? readFailure;
  Object? createFailure;
  Object? editFailure;
  Completer<void>? pendingEdit, pendingDetail;
  final updates = <RegisterValues>[];
  final events = <Map>[];
  RegisterHistory? nativeHistory;
  RegisterNumbering? savedNumbering;
  RegisterHistory? nativeNumberingHistory;
  int? numberingYear = 1405;
  bool readNumbering = false;
  Object? numberingFailure;
  final numberingWrites = <NumberingValues>[];
  final deviceDrafts = <(String, String, String), NumberingDeviceDraft>{};

  @override
  Future<NumberingDeviceDraft?> readNumberingDraft(
      String company, String parent, String register) async =>
      deviceDrafts[(company, parent, register)];

  @override
  Future<void> storeNumberingDraft(String company, String parent, String register,
      NumberingDeviceDraft values) async {
    deviceDrafts[(company, parent, register)] = values;
  }
  int revision = 1;
  Completer<void>? pendingCreate;
  final suggestions = <RegisterType, Completer<String>>{};
  final createdDrafts = <RegisterDraft>[];
  bool parentActive = true;
  Completer<SecretariatRegisterPageData>? pendingRegisters;
  final registerCalls =
      <(String, String, String, RegisterType, RegisterStatus, int)>[];
  final opened = <String>[];
  final sample = [
    (
      id: 'a',
      title: 'دفتر وارده مرکزی',
      code: 'REG-001',
      type: 'Incoming',
      active: true
    ),
    (
      id: 'b',
      title: 'دفتر صادره مرکزی',
      code: 'REG-002',
      type: 'Outgoing',
      active: true
    ),
    (
      id: 'c',
      title: 'دفتر وارده قراردادها',
      code: 'REG-003',
      type: 'Incoming',
      active: true
    ),
    (
      id: 'd',
      title: 'دفتر صادره قدیمی',
      code: 'REG-004',
      type: 'Outgoing',
      active: false
    ),
  ];

  Map<String, Object?> header(String company, String id) => {
        ...row(company),
        'company_name': company,
        'id': id,
        'active': parentActive,
        if (id != 'internal-a') 'title': 'دبیرخانه دوم',
      };

  Map<String, Object> record(String id) {
    final r = sample.firstWhere((r) => r.id == id);
    return {
      'id': id,
      'title': r.title,
      'code': r.code,
      'type': r.type,
      'active': r.active
    };
  }

  @override
  Future<SecretariatRegisterPageData> registers(
      String company, String secretariatId,
      {String search = '',
      RegisterStatus status = RegisterStatus.all,
      RegisterType type = RegisterType.all,
      int start = 0}) async {
    registerCalls.add((company, secretariatId, search, type, status, start));
    if (readFailure != null) throw readFailure!;
    if (pendingRegisters case final response?) return response.future;
    final values =
        empty || secretariatId != 'internal-a' ? sample.take(0) : sample;
    final folded = search.toLowerCase();
    final visible = [
      for (final row in values)
        if ((type == RegisterType.all || row.type == type.wire) &&
            (status == RegisterStatus.all ||
                row.active == (status == RegisterStatus.active)) &&
            (row.title.contains(search) ||
                row.code.toLowerCase().contains(folded)))
          record(row.id),
    ];
    return SecretariatRegisterPageData.fromMap({
      'secretariat': header(company, secretariatId),
      'can_manage': manage,
      'counts': {
        'all': values.length,
        'active': values.where((row) => row.active).length,
        'inactive': values.where((row) => !row.active).length
      },
      'total': visible.length,
      'next_start': start + limit < visible.length ? start + limit : null,
      'items': visible.skip(start).take(limit).toList(),
    });
  }

  @override
  Future<RegisterDetails> register(
      String company, String secretariatId, String registerId) async {
    opened.add(registerId);
    if (pendingDetail case final wait?) await wait.future;
    return RegisterDetails.fromMap(
        registerData(company, secretariatId, registerId));
  }

  Map registerData(String company, String parent, String id) => {
        'secretariat': header(company, parent),
        'register': record(id),
        'revision': '$revision',
        'can_edit': manage,
        'can_view_history': manage,
        'can_view_numbering': manage || readNumbering,
        'numbering_saved_year': savedNumbering?.year,
      };

  @override
  Future<RegisterDetails> updateRegister(String company, String parent,
      String id, String version, RegisterValues changes) async {
    updates.add(changes);
    if (pendingEdit case final wait?) await wait.future;
    if (editFailure case final error?) throw error;
    if ('$revision' != version) {
      throw const ApiException(
          kind: ApiFailureKind.validation,
          message: 'مشخصات تغییر کرده است.',
          code: 'SECRETARIAT_REGISTER_CONFLICT');
    }
    applyEdit(id, changes);
    return RegisterDetails.fromMap(registerData(company, parent, id));
  }

  void applyEdit(String id, RegisterValues changes) {
    final i = sample.indexWhere((row) => row.id == id);
    final before = record(id);
    sample[i] = (
      id: id,
      title: changes.title,
      code: changes.code,
      type: changes.type.wire,
      active: changes.active
    );
    ++revision;
    final after = record(id);
    events.insert(0, {
      'kind': 'edited',
      'at': '2026-11-27 10:14:00',
      'actor': 'مدیر آزمایشی',
      'changes': [
        for (final entry in {
          'title': 'register_name',
          'code': 'register_code',
          'type': 'register_type',
          'active': 'is_active',
        }.entries)
          if (before[entry.key] != after[entry.key])
            {
              'field': entry.value,
              'before': before[entry.key],
              'after': after[entry.key],
            }
      ],
    });
  }

  @override
  Future<RegisterHistory> registerHistory(
      String company, String parent, String id,
      {int start = 0}) async {
    if (!manage) {
      throw const ApiException(
          kind: ApiFailureKind.forbidden, message: 'denied');
    }
    if (nativeHistory case final captured?) return captured;
    return RegisterHistory.fromMap({
      ...registerData(company, parent, id),
      'partial': false,
      'next_start': null,
      'events': [
        ...events,
        {
          'kind': 'created',
          'at': '2026-11-26 12:00:00',
          'actor': 'مدیر آزمایشی',
          'changes': []
        }
      ],
    });
  }

  Map numberingMap(String company, String parent, String id,
          {NumberingValues? values}) =>
      {
        ...registerData(company, parent, id),
        'year': numberingYear,
        'timezone': numberingYear != null ? 'Asia/Tehran' : null,
        'can_prepare': manage,
        'saved': values != null,
        'shared_locked': values != null,
        'shared_abbreviation': values?.shared ?? '',
        'register_abbreviation': values?.mark ?? '',
        'separator': values?.separator ?? '/',
        'digit_width': values?.width ?? 4,
        'start_number': values?.start ?? 1,
      };

  @override
  Future<RegisterNumbering> numbering(
          String company, String parent, String id) async =>
      savedNumbering ??
      RegisterNumbering.fromMap(numberingMap(company, parent, id));

  @override
  Future<RegisterNumbering> saveNumbering(String company, String parent,
      String id, int year, String revision, NumberingValues values) async {
    numberingWrites.add(values);
    if (numberingFailure case final failure?) throw failure;
    final result = RegisterNumbering.fromMap(
        numberingMap(company, parent, id, values: values));
    return savedNumbering = result;
  }

  @override
  Future<RegisterHistory> numberingHistory(
          String company, String parent, String id,
          {int start = 0}) async =>
      nativeNumberingHistory ??
      RegisterHistory.fromMap({
        ...registerData(company, parent, id),
        'partial': false,
        'next_start': null,
        'events': [
          if (savedNumbering != null)
            {
              'kind': 'numbering_created',
              'year': savedNumbering!.year,
              'at': '2026-11-27 10:14:00',
              'actor': 'مدیر آزمایشی',
              'changes': [],
            },
        ],
      });

  @override
  Future<RegisterSecretariat> registerCreateContext(
      String company, String id) async {
    if (!manage) {
      throw const ApiException(
          kind: ApiFailureKind.forbidden, message: 'denied');
    }
    return RegisterSecretariat.fromMap(header(company, id));
  }

  @override
  Future<String> suggestRegisterCode(
      String company, String id, RegisterType type) async {
    if (suggestions[type] case final answer?) return answer.future;
    return type == RegisterType.incoming ? 'IN-01' : 'OUT-01';
  }

  @override
  Future<SecretariatRegister> createRegister(
      String company, String id, RegisterDraft draft) async {
    createdDrafts.add(draft);
    if (pendingCreate case final response?) await response.future;
    if (createFailure case final error?) throw error;
    if (empty) sample.clear();
    empty = false;
    sample.insert(0, (
      id: 'created',
      title: draft.title,
      code: draft.code,
      type: draft.type.wire,
      active: draft.active
    ));
    return SecretariatRegister.fromMap(record('created'));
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

  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('ASOUD_REGISTERS_CAPTURE')) return;
    await tester.runAsync(() async {
      final layer =
          tester.renderObject<RenderRepaintBoundary>(find.byKey(frame));
      final image = await layer.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('../runtime-checks/secretariat-registers-$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> mount(WidgetTester tester, Widget home, double width) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width,
        const bool.fromEnvironment('ASOUD_REGISTERS_CAPTURE') ? 1180 : 1050);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
        theme: AsoudTheme.light,
        builder: (_, child) => RepaintBoundary(
            key: frame,
            child: Directionality(
                textDirection: TextDirection.rtl, child: child!)),
        home: home));
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder stat(RegisterStatus value) =>
      find.byKey(ValueKey('register-status-${value.name}'));
  Finder field(String suffix) => find.descendant(
      of: find.byKey(ValueKey('register-create-$suffix')),
      matching: find.byType(TextField));
  String value(WidgetTester tester, String suffix) =>
      tester.widget<TextField>(field(suffix)).controller!.text;
  Future<void> filter(WidgetTester tester, RegisterType value) async {
    await tap(tester, find.byTooltip('فیلتر نوع دفتر ثبت'));
    await tap(tester, find.widgetWithText(ListTile, value.filterLabel));
    await tap(tester, find.text('تأیید فیلتر'));
  }

  Future<void> query(WidgetTester tester, String value) async {
    await tester.enterText(find.byType(TextField), value);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
  }

  Widget list(RegisterFixture fixture,
          {String id = 'internal-a', ValueNotifier<String>? office}) =>
      SecretariatRegistersPage(
          company: directory.initialOffice,
          secretariatId: id,
          title: 'دبیرخانه مرکزی',
          repository: fixture,
          currentOffice: office);

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
        'real details and create navigation, combined filters at $width',
        (tester) async {
      final fixture = RegisterFixture()..parentActive = false;
      await mount(
          tester,
          SecretariatSettingsPage(
              company: directory.initialOffice,
              currentOffice: ValueNotifier(directory.initialOffice),
              repository: fixture),
          width);
      await tester.pumpAndSettle();
      if (width == 390) await capture(tester, 'entry');
      await tap(tester, find.text('مدیریت دفاتر ثبت'));
      expect(find.text('۴ دفتر ثبت'), findsOneWidget);
      await capture(tester, 'list-${width.toInt()}');
      await tap(tester, stat(RegisterStatus.active));
      expect(find.text('۳ دفتر ثبت'), findsOneWidget);
      if (width == 390) await capture(tester, 'active');
      await tap(tester, stat(RegisterStatus.inactive));
      expect(find.text('۱ دفتر ثبت'), findsOneWidget);
      if (width == 390) await capture(tester, 'inactive');
      await tap(tester, stat(RegisterStatus.all));
      await tap(tester, find.byTooltip('فیلتر نوع دفتر ثبت'));
      if (width == 390) await capture(tester, 'filter');
      await tap(tester, find.widgetWithText(ListTile, 'دفاتر وارده'));
      await tap(tester, find.text('تأیید فیلتر'));
      expect(find.text('۲ دفتر ثبت'), findsOneWidget);
      if (width == 390) await capture(tester, 'incoming');
      await filter(tester, RegisterType.outgoing);
      if (width == 390) await capture(tester, 'outgoing');
      await tap(tester, stat(RegisterStatus.inactive));
      expect(fixture.registerCalls.last.$4, RegisterType.outgoing);
      expect(fixture.registerCalls.last.$5, RegisterStatus.inactive);
      if (width == 390) await capture(tester, 'combined');
      await query(tester, 'reg-004');
      await tap(tester, find.text('دفتر صادره قدیمی'));
      expect(fixture.opened, ['d']);
      expect(find.text('جزئیات دفتر ثبت'), findsOneWidget);
      expect(find.text('REG-004'), findsOneWidget);
      await capture(tester, 'detail-outgoing-${width.toInt()}');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'reg-004');
      expect(find.widgetWithText(InputChip, 'دفاتر صادره'), findsOneWidget);
      await tap(tester, find.text('ایجاد دفتر ثبت جدید'));
      expect(find.text('ایجاد دفتر ثبت'), findsOneWidget);
      expect(value(tester, 'code'), 'IN-01');
      expect(find.textContaining('صرفاً برای آماده‌سازی تنظیمات انجام می‌شود'),
          findsOneWidget);
      await capture(tester, 'create-${width.toInt()}');
      await tap(tester, find.text('انصراف'));
      expect(fixture.createdDrafts, isEmpty);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'reg-004');
      await query(tester, 'ناموجود');
      expect(find.text('دفتر ثبتی یافت نشد'), findsOneWidget);
      if (width == 390) await capture(tester, 'no-results');
      await tap(tester, find.text('پاک کردن فیلترها'));
      expect(find.text('۴ دفتر ثبت'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty and read-only states reflect backend capability',
      (tester) async {
    final fixture = RegisterFixture()..empty = true;
    await mount(tester, list(fixture), 390);
    await tester.pumpAndSettle();
    expect(find.text('هنوز دفتر ثبتی ایجاد نشده است'), findsOneWidget);
    expect(find.text('ایجاد اولین دفتر ثبت'), findsOneWidget);
    await capture(tester, 'empty');
    final readonly = RegisterFixture()..manage = false;
    await tester.pumpWidget(const SizedBox());
    await mount(tester, list(readonly), 390);
    await tester.pumpAndSettle();
    expect(find.text('ایجاد دفتر ثبت جدید'), findsNothing);
    expect(find.text('دفتر وارده مرکزی'), findsOneWidget);
    await tap(tester, find.text('دفتر وارده مرکزی'));
    expect(readonly.opened, ['a']);
  });

  testWidgets('first register, manual canonical code and refresh from server',
      (tester) async {
    final fixture = RegisterFixture()..empty = true;
    await mount(tester, list(fixture), 390);
    await tester.pumpAndSettle();
    await tap(tester, find.text('ایجاد اولین دفتر ثبت'));
    final save = find.widgetWithText(FilledButton, 'ذخیره');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.enterText(field('name'), '  نامه‌های وارده  ');
    await tester.enterText(field('code'), ' ki-۰١ ');
    await tester.pumpAndSettle();
    await tap(
        tester, find.byKey(const ValueKey('register-create-type-outgoing')));
    expect(value(tester, 'code'), ' ki-۰١ ');
    await tap(tester, find.byType(Switch));
    await capture(tester, 'create-manual');
    await tap(tester, save);
    expect(fixture.createdDrafts.single.code, 'KI-01');
    expect(fixture.createdDrafts.single.title, 'نامه‌های وارده');
    expect(fixture.createdDrafts.single.active, isFalse);
    expect(fixture.createdDrafts.single.type, RegisterType.outgoing);
    expect(fixture.registerCalls.last.$4, RegisterType.all);
    expect(fixture.registerCalls.last.$5, RegisterStatus.all);
    expect(find.text('۱ دفتر ثبت'), findsOneWidget);
    expect(find.textContaining('ایجاد شد'), findsOneWidget);
    await capture(tester, 'create-success');
    expect(tester.takeException(), isNull);
  });

  testWidgets('duplicate leaves fields and timeout keeps the exact retry draft',
      (tester) async {
    final fixture = RegisterFixture()
      ..createFailure = const ApiException(
          kind: ApiFailureKind.validation,
          message: 'تکراری',
          code: 'SECRETARIAT_REGISTER_CODE_TAKEN');
    await mount(tester, list(fixture), 390);
    await tester.pumpAndSettle();
    await tap(tester, find.text('ایجاد دفتر ثبت جدید'));
    await tester.enterText(field('name'), 'دفتر جدید');
    await tester.pumpAndSettle();
    await tap(tester, find.text('ذخیره'));
    expect(find.textContaining('این کد قبلاً'), findsOneWidget);
    expect(value(tester, 'name'), 'دفتر جدید');
    expect(value(tester, 'code'), 'IN-01');
    await capture(tester, 'create-duplicate');
    fixture.createFailure =
        const ApiException(kind: ApiFailureKind.timeout, message: 'timeout');
    await tester.enterText(field('code'), 'IN-02');
    await tester.pumpAndSettle();
    await tap(tester, find.text('ذخیره'));
    expect(tester.widget<TextField>(field('code')).enabled, isFalse);
    final (failed, pending) =
        (fixture.createdDrafts.first, fixture.createdDrafts.last);
    expect(pending.requestKey, isNot(failed.requestKey));
    fixture.createFailure = null;
    await tap(tester, find.text('پیگیری ذخیره'));
    expect(fixture.createdDrafts.last, pending);
    expect(find.text('۵ دفتر ثبت'), findsOneWidget);
  });

  testWidgets('save cannot double-submit or leave while a request is pending',
      (tester) async {
    final request = Completer<void>();
    final fixture = RegisterFixture()..pendingCreate = request;
    await mount(tester, list(fixture), 320);
    await tester.pumpAndSettle();
    await tap(tester, find.text('ایجاد دفتر ثبت جدید'));
    await tester.enterText(field('name'), 'دفتر وارده دوم');
    await tester.pumpAndSettle();
    final save =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'ذخیره'));
    save.onPressed!();
    save.onPressed!();
    await tester.pump();
    expect(fixture.createdDrafts, hasLength(1));
    expect(find.text('در حال ذخیره'), findsOneWidget);
    await capture(tester, 'create-saving');
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('ایجاد دفتر ثبت'), findsOneWidget);
    request.complete();
    await tester.pumpAndSettle();
    expect(find.text('دفتر ثبت با موفقیت ایجاد شد.'), findsOneWidget);
    expect(fixture.createdDrafts, hasLength(1));
  });

  testWidgets(
      'stale type suggestion and manual override, suggestion error and confirm cancel',
      (tester) async {
    final slow = Completer<String>();
    final fixture = RegisterFixture()
      ..suggestions[RegisterType.incoming] = slow;
    await mount(tester, list(fixture), 390);
    await tester.pumpAndSettle();
    await tap(tester, find.text('ایجاد دفتر ثبت جدید'));
    await tap(
        tester, find.byKey(const ValueKey('register-create-type-outgoing')));
    expect(value(tester, 'code'), 'OUT-01');
    await capture(tester, 'create-outgoing');
    slow.complete('IN-90');
    await tester.pumpAndSettle();
    expect(value(tester, 'code'), 'OUT-01');
    final error = Completer<String>();
    fixture.suggestions[RegisterType.incoming] = error;
    await tap(
        tester, find.byKey(const ValueKey('register-create-type-incoming')));
    error.completeError(
        const ApiException(kind: ApiFailureKind.network, message: 'offline'));
    await tester.pumpAndSettle();
    expect(find.textContaining('پیشنهاد دریافت نشد'), findsOneWidget);
    await tester.enterText(field('code'), 'IN-01');
    await tester.pumpAndSettle();
    await tap(
        tester, find.byKey(const ValueKey('register-create-type-outgoing')));
    expect(value(tester, 'code'), 'IN-01');
    await tap(tester, find.text('انصراف'));
    expect(find.text('انصراف از ایجاد دفتر ثبت؟'), findsOneWidget);
    await capture(tester, 'create-cancel');
    await tap(tester, find.text('بازگشت به فرم'));
    expect(value(tester, 'code'), 'IN-01');
    await tap(tester, find.text('انصراف'));
    await tap(tester, find.text('خروج از فرم'));
    expect(fixture.createdDrafts, isEmpty);
  });

  testWidgets('create context does not survive a change of office',
      (tester) async {
    final fixture = RegisterFixture();
    final office = ValueNotifier(directory.initialOffice);
    addTearDown(office.dispose);
    await mount(tester, list(fixture, office: office), 390);
    await tester.pumpAndSettle();
    await tap(tester, find.text('ایجاد دفتر ثبت جدید'));
    await tester.enterText(field('name'), 'نام در دفتر قبلی');
    office.value = directory.otherOffice;
    await tester.pumpAndSettle();
    office.value = directory.initialOffice;
    await tester.pumpAndSettle();
    expect(find.textContaining('دفتر جاری تغییر کرده'), findsOneWidget);
    expect(find.byKey(const ValueKey('register-create-name')), findsNothing);
    expect(fixture.createdDrafts, isEmpty);
  });

  testWidgets('register settings, deactivation, history and filtered refresh',
      (tester) async {
    final fixture = RegisterFixture()..parentActive = false;
    await mount(tester, list(fixture), 390);
    await tester.pumpAndSettle();
    await tap(tester, stat(RegisterStatus.active));
    await query(tester, 'reg-001');
    await tap(tester, find.text('دفتر وارده مرکزی'));
    expect(find.text('دبیرخانه مالک غیرفعال است.'), findsOneWidget);
    await capture(tester, 'detail-incoming');
    await tap(tester, find.text('تنظیمات شماره‌گذاری'));
    expect(find.text('دوره شماره‌گذاری'), findsOneWidget);
    await tap(tester, find.text('انصراف'));
    await tap(tester, find.text('تاریخچه تغییرات'));
    expect(find.textContaining('هنوز تغییری'), findsOneWidget);
    await capture(tester, 'history-empty');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(tester, find.text('ویرایش مشخصات'));
    expect(find.text('ویرایش دفتر ثبت'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'ذخیره تغییرات');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await capture(tester, 'edit-initial');
    await tester.enterText(field('code'), 'reg-۰۰۱');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.enterText(field('name'), 'دفتر صادره امور اداری');
    await tester.pumpAndSettle();
    await tap(
        tester, find.byKey(const ValueKey('register-create-type-outgoing')));
    expect(value(tester, 'code'), 'reg-۰۰۱');
    await tester.enterText(field('code'), 'ADMIN-01');
    await tester.pumpAndSettle();
    await tap(tester, find.byType(Switch));
    await tap(tester, save);
    expect(find.text('غیرفعال کردن دفتر ثبت'), findsOneWidget);
    await capture(tester, 'edit-deactivate');
    await tap(tester, find.text('ادامه ویرایش'));
    expect(fixture.updates, isEmpty);
    await tap(tester, save);
    await tap(tester, find.text('تأیید'));
    expect(fixture.updates.single.active, isFalse);
    expect(find.text('ADMIN-01'), findsOneWidget);
    await capture(tester, 'detail-after-edit');
    await tap(tester, find.text('تاریخچه تغییرات'));
    expect(find.text('مقدار قبلی: REG-001'), findsOneWidget);
    expect(find.text('مقدار جدید: ADMIN-01'), findsOneWidget);
    expect(find.text('انجام‌دهنده: مدیر آزمایشی'), findsWidgets);
    await capture(tester, 'history-changes');
    for (var i = 0; i < 2; i++) {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'reg-001');
    expect(fixture.registerCalls.last.$5, RegisterStatus.active);
    expect(find.text('دفتر ثبتی یافت نشد'), findsOneWidget);
    await capture(tester, 'list-after-edit');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'edit conflict preserves changes and timeout checks the server before retry',
      (tester) async {
    final fixture = RegisterFixture();
    await mount(tester, list(fixture), 320);
    await tester.pumpAndSettle();
    await tap(tester, find.text('دفتر وارده مرکزی'));
    await tap(tester, find.text('ویرایش مشخصات'));
    await tester.enterText(field('name'), 'نام انتخابی مدیر');
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'ذخیره تغییرات');
    fixture.applyEdit('a', (
      title: 'دفتر وارده مرکزی',
      code: 'REMOTE-01',
      type: RegisterType.incoming,
      active: true
    ));
    await tap(tester, save);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(value(tester, 'name'), 'نام انتخابی مدیر');
    await tap(tester, find.text('بررسی آخرین نسخه'));
    expect(find.text('کد: REMOTE-01'), findsOneWidget);
    await tap(tester, find.text('پذیرش نسخه جدید برای بازبینی'));
    expect(value(tester, 'code'), 'REMOTE-01');
    expect(value(tester, 'name'), 'نام انتخابی مدیر');
    fixture.editFailure = const ApiException(
        kind: ApiFailureKind.validation,
        message: 'این کد قبلاً در همین دبیرخانه استفاده شده است.',
        code: 'SECRETARIAT_REGISTER_CODE_TAKEN');
    await tap(tester, save);
    expect(find.textContaining('این کد قبلاً'), findsOneWidget);
    await capture(tester, 'edit-duplicate');
    fixture.editFailure =
        const ApiException(kind: ApiFailureKind.timeout, message: 'timeout');
    await tester.enterText(field('code'), 'NEXT-01');
    await tester.pumpAndSettle();
    await tap(tester, save);
    expect(tester.widget<TextField>(field('name')).enabled, isFalse);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    fixture.applyEdit('a',
        fixture.updates.last); // Mock committed value with a lost response.
    final number = fixture.updates.length;
    await tap(tester, find.text('بررسی آخرین نسخه'));
    expect(find.text('جزئیات دفتر ثبت'), findsOneWidget);
    expect(find.text('NEXT-01'), findsOneWidget);
    expect(fixture.updates.length, number);
  });

  testWidgets('read-only detail and rejected late detail on office change',
      (tester) async {
    final fixture = RegisterFixture()..manage = false;
    final office = ValueNotifier(directory.initialOffice);
    addTearDown(office.dispose);
    await mount(tester, list(fixture, office: office), 430);
    await tester.pumpAndSettle();
    await tap(tester, find.text('دفتر وارده مرکزی'));
    expect(find.text('ویرایش مشخصات'), findsNothing);
    expect(find.text('تاریخچه تغییرات'), findsNothing);
    expect(find.text('تنظیمات شماره‌گذاری'), findsNothing);
    await capture(tester, 'detail-read-only');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final wait = Completer<void>();
    fixture.pendingDetail = wait;
    final item = find.text('دفتر وارده مرکزی');
    await tester.ensureVisible(item);
    await tester.tap(item);
    await tester.pump();
    office.value = directory.otherOffice;
    wait.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('دفتر جاری تغییر کرده'), findsOneWidget);
    expect(find.text('دفتر وارده مرکزی'), findsNothing);
  });

  Finder numberField(String part) => find.descendant(
      of: find.byKey(ValueKey('numbering-$part')),
      matching: find.byType(TextField));
  Finder sample(String expected) => find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == expected);

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('numbering settings and three previews at $width',
        (tester) async {
      final fixture = RegisterFixture()..parentActive = false;
      await mount(tester, list(fixture), width);
      await tester.pumpAndSettle();
      await tap(tester,
          find.text(width == 430 ? 'دفتر صادره مرکزی' : 'دفتر وارده مرکزی'));
      await tap(tester, find.text('تنظیمات شماره‌گذاری'));
      expect(find.textContaining('هنوز ذخیره نشده'), findsOneWidget);
      await capture(tester, 'numbering-initial-${width.toInt()}');
      await tester.enterText(numberField('shared'), 'م');
      await tester.enterText(numberField('mark'), 'و۱');
      await tester.pumpAndSettle();
      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(numberField('start'), 150,
          scrollable: scrollable);
      await tester.enterText(numberField('start'), '۵٨۰');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(sample('۱۴۰۵/م/و۱/۰۵۸۰'), findsWidgets);
      expect(sample('۱۴۰۵/م/و۱/۰۵۸۱'), findsOneWidget);
      expect(sample('۱۴۰۵/م/و۱/۰۵۸۲'), findsOneWidget);
      if (width == 390) await capture(tester, 'numbering-580');
      await tap(tester, find.byType(DropdownButton<String>));
      await tap(tester, find.text('نقطه .').last);
      expect(sample('۱۴۰۵.م.و۱.۰۵۸۰'), findsWidgets);
      if (width == 390) await capture(tester, 'numbering-dot');
      await tap(tester, find.byType(DropdownButton<String>));
      await tap(tester, find.text('خط تیره -').last);
      expect(sample('۱۴۰۵-م-و۱-۰۵۸۰'), findsWidgets);
      if (width == 390) await capture(tester, 'numbering-dash');
      await tap(tester, find.text('ذخیره تنظیمات'));
      expect(find.text('تأیید تنظیمات شماره‌گذاری'), findsOneWidget);
      if (width == 390) await capture(tester, 'numbering-confirm');
      await tap(tester, find.text('تأیید'));
      final saved = fixture.numberingWrites.single;
      expect(saved.start, 580);
      expect(saved.mark, 'و1');
      expect(find.textContaining('دوره ۱۴۰۵ ذخیره شده است'), findsOneWidget);
      if (width == 390) await capture(tester, 'numbering-saved-detail');
      await tap(tester, find.text('تاریخچه تغییرات'));
      await tap(tester, find.text('شماره‌گذاری'));
      expect(
          find.text('ایجاد تنظیمات شماره‌گذاری — دوره ۱۴۰۵'), findsOneWidget);
      if (width == 390) await capture(tester, 'numbering-history');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, find.text('تنظیمات شماره‌گذاری'));
      expect(tester.widget<TextField>(numberField('shared')).readOnly, isTrue);
      if (width == 390) await capture(tester, 'numbering-shared-locked');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('numbering with unverified clock does not guess year',
      (tester) async {
    final fixture = RegisterFixture()..numberingYear = null;
    await mount(tester, list(fixture), 390);
    await tester.pumpAndSettle();
    await tap(tester, find.text('دفتر وارده مرکزی'));
    await tap(tester, find.text('تنظیمات شماره‌گذاری'));
    expect(find.textContaining('منطقهٔ زمانی معتبر این دفتر مشخص نیست'), findsOneWidget);
    expect(tester.widget<TextField>(numberField('mark')).enabled, isTrue);
    await tester.enterText(numberField('mark'), 'IN');
    final formScroll = find.descendant(
      of: find.byType(ListView), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(numberField('start'), 200, scrollable: formScroll);
    await tester.enterText(numberField('start'), '۵۸۰');
    await tester.scrollUntilVisible(find.text('پس از تعیین منطقهٔ زمانی معتبر نمایش داده می‌شود.'),
        -200, scrollable: formScroll);
    await tester.pump();
    expect(find.text('پس از تعیین منطقهٔ زمانی معتبر نمایش داده می‌شود.'),
        findsOneWidget);
    final save = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'ذخیره تنظیمات'));
    expect(save.onPressed, isNull);
    await tester.scrollUntilVisible(find.text('ذخیره پیش‌نویس روی دستگاه'),
        -200, scrollable: formScroll);
    await tap(tester, find.text('ذخیره پیش‌نویس روی دستگاه'));
    expect(fixture.deviceDrafts.values.single.start, '۵۸۰');
    await tap(tester, find.text('انصراف'));
    await tap(tester, find.text('تنظیمات شماره‌گذاری'));
    expect(tester.widget<TextField>(numberField('mark')).controller!.text, 'IN');
    await tap(tester, find.text('انصراف'));
    fixture.numberingYear = 1405;
    await tap(tester, find.text('تنظیمات شماره‌گذاری'));
    await tap(tester, find.text('بازخوانی الگوی پیش‌نویس (بدون شماره شروع)'));
    expect(tester.widget<TextField>(numberField('mark')).controller!.text, 'IN');
    await tester.scrollUntilVisible(numberField('start'), 200, scrollable: formScroll);
    expect(tester.widget<TextField>(numberField('start')).controller!.text, '۱');
    expect(fixture.numberingWrites, isEmpty);
    await capture(tester, 'numbering-timezone-required');
  });

  testWidgets('a permitted read-only viewer cannot edit numbering',
      (tester) async {
    final fixture = RegisterFixture()
      ..manage = false
      ..readNumbering = true;
    await mount(tester, list(fixture), 390);
    await tester.pumpAndSettle();
    await tap(tester, find.text('دفتر وارده مرکزی'));
    await tap(tester, find.text('تنظیمات شماره‌گذاری'));
    expect(tester.widget<TextField>(numberField('shared')).enabled, isFalse);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'ذخیره تنظیمات'))
            .onPressed,
        isNull);
    expect(fixture.numberingWrites, isEmpty);
  });

  testWidgets('numbering cancel and duplicate errors preserve symbols',
      (tester) async {
    final fixture = RegisterFixture()
      ..numberingFailure = const ApiException(
        kind: ApiFailureKind.validation,
        code: 'SECRETARIAT_NUMBERING_PATTERN_TAKEN',
        message: 'این الگو در این دوره تداخل دارد.',
      );
    await mount(tester, list(fixture), 390);
    await tester.pumpAndSettle();
    await tap(tester, find.text('دفتر وارده مرکزی'));
    await tap(tester, find.text('تنظیمات شماره‌گذاری'));
    await tester.enterText(numberField('shared'), 'م');
    await tester.enterText(numberField('mark'), 'و۱');
    await tester.pumpAndSettle();
    await tap(tester, find.text('انصراف'));
    expect(find.text('انصراف از تغییرات؟'), findsOneWidget);
    await capture(tester, 'numbering-cancel');
    await tap(tester, find.text('ادامه ویرایش'));
    expect(fixture.numberingWrites, isEmpty);
    await tap(tester, find.text('ذخیره تنظیمات'));
    await tap(tester, find.text('تأیید'));
    expect(find.text('این الگو در این دوره تداخل دارد.'), findsWidgets);
    expect(
        tester.widget<TextField>(numberField('mark')).controller!.text, 'و۱');
    await capture(tester, 'numbering-conflict');
    fixture.numberingFailure = const ApiException(
      kind: ApiFailureKind.validation,
      code: 'SECRETARIAT_NUMBERING_REGISTER_TAKEN',
      message: 'علامت دفتر تکراری است.',
    );
    await tester.enterText(numberField('mark'), 'و۲');
    await tester.pumpAndSettle();
    await tap(tester, find.text('ذخیره تنظیمات'));
    await tap(tester, find.text('تأیید'));
    expect(find.text('علامت دفتر تکراری است.'), findsWidgets);
    await capture(tester, 'numbering-duplicate');
  });

  if (const bool.fromEnvironment('ASOUD_NUMBERING_NATIVE_CAPTURE')) {
    testWidgets('render native numbering history and match backend samples',
        (tester) async {
      final raw = await tester.runAsync(() =>
          File('../runtime-checks/phase54-numbering-http.json').readAsString());
      final artifact = jsonDecode(raw!) as Map;
      final settings = RegisterNumbering.fromMap(artifact['settings'] as Map);
      expect(numberingSamples(settings.year!, settings.values),
          artifact['settings']['samples']);
      final fixture = RegisterFixture()
        ..nativeNumberingHistory =
            RegisterHistory.fromMap(artifact['history'] as Map);
      await mount(tester, list(fixture), 390);
      await tester.pumpAndSettle();
      await tap(tester, find.text('دفتر وارده مرکزی'));
      await tap(tester, find.text('تاریخچه تغییرات'));
      await tap(tester, find.text('شماره‌گذاری'));
      expect(find.textContaining('ایجاد تنظیمات شماره‌گذاری — دوره'),
          findsOneWidget);
      await capture(tester, 'numbering-native-history');
    });
  }

  test('numbering formatter uses minimum width and safe positive integer', () {
    final values =
        (shared: 'م', mark: 'و1', separator: '.', width: 4, start: 9999);
    expect(numberingSamples(1405, values),
        ['1405.م.و1.9999', '1405.م.و1.10000', '1405.م.و1.10001']);
    expect(parseNumberingStart('۵٨۰'), 580);
    for (final bad in ['0', '۰.۵', '-1', '1000000000', '1 2']) {
      expect(parseNumberingStart(bad), isNull);
    }
    expect(canonicalRegisterCode(' كي۱ '), 'کی1');
  });

  testWidgets('edit dirty cancellation and pending save at 430',
      (tester) async {
    final fixture = RegisterFixture();
    await mount(tester, list(fixture), 430);
    await tester.pumpAndSettle();
    await tap(tester, find.text('دفتر وارده مرکزی'));
    await tap(tester, find.text('ویرایش مشخصات'));
    await tester.enterText(field('name'), 'دفتر ثبت امور آزمایشی');
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('انصراف از تغییرات؟'), findsOneWidget);
    await capture(tester, 'edit-cancel');
    await tap(tester, find.text('ادامه ویرایش'));
    expect(fixture.updates, isEmpty);
    final wait = Completer<void>();
    fixture.pendingEdit = wait;
    final action = tester
        .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'ذخیره تغییرات'))
        .onPressed!;
    action();
    action();
    await tester.pump();
    expect(fixture.updates, hasLength(1));
    expect(find.text('در حال ذخیره'), findsOneWidget);
    await capture(tester, 'edit-saving');
    wait.complete();
    await tester.pumpAndSettle();
    expect(find.text('دفتر ثبت امور آزمایشی'), findsOneWidget);
  });

  if (const bool.fromEnvironment('ASOUD_REGISTER_NATIVE_CAPTURE')) {
    testWidgets('render native register history from the isolated HTTP fixture',
        (tester) async {
      final json = await tester.runAsync(() =>
          File('../runtime-checks/phase53-native-register-history.json')
              .readAsString());
      final native = RegisterHistory.fromMap(jsonDecode(json!) as Map);
      final fixture = RegisterFixture()..nativeHistory = native;
      await mount(tester, list(fixture), 390);
      await tester.pumpAndSettle();
      await tap(tester, find.text('دفتر وارده مرکزی'));
      await tap(tester, find.text('تاریخچه تغییرات'));
      expect(find.text('ویرایش مشخصات دفتر'), findsOneWidget);
      expect(find.textContaining('مقدار قبلی: E2E-REG-001'), findsOneWidget);
      await capture(tester, 'history-native');
    });
  }

  testWidgets(
      'loading, network retry, pagination and denied reads have no fake counts',
      (tester) async {
    final fixture = RegisterFixture()..limit = 2;
    final data = await fixture.registers(directory.initialOffice, 'internal-a');
    final pending = Completer<SecretariatRegisterPageData>();
    fixture.pendingRegisters = pending;
    await mount(tester, list(fixture), 390);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('کل دفاتر'), findsNothing);
    fixture.pendingRegisters = null;
    pending.completeError(
        const ApiException(kind: ApiFailureKind.network, message: 'offline'));
    await tester.pumpAndSettle();
    expect(find.text('کل دفاتر'), findsNothing);
    await tap(tester, find.text('تلاش دوباره'));
    expect(find.text('۴ دفتر ثبت'), findsOneWidget);
    expect(data.items.length, 2);
    await tap(tester, find.text('نمایش موارد بیشتر'));
    expect(fixture.registerCalls.last.$6, 2);
    expect(find.text('دفتر وارده قراردادها'), findsOneWidget);
    fixture.readFailure =
        const ApiException(kind: ApiFailureKind.forbidden, message: 'denied');
    await query(tester, 'الف');
    expect(find.text('دسترسی محدود است'), findsOneWidget);
    expect(find.text('کل دفاتر'), findsNothing);
  });

  testWidgets('late response cannot reveal data after office or parent changes',
      (tester) async {
    final fixture = RegisterFixture();
    final stale =
        await fixture.registers(directory.initialOffice, 'internal-a');
    final office = ValueNotifier(directory.initialOffice);
    final parent = ValueNotifier('internal-a');
    addTearDown(office.dispose);
    addTearDown(parent.dispose);
    final pending = Completer<SecretariatRegisterPageData>();
    fixture.pendingRegisters = pending;
    await mount(
        tester,
        ValueListenableBuilder(
            valueListenable: parent,
            builder: (_, id, __) => list(fixture, id: id, office: office)),
        390);
    await tester.pump();
    office.value = directory.otherOffice;
    pending.complete(stale);
    await tester.pumpAndSettle();
    expect(find.textContaining('دفتر جاری تغییر کرده'), findsOneWidget);
    expect(find.text('دفتر وارده مرکزی'), findsNothing);
    fixture.pendingRegisters = null;
    parent.value = 'internal-b';
    await tester.pumpAndSettle();
    office.value = directory.initialOffice;
    await tester.pumpAndSettle();
    expect(find.text('دبیرخانه دوم'), findsWidgets);
    expect(find.text('هنوز دفتر ثبتی ایجاد نشده است'), findsOneWidget);
    expect(find.text('دفتر وارده مرکزی'), findsNothing);
  });
}
