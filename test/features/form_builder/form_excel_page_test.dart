import 'dart:io';
import 'dart:ui' as ui;

import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/form_builder/form_excel_page.dart';
import 'package:asoud_erp/features/form_builder/form_excel_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client implements FrappeApiClient {
  final calls = <String>[];
  bool failPreview = false;
  bool? requestedHrTemplate;
  final schema = const {
    'kind': 'Request',
    'schema_version': 2,
    'module': 'HR',
    'title': 'درخواست نمونه آزمایشی',
    'sections': [
      {
        'id': 'main',
        'title': 'مشخصات درخواست',
        'fields': [
          {'key': 'description', 'label': 'شرح درخواست', 'type': 'LongText'},
        ],
      },
    ],
  };
  final document = const {
    'kind': 'Document',
    'schema_version': 2,
    'module': 'General',
    'title': 'سند عمومی ثبت تحویل',
    'sections': [
      {
        'id': 'delivery',
        'title': 'مشخصات تحویل',
        'fields': [
          {'key': 'description', 'label': 'شرح تحویل', 'type': 'LongText'},
        ],
      },
    ],
  };

  @override
  bool get isAuthenticated => true;

  @override
  Future<dynamic> callAsoudMethod(String method, {Map<String, dynamic>? data}) async {
    expect(data?['company'], 'دفتر آزمایشی');
    final name = method.split('.').last;
    calls.add(name);
    switch (name) {
      case 'preview_workbook':
        expect(data?['content'], 'AQID');
        return {
          'confirmation': failPreview ? null : 'confirmation-demo',
          'errors': failPreview ? [{'sheet': 'Fields', 'row': 8, 'column': 'field_type', 'message': 'نوع فیلد معتبر نیست.'}] : [],
          'forms': failPreview ? [] : [
            {'title': schema['title'], 'schema': schema},
            {'title': document['title'], 'schema': document},
          ],
        };
      case 'commit_workbook':
        expect(data?['confirmation'], 'confirmation-demo');
        expect(data?['content'], 'AQID');
        return {'id': 'test', 'forms': [
          {'name': 'draft-test', 'title': schema['title']},
          {'name': 'draft-document', 'title': document['title']},
        ], 'replayed': false};
      case 'get_catalog':
        return {'items': [{'name': 'existing-request', 'title': 'فرم قابل خروجی', 'draft_version': 1, 'published': true}], 'has_more': false};
      case 'export_workbook':
        expect(data?['selections'], ['existing-request']);
        expect(data?['basis'], 'published');
        return {'filename': 'sample.xlsx', 'content': 'AQID'};
      case 'get_template':
        requestedHrTemplate = data?['include_hr'] == 1;
        return {'filename': 'sample.xlsx', 'content': 'AQID'};
      case 'list_history':
        return {'items': [{'id': 'test', 'created_at': '2026-12-21', 'count': 1}], 'has_more': false};
      default:
        return <String, dynamic>{};
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  const dir = String.fromEnvironment('FORM_EXCEL_CAPTURE_DIR');
  if (dir.isEmpty) return;
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await Directory(dir).create(recursive: true);
      await File('$dir/$name.png').writeAsBytes(bytes.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void main() {
  for (final allowed in [true, false]) {
    testWidgets('HR Excel template shortcut follows designer capability: $allowed', (tester) async {
      final client = _Client();
      await tester.pumpWidget(MaterialApp(home: FormExcelPage(
        canDesignHr: allowed, repository: FormExcelRepository(client, 'دفتر آزمایشی'),
        saveWorkbook: (_, bytes) async => 'saved')));
      await tester.pumpAndSettle();
      final shortcut = find.text('اکسل اسناد منابع انسانی (قرارداد، تمدید و الحاقیه)');
      expect(shortcut, allowed ? findsOneWidget : findsNothing);
      if (allowed) {
        await tester.tap(shortcut);
        await tester.pumpAndSettle();
        expect(client.requestedHrTemplate, true);
        expect(client.calls, ['get_template']);
      }
    });
  }

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('Excel preview and explicit draft confirmation at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final client = _Client();
      final frame = GlobalKey();
      if (width == 390) {
        final font = FontLoader('Vazirmatn')..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'));
        await font.load();
        await (FontLoader('MaterialIcons')
              ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
            .load();
      }
      await tester.pumpWidget(RepaintBoundary(
        key: frame,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AsoudTheme.light,
          home: FormExcelPage(
            repository: FormExcelRepository(client, 'دفتر آزمایشی'),
            pickWorkbook: () async => Uint8List.fromList([1, 2, 3]),
            saveWorkbook: (name, bytes) async => 'test',
          ),
        ),
      ));
      await tester.pumpAndSettle();
      if (width == 390) await _capture(tester, frame, '01-excel-management');
      await tester.tap(find.text('ورود گروهی از اکسل'));
      await tester.pumpAndSettle();
      expect(find.text('درخواست نمونه آزمایشی'), findsOneWidget);
      expect(client.calls, ['preview_workbook']);
      if (width == 390) await _capture(tester, frame, '02-excel-preview');
      await tester.tap(find.text('درخواست نمونه آزمایشی'));
      await tester.pumpAndSettle();
      expect(find.text('پیش‌نمایش فرم'), findsOneWidget);
      expect(find.text('شرح درخواست'), findsOneWidget);
      if (width == 390) await _capture(tester, frame, '03-existing-form-renderer');
      await tester.tap(find.byTooltip('بازگشت'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('سند عمومی ثبت تحویل'));
      await tester.pumpAndSettle();
      expect(find.text('شرح تحویل'), findsOneWidget);
      if (width == 390) await _capture(tester, frame, '04-general-document-renderer');
      await tester.tap(find.byTooltip('بازگشت'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('بررسی و ایجاد پیش‌نویس‌ها'));
      await tester.pumpAndSettle();
      expect(client.calls, ['preview_workbook']);
      await tester.tap(find.text('ایجاد پیش‌نویس‌ها'));
      await tester.pumpAndSettle();
      expect(client.calls, ['preview_workbook', 'commit_workbook']);
      expect(find.textContaining('پیش‌نویس ایجاد شد'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('invalid row is shown and cannot be committed', (tester) async {
    final client = _Client()..failPreview = true;
    await tester.pumpWidget(MaterialApp(home: FormExcelPage(
      repository: FormExcelRepository(client, 'دفتر آزمایشی'),
      pickWorkbook: () async => Uint8List.fromList([1, 2, 3]),
    )));
    await tester.tap(find.text('ورود گروهی از اکسل'));
    await tester.pumpAndSettle();
    expect(find.text('نوع فیلد معتبر نیست.'), findsOneWidget);
    expect(find.textContaining('ردیف ۸'), findsOneWidget);
    expect(find.text('بررسی و ایجاد پیش‌نویس‌ها'), findsNothing);
    expect(client.calls, ['preview_workbook']);
  });

  testWidgets('template download, published export and operation history',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = _Client();
    final saved = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: FormExcelPage(
        repository: FormExcelRepository(client, 'دفتر آزمایشی'),
        saveWorkbook: (name, bytes) async {
          expect(bytes, [1, 2, 3]);
          saved.add(name);
          return name;
        },
      ),
    ));
    await tester.tap(find.text('دریافت قالب اکسل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('خروجی فرم‌های موجود'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('منتشرشده'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فرم قابل خروجی'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('دریافت خروجی اکسل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سوابق عملیات'));
    await tester.pumpAndSettle();
    expect(find.text('۱ پیش‌نویس ایجاد شد'), findsOneWidget);
    expect(client.calls, ['get_template', 'get_catalog', 'export_workbook', 'list_history']);
    expect(saved, ['sample.xlsx', 'sample.xlsx']);
  });
}
