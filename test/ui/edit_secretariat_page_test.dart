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
import 'secretariat_coverage_page_test.dart' show CoverageFixture;

class Editor extends directory.Fixture implements SecretariatEditRepository {
  String title = 'دبیرخانه مرکزی', version = 'v1';
  SecretariatChoice? contact =
      SecretariatChoice.fromMap({'id': 'person-a', 'title': 'مریم محمدی'});
  bool eligible = true;
  final saved = <(String, String, String?, bool)>[];
  final queries = <String>[];
  Object? saveFailure;
  Completer<void>? pendingSave;

  @override
  Map<String, Object?> row(String office) => {
        ...super.row(office),
        'title': title,
        'primary_contact': contact?.title,
      };

  @override
  Future<SecretariatEditData> editData(String company, String id) async =>
      SecretariatEditData.fromMap({
        ...row(company),
        'can_edit': canEdit,
        'company_name': company,
        'branches': <String>[],
        'modified': version,
        'contact': contact == null
            ? null
            : {
                'id': contact!.id,
                'title': contact!.title,
                'eligible': eligible,
              }
      });

  @override
  Future<SecretariatPeople> editPeople(String company, String id, String search,
      {int start = 0}) async {
    queries.add(search);
    return (
      items: [
        if (search.isEmpty || search == 'علی')
          SecretariatChoice.fromMap({
            'id': 'person-b',
            'title': 'علی رضایی',
            'code': '1234',
            'unit': 'امور مالی',
          }),
      ],
      next: null
    );
  }

  @override
  Future<SecretariatEditData> updateDetails(String company, String id,
      {required String modified,
      required String title,
      required String? contact,
      required bool active}) async {
    saved.add((modified, title, contact, active));
    await pendingSave?.future;
    if (saveFailure != null) throw saveFailure!;
    this.title = title;
    this.active = active;
    if (contact != this.contact?.id) {
      this.contact = contact == null
          ? null
          : SecretariatChoice.fromMap({'id': contact, 'title': 'علی رضایی'});
    }
    version = 'updated';
    return editData(company, id);
  }
}

class _EditorWithCoverage extends Editor implements SecretariatCoverageRepository {
  final _fixture = CoverageFixture();

  @override
  Future<SecretariatCoverageData> coverage(String company, String id) =>
      _fixture.coverage(company, id);

  @override
  Future<Map> coverageHistory(String company, String id) =>
      _fixture.coverageHistory(company, id);

  @override
  Future<SecretariatCoverageData> updateCoverage(String company, String id,
      {required String revision, required bool wholeOffice, required List<String> departments}) =>
    _fixture.updateCoverage(company, id, revision: revision,
        wholeOffice: wholeOffice, departments: departments);
}

