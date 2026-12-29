import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/form_builder/form_editor/editor_field_sheet.dart';
import 'package:asoud_erp/features/form_builder/form_editor/editor_widgets.dart';
import 'package:asoud_erp/features/form_builder/form_repository.dart';

Widget _wrapTestWidget(Widget child,
    {double width = 360, double height = 800}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AsoudTheme.light,
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: MediaQuery(
        data: MediaQueryData(size: Size(width, height)),
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  for (final (width, existing) in [(320.0, false), (390.0, true), (430.0, false)]) {
    testWidgets('field save preserves pending template text at $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      FormMap? result;
      await tester.pumpWidget(_wrapTestWidget(Builder(builder: (context) =>
          TextButton(
            onPressed: () async {
              result = await editSchemaField(context,
                {'kind': 'Document', 'sections': [
                  {'id': 'main', 'fields': [
                    {'key': 'subject', 'label': 'موضوع', 'type': 'Text'},
                  ]},
                ]},
                {'key': 'summary', 'type': existing ? 'Display' : 'Text', 'label': 'خلاصه',
                  if (existing) ...{'template_body': 'متن قبلی', 'readonly': true}},
              );
            },
            child: const Text('باز کردن'),
          )), width: width, height: 900));
      await tester.tap(find.text('باز کردن'));
      await tester.pumpAndSettle();
      if (!existing) {
        final chip = find.widgetWithText(ChoiceChip, 'متن قالبی');
        await tester.ensureVisible(chip);
        await tester.tap(chip);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text('ویرایش'));
      await tester.tap(find.text('ویرایش'));
      await tester.pumpAndSettle();
      final body = find.byWidgetPredicate((w) =>
          w is TextField && w.decoration?.labelText == 'متن قالبی');
      await tester.ensureVisible(body);
      await tester.enterText(body, 'متن تازه: {{form.subject}}');
      await tester.tap(find.widgetWithText(FilledButton, 'ذخیره تغییرات').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(result?['template_body'], 'متن تازه: {{form.subject}}');
    });
  }

  for (final kind in ['Request', 'Document']) {
    testWidgets('$kind can add a read-only template from the shared field library',
        (tester) async {
      FormMap? result;
      await tester.pumpWidget(_wrapTestWidget(Builder(builder: (context) =>
          TextButton(
            onPressed: () async {
              result = await editSchemaField(context,
                  {'kind': kind, 'sections': <FormMap>[]},
                  {'key': 'summary', 'type': 'Text', 'label': 'خلاصه'});
            },
            child: const Text('باز کردن'),
          ))));
      await tester.tap(find.text('باز کردن'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'متن قالبی'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'متن قالبی'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('ویرایش'));
      await tester.tap(find.text('ویرایش'));
      await tester.pumpAndSettle();
      final body = find.byWidgetPredicate((w) =>
          w is TextField && w.decoration?.labelText == 'متن قالبی');
      await tester.ensureVisible(body);
      await tester.enterText(body, 'متن نمونه');
      final save = find.text('ذخیره تغییرات');
      await tester.ensureVisible(save.first);
      await tester.tap(save.first);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(result?['type'], 'Display');
      expect(result?['readonly'], isTrue);
      expect(result?['template_body'], 'متن نمونه');
    });
  }

  for (final type in ['Formula', 'Table']) {
    testWidgets(
        '$type base confirmation keeps the sheet open for advanced configuration',
        (tester) async {
      FormMap? result;
      await tester.pumpWidget(_wrapTestWidget(Builder(
          builder: (context) => TextButton(
                onPressed: () async {
                  result = await editSchemaField(
                      context,
                      {'sections': <FormMap>[]},
                      {'key': 'sample', 'type': type, 'label': 'نمونه'});
                },
                child: const Text('باز کردن'),
              ))));
      await tester.tap(find.text('باز کردن'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ذخیره تغییرات'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(find.text('پیشرفته'), findsWidgets);
      expect(find.text('ذخیره تغییرات'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('basic field cards count and labels', (tester) async {
    expect(basicFieldCards.length, 14);
    expect(basicFieldCards[0].label, 'متن کوتاه');
    expect(basicFieldCards[1].label, 'متن بلند');
    expect(basicFieldCards[2].label, 'عدد صحیح');
    expect(basicFieldCards[3].label, 'مبلغ');
    expect(basicFieldCards[4].label, 'تاریخ');
    expect(basicFieldCards[5].label, 'ساعت');
    expect(basicFieldCards[6].label, 'فهرست انتخابی');
    expect(basicFieldCards[7].label, 'چک‌لیست');
    expect(basicFieldCards[8].label, 'فیلد محاسباتی');
    expect(basicFieldCards[7].typeKey, 'MultiSelect');
    expect(basicFieldCards[9].label, 'چک‌باکس');
    expect(basicFieldCards[9].typeKey, 'Checkbox');
    expect(basicFieldCards[10].label, 'عدد اعشاری');
    expect(basicFieldCards[11].label, 'جدول تکرارشونده');
    expect(basicFieldCards[12].label, 'پیوست فایل');
    expect(basicFieldCards[13].label, 'برنامه شیفت');
  });

  testWidgets('FieldTypeGrid renders in 360 and 320 px without overflow',
      (tester) async {
    for (final width in [360.0, 320.0]) {
      String selected = 'Text';
      await tester.pumpWidget(_wrapTestWidget(
        StatefulBuilder(
          builder: (context, setState) => FieldTypeGrid(
            selectedType: selected,
            onSelectType: (t) => setState(() => selected = t),
          ),
        ),
        width: width,
      ));
      await tester.pumpAndSettle();

      expect(find.text('متن کوتاه'), findsOneWidget);
      expect(find.text('جدول تکرارشونده'), findsOneWidget);
      expect(find.text('پیوست فایل'), findsOneWidget);

      // Select table card
      await tester.tap(find.text('جدول تکرارشونده'));
      await tester.pumpAndSettle();
      expect(selected, 'Table');
    }
  });

  testWidgets('LiveClockTimePicker confirms selected time', (tester) async {
    String? confirmed;
    var cancelled = false;

    await tester.pumpWidget(_wrapTestWidget(
      LiveClockTimePicker(
        initialTime: '14:30',
        minuteStep: 15,
        onConfirm: (t) => confirmed = t,
        onCancel: () => cancelled = true,
      ),
      width: 360,
    ));
    await tester.pumpAndSettle();

    expect(find.text('ساعت'), findsOneWidget);
    expect(find.text('دقیقه'), findsOneWidget);
    expect(find.text('تأیید'), findsOneWidget);
    expect(find.text('انصراف'), findsOneWidget);

    await tester.tap(find.text('تأیید'));
    await tester.pumpAndSettle();

    expect(confirmed, '14:30');
    expect(cancelled, false);
  });

  testWidgets('SmartLinkPicker dropdown expands and selects items',
      (tester) async {
    FormMap? selected;

    await tester.pumpWidget(_wrapTestWidget(
      SmartLinkPickerDropdown(
        source: 'Employee',
        selectedId: null,
        selectedLabel: null,
        onSelected: (item) => selected = item,
      ),
      width: 360,
    ));
    await tester.pumpAndSettle();

    expect(find.text('انتخاب از اطلاعات مجاز...'), findsOneWidget);

    // Tap to open
    await tester.tap(find.text('انتخاب از اطلاعات مجاز...'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    // Wait for mock results
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('علی محمدی (مدیر مالی - ۱۰۱)'), findsOneWidget);

    await tester.tap(find.text('علی محمدی (مدیر مالی - ۱۰۱)'));
    await tester.pumpAndSettle();

    expect(selected?['name'], 'EMP-001');
  });

  testWidgets(
      'SheetBottomButtons renders buttons with correct labels and styles',
      (tester) async {
    var primaryPressed = false;
    var previewPressed = false;
    var cancelPressed = false;

    await tester.pumpWidget(_wrapTestWidget(
      SheetBottomButtons(
        isEditing: false,
        isPreviewing: false,
        onPrimary: () => primaryPressed = true,
        onPreviewToggle: () => previewPressed = true,
        onCancel: () => cancelPressed = true,
      ),
      width: 360,
    ));
    await tester.pumpAndSettle();

    expect(find.text('تأیید و افزودن'), findsOneWidget);
    expect(find.text('پیش‌نمایش'), findsOneWidget);
    expect(find.text('انصراف'), findsOneWidget);

    await tester.ensureVisible(find.text('تأیید و افزودن'));
    await tester.tap(find.text('تأیید و افزودن'));
    await tester.tap(find.text('پیش‌نمایش'));
    await tester.tap(find.text('انصراف'));

    expect(primaryPressed, true);
    expect(previewPressed, true);
    expect(cancelPressed, true);
  });

  testWidgets('SheetBottomButtons in edit mode shows ذخیره تغییرات',
      (tester) async {
    await tester.pumpWidget(_wrapTestWidget(
      SheetBottomButtons(
        isEditing: true,
        isPreviewing: true,
        onPrimary: () {},
        onPreviewToggle: () {},
        onCancel: () {},
      ),
      width: 320,
    ));
    await tester.pumpAndSettle();

    expect(find.text('ذخیره تغییرات'), findsOneWidget);
    expect(find.text('بازگشت به تنظیمات'), findsOneWidget);
  });

  testWidgets('editSchemaField opens sheet, edits title, validates and saves',
      (tester) async {
    FormMap? result;
    final schema = blankSchema('Request');

    await tester.pumpWidget(_wrapTestWidget(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            result = await editSchemaField(
              context,
              schema,
              {'key': 'f_1', 'label': '', 'type': 'Text'},
            );
          },
          child: const Text('Open'),
        ),
      ),
      width: 360,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('افزودن فیلد'), findsOneWidget);
    expect(find.text('کتابخانه فیلدها'), findsOneWidget);

    // Tap save without label -> error
    await tester.tap(find.text('تأیید و افزودن'));
    await tester.pumpAndSettle();
    expect(find.text('عنوان فیلد الزامی است'), findsOneWidget);

    // Enter label
    await tester.enterText(
        find.byType(TextFormField).first, 'نام درخواست‌کننده');
    await tester.pumpAndSettle();

    // Tap save
    await tester.tap(find.text('تأیید و افزودن'));
    await tester.pumpAndSettle();

    expect(result != null, true);
    expect(result!['label'], 'نام درخواست‌کننده');
    expect(result!['type'], 'Text');
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('sensitive field switch is saved at $width', (tester) async {
      FormMap? result;
      final schema = blankSchema('Request');
      await tester.pumpWidget(_wrapTestWidget(
        Builder(builder: (context) => ElevatedButton(
          onPressed: () async => result = await editSchemaField(context, schema,
              {'key': 'secret', 'label': 'شرح', 'type': 'Text'}),
          child: const Text('Open'),
        )), width: width));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('پیشرفته'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('اطلاعات حساس'), 180,
          scrollable: find.byType(Scrollable).last);
      await tester.tap(find.text('اطلاعات حساس'));
      await tester.tap(find.text('ذخیره تغییرات'));
      await tester.pumpAndSettle();
      expect(result?['sensitive'], isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('FieldSheetPreview renders table and file attachments', (tester) async {
    for (final width in [360.0, 320.0]) {
      await tester.pumpWidget(_wrapTestWidget(
        SingleChildScrollView(
          child: Column(
            children: [
              FieldSheetPreview(
                field: {
                  'key': 'f_tbl',
                  'label': 'اقلام درخواست',
                  'type': 'Table',
                  'orientation': 'horizontal',
                  'columns': [
                    {'key': 'c_1', 'label': 'کد کالا'},
                    {'key': 'c_2', 'label': 'تعداد'},
                  ],
                },
              ),
              FieldSheetPreview(
                field: {
                  'key': 'f_file',
                  'label': 'فایل پیوست',
                  'type': 'File',
                  'required': true,
                },
              ),
            ],
          ),
        ),
        width: width,
      ));
      await tester.pumpAndSettle();

      expect(find.text('اقلام درخواست'), findsOneWidget);
      expect(find.text('فایل پیوست'), findsOneWidget);
      expect(find.text('جهت جدول: افقی (افزودن ردیف)'), findsOneWidget);
      expect(find.text('کد کالا'), findsOneWidget);
      expect(find.text('برای پیوست فایل ضربه بزنید یا فایل را بکشید'),
          findsOneWidget);
    }
  });

  testWidgets(
      'table properties exclude nested tables and keep system text as text',
      (tester) async {
    FormMap? result;
    final schema = blankSchema('Request');
    await tester.pumpWidget(_wrapTestWidget(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            result = await editSchemaField(
              context,
              schema,
              {
                'key': 'c_item',
                'label': 'کالا',
                'type': 'Text',
                'source_mode': 'asoud',
                'source': 'Item',
              },
              column: true,
            );
          },
          child: const Text('Open column'),
        ),
      ),
      width: 320,
    ));
    await tester.tap(find.text('Open column'));
    await tester.pumpAndSettle();

    expect(find.text('جدول تکرارشونده'), findsNothing);
    expect(find.text('انتخاب از سیستم آسود'), findsOneWidget);

    await tester.tap(find.text('ذخیره تغییرات مشخصه'));
    await tester.pumpAndSettle();
    expect(result?['type'], 'Text');
    expect(result?['source'], 'Item');
  });

  testWidgets('changing a column card clears incompatible settings',
      (tester) async {
    FormMap? result;
    await tester.pumpWidget(_wrapTestWidget(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            result = await editSchemaField(
              context,
              blankSchema('Request'),
              {
                'key': 'c_item',
                'label': 'کالا',
                'type': 'Text',
                'source_mode': 'asoud',
                'source': 'Item',
                'max_length': 24,
              },
              column: true,
            );
          },
          child: const Text('Open type switch'),
        ),
      ),
    ));
    await tester.tap(find.text('Open type switch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مبلغ'));
    await tester.pumpAndSettle();

    expect(find.text('حداقل مبلغ'), findsOneWidget);
    expect(find.text('انتخاب از سیستم آسود'), findsNothing);
    await tester.tap(find.text('ذخیره تغییرات مشخصه'));
    await tester.pumpAndSettle();

    expect(result?['type'], 'Money');
    expect(result!.containsKey('source'), false);
    expect(result!.containsKey('max_length'), false);
  });

  testWidgets('each column type opens its dedicated settings at mobile widths',
      (tester) async {
    const settings = {
      'متن کوتاه': 'روش تأمین مقدار فیلد',
      'متن بلند': 'تعداد سطر اولیه',
      'عدد صحیح': 'حداقل مقدار',
      'مبلغ': 'حداقل مبلغ',
      'تاریخ': 'نوع تقویم',
      'ساعت': 'فاصله دقیقه',
      'فهرست انتخابی': 'گزینه‌ها (هر خط یک گزینه)',
      'چک‌لیست': 'حداقل تعداد انتخاب',
      'فیلد محاسباتی': 'نوع خروجی',
      'پیوست فایل': 'پیوست‌کردن حداقل یک فایل الزامی باشد',
    };
    for (final width in [360.0, 320.0]) {
      for (final entry in settings.entries) {
        await tester.pumpWidget(_wrapTestWidget(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => editSchemaField(
                  context,
                  blankSchema('Request'),
                  {
                    'key': 'c_type',
                    'label': 'مشخصه',
                    'type': 'Text',
                  },
                  column: true),
              child: const Text('باز کردن ستون'),
            ),
          ),
          width: width,
        ));
        await tester.tap(find.text('باز کردن ستون'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(entry.key));
        await tester.tap(find.text(entry.key));
        await tester.pumpAndSettle();
        expect(find.text(entry.value), findsOneWidget,
            reason: '${entry.key} در عرض $width');
        await tester.tap(find.byIcon(Icons.close).first);
        await tester.pumpAndSettle();
        if (find.text('تأیید').evaluate().isNotEmpty) {
          await tester.tap(find.text('تأیید'));
          await tester.pumpAndSettle();
        }
      }
    }
  });

  testWidgets('two table definitions keep their own column structures',
      (tester) async {
    final first = {
      'key': 'first',
      'type': 'Table',
      'columns': [
        {'key': 'first_name', 'label': 'نام کالا', 'type': 'Text'},
      ],
    };
    final second = {
      'key': 'second',
      'type': 'Table',
      'columns': [
        {'key': 'second_count', 'label': 'تعداد', 'type': 'Integer'},
      ],
    };
    expect(formMaps(first['columns']).single['key'], 'first_name');
    expect(formMaps(second['columns']).single['key'], 'second_count');
    (first['columns'] as List)
        .add({'key': 'first_price', 'label': 'مبلغ', 'type': 'Money'});
    expect(formMaps(first['columns']).map((column) => column['key']),
        ['first_name', 'first_price']);
    expect(formMaps(second['columns']).map((column) => column['key']),
        ['second_count']);
  });

  testWidgets('table column deletion asks before removing a safe column',
      (tester) async {
    await tester.pumpWidget(_wrapTestWidget(
      Builder(
          builder: (context) => ElevatedButton(
                onPressed: () =>
                    editSchemaField(context, blankSchema('Request'), {
                  'key': 'items',
                  'label': 'اقلام',
                  'type': 'Table',
                  'columns': [
                    {'key': 'item', 'label': 'کالا', 'type': 'Text'},
                  ],
                }),
                child: const Text('باز کردن جدول'),
              )),
    ));
    await tester.tap(find.text('باز کردن جدول'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('پیشرفته'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('حذف مشخصه'));
    await tester.tap(find.byTooltip('حذف مشخصه'));
    await tester.pumpAndSettle();
    expect(find.text('مشخصه حذف شود؟'), findsOneWidget);
    await tester.tap(find.text('تأیید'));
    await tester.pumpAndSettle();
    expect(find.text('کالا'), findsNothing);
  });
}