void main() {
  const boundaryKey = ValueKey('secretariat-edit-capture');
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

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) =>
      tap(tester, find.byIcon(Icons.chevron_right_rounded));

  Future<void> open(WidgetTester tester, Editor editor, double width,
      {bool filter = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 920);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: AsoudTheme.light,
      builder: (_, child) => RepaintBoundary(
          key: boundaryKey,
          child:
              Directionality(textDirection: TextDirection.rtl, child: child!)),
      home: SecretariatsPage(
          company: directory.initialOffice, repository: editor),
    ));
    await tester.pumpAndSettle();
    if (filter) {
      await tap(tester, find.text('فعال').first);
      await tester.enterText(find.byType(TextField), 'دبیرخانه');
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
    }
    await tap(tester, find.text(editor.title));
    await tap(tester, find.widgetWithText(OutlinedButton, 'ویرایش مشخصات'));
  }

  Future<void> enter(WidgetTester tester, String value) async {
    await tester.enterText(name, value);
    await tester.pumpAndSettle();
  }

  testWidgets('edit opens the existing coverage page for the same secretariat',
      (tester) async {
    final editor = _EditorWithCoverage();
    await open(tester, editor, 320);
    final coverage = find.widgetWithText(OutlinedButton, 'ویرایش حوزه فعالیت');
    await tap(tester, coverage);
    final page = tester.widget<SecretariatCoveragePage>(
        find.byType(SecretariatCoveragePage));
    expect(page.id, 'internal-a');
    expect(page.company, directory.initialOffice);
    await back(tester);
    expect(coverage, findsOneWidget);
    expect(editor.saved, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('prefills, validates, changes contact and refreshes at $width',
        (tester) async {
      final e = Editor()..selected = true;
      await open(tester, e, width);
      expect(find.text('پوشش انتخابی'), findsOneWidget);
      expect(find.text('ویرایش حوزه فعالیت'), findsNothing);
      expect(
          tester.widget<EditableText>(find.byType(EditableText).first).readOnly,
          isTrue);
      expect(
          tester.widget<EditableText>(find.byType(EditableText).last).readOnly,
          isTrue);
      expect(find.text('SEC-۰۲۱'), findsOneWidget);
      expect(find.text('مریم محمدی'), findsOneWidget);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await enter(tester, ' ');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await enter(tester, '  دبیرخانه مرکزی  ');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await enter(tester, '  دبیرخانه جدید  ');
      await tap(tester, find.byType(AppSelectField));
      await tester.enterText(
          find.widgetWithText(TextFormField, 'نام، کد پرسنلی یا واحد'), 'علی');
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      expect(e.queries.last, 'علی');
      await tap(tester, find.text('علی رضایی'));
      await tap(tester, save);
      expect(e.saved.single, ('v1', 'دبیرخانه جدید', 'person-b', true));
      expect(find.text('دبیرخانه جدید'), findsOneWidget);
      expect(find.text('۲ واحد سازمانی'), findsOneWidget);
      await back(tester);
      expect(find.text('دبیرخانه جدید'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'deactivation needs confirmation and keeps active filter after return',
      (tester) async {
    final e = Editor();
    await open(tester, e, 390, filter: true);
    await tap(tester, find.widgetWithText(CheckboxListTile, 'دبیرخانه فعال باشد'));
    await tap(tester, save);
    expect(find.text('غیرفعال‌سازی دبیرخانه'), findsOneWidget);
    await tap(tester, find.text('ادامه ویرایش'));
    expect(e.saved, isEmpty);
    await tap(tester, save);
    await tap(tester, find.text('تأیید تغییر'));
    expect(e.saved.single.$4, false);
    expect(find.text('غیرفعال'), findsOneWidget);
    await back(tester);
    expect(e.listCalls.last,
        (directory.initialOffice, SecretariatStatus.active, 'دبیرخانه'));
    expect(find.text('دبیرخانه مرکزی'), findsNothing);
    expect(find.text('دبیرخانه‌ای یافت نشد.'), findsOneWidget);
  });

  testWidgets('reactivate and clear previous ineligible contact',
      (tester) async {
    final e = Editor()
      ..active = false
      ..eligible = false;
    await open(tester, e, 390);
    expect(find.textContaining('دیگر قابل انتخاب نیست'), findsOneWidget);
    await tap(tester, find.text('بدون تعیین مسئول اصلی'));
    await tap(tester, find.widgetWithText(CheckboxListTile, 'دبیرخانه فعال باشد'));
    await tap(tester, save);
    expect(e.saved.single.$3, isNull);
    expect(e.saved.single.$4, true);
    expect(find.text('تعیین نشده'), findsOneWidget);
  });

  testWidgets('network and conflict keep edits, then rebase after review',
      (tester) async {
    final e = Editor()
      ..pendingSave = Completer<void>()
      ..saveFailure = const ApiException(
          kind: ApiFailureKind.validation,
          message: 'کاربر دیگری تغییر کرده است.',
          code: 'SECRETARIAT_EDIT_CONFLICT');
    await open(tester, e, 390);
    await enter(tester, 'نام تایپ‌شده');
    await tester.tap(save);
    await tester.pump();
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(e.saved, hasLength(1));
    e.pendingSave!.complete();
    await tester.pumpAndSettle();
    expect(find.text('نام تایپ‌شده'), findsOneWidget);
    expect(find.text('کاربر دیگری تغییر کرده است.'), findsOneWidget);
    e.version = 'v2';
    e.title = 'نام در نشست دوم';
    e.active = false;
    await tap(tester, find.text('دریافت نسخهٔ جدید'));
    expect(find.textContaining(e.title), findsOneWidget);
    await tap(tester, find.text('بازبینی تغییرات'));
    expect(find.text('نام تایپ‌شده'), findsOneWidget);
    e.saveFailure =
        const ApiException(kind: ApiFailureKind.network, message: '');
    await tap(tester, save);
    expect(find.textContaining('ارتباط با سرور'), findsOneWidget);
    expect(find.text('نام تایپ‌شده'), findsOneWidget);
    e.saveFailure = null;
    await tap(tester, save);
    expect(e.saved.last, ('v2', 'نام تایپ‌شده', 'person-a', false));
  });

  testWidgets('cancel without writes and prompt for dirty back',
      (tester) async {
    final e = Editor();
    await open(tester, e, 390);
    await enter(tester, 'نام دیگر');
    await back(tester);
    expect(find.text('انصراف از ویرایش؟'), findsOneWidget);
    await tap(tester, find.text('ادامه ویرایش'));
    expect(find.text('نام دیگر'), findsOneWidget);
    await enter(tester, e.title);
    await tap(tester, find.text('انصراف'));
    expect(find.text('جزئیات دبیرخانه'), findsOneWidget);
    expect(e.saved, isEmpty);
  });

  if (const bool.fromEnvironment('ASOUD_SECRETARIAT_CAPTURE')) {
    testWidgets('capture seven edit states', (tester) async {
      await open(tester, Editor(), 390);
      Future<void> capture(String label) async {
        final paint =
            tester.renderObject<RenderRepaintBoundary>(find.byKey(boundaryKey));
        await tester.runAsync(() async {
          final image = await paint.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('../runtime-checks/secretariat-edit-$label.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await capture('initial');
      await tap(tester, find.byType(AppSelectField));
      await capture('contact');
      await tap(tester, find.text('علی رضایی'));
      await enter(tester, 'دبیرخانه به‌روزشده');
      await capture('changed');
      await tap(tester, find.text('انصراف'));
      await capture('cancel');
      await tap(tester, find.text('ادامه ویرایش'));
      await tap(tester, find.widgetWithText(CheckboxListTile, 'دبیرخانه فعال باشد'));
      await tap(tester, save);
      await capture('deactivate');
      await tap(tester, find.text('تأیید تغییر'));
      await capture('saved-details');
      await back(tester);
      await capture('saved-list');
    });
  }
}
