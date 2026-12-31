import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:asoud_erp/features/roles/presentation/access_profiles_page.dart';

Future<void> capture(
    WidgetTester tester, GlobalKey boundary, String file) async {
  await tester.runAsync(() async {
    final render =
        boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final frame = await render.toImage();
    try {
      final bytes = await frame.toByteData(format: ui.ImageByteFormat.png);
      await File('../runtime-checks/$file.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      frame.dispose();
    }
  });
}

void main() {
  const letter = 'ASOUD Internal Communication';
  const read = 'secretariat.registration.read';
  const view = 'secretariat.correspondence.read';
  const attachment = 'secretariat.attachments.read';
  const download = 'secretariat.attachments.download';
  const native = <AccessMap>[
    {'module': 'دبیرخانه', 'doctype': 'ASOUD Secretariat',
      'title': 'مشخصات و تنظیمات دبیرخانه', 'actions': ['read']},
    {'module': 'منابع انسانی', 'doctype': letter,
      'title': 'نامه‌ها و دستورات', 'actions': ['read']},
  ];
  final groups = <AccessMap>[
    {
      'module': 'secretariat', 'key': 'access', 'group': 'access',
      'title': 'دسترسی به مکاتبات',
      'permissions': [
        for (final (name, title, dependencies) in [
          (read, 'مشاهده اطلاعات ثبتی', <String>[]),
          (view, 'مشاهده محتوای مکاتبات', [read]),
          (attachment, 'مشاهده پیوست‌ها', [read, view]),
          (download, 'دریافت پیوست‌ها', [read, view, attachment]),
        ])
          {'action_keys': [name], 'title': title,
            'requires': dependencies, 'requires_grants': {letter: ['read']},
            'grantable': true, 'editable': true, 'operational': true,
            'revocable': true, 'status': 'تابع شرایط نامه'},
      ],
    },
  ];

  test('only designated administrators see the protected site operations', () {
    final catalog = <AccessMap>[
      ...groups, {'key': 'site', 'site_only': true}
    ];
    expect(visibleActionGroups(catalog), groups);
    expect(visibleActionGroups(catalog, siteAdmin: true), catalog);
  });

  test('selecting download requires view, native read and independent attachment rights', () {
    final selected = <String>{};
    final grants = <String, List<String>>{};
    expect(changeActionSelection(download, true, groups, selected, const [], grants), isNotNull);
    expect(selected, isEmpty);
    expect(grants, isEmpty);
    expect(changeActionSelection(download, true, groups, selected, native, grants), isNotNull);
    expect(selected, isEmpty);
    expect(grants, isEmpty);
    grants[letter] = ['read'];
    expect(changeActionSelection(download, true, groups, selected, native, grants), isNull);
    expect(selected, {read, view, attachment, download});
    expect(grants, {letter: ['read']});
    expect(changeActionSelection(attachment, false, groups, selected, native, grants), isNull);
    expect(selected, {read, view});
    expect(grants, {letter: ['read']});
    expect(changeActionSelection(attachment, true, groups, selected, native, grants), isNull);
    expect(changeActionSelection(download, false, groups, selected, native, grants), isNull);
    expect(selected, {read, view, attachment});
  });

  test('form labels identify both the form and the operation in the review', () {
    final labels = actionPermissionLabels([
      for (final title in ['مرخصی', 'مأموریت'])
        {'key': 'form.$title.operations', 'title': '$title — ارسال فرم',
          'permissions': [{'action_keys': ['form.$title.submit'], 'title': '$title · ارسال فرم'}]},
    ]);
    expect(labels.values, unorderedEquals(['مرخصی · ارسال فرم', 'مأموریت · ارسال فرم']));
  });

  test('specialized selection never changes native ticks', () {
    final selected = <String>{};
    final grants = <String, List<String>>{};
    const action = 'secretariat.draft.update';
    final catalog = <AccessMap>[
      {'doctype': letter, 'actions': ['read', 'write']},
    ];
    final groups = <AccessMap>[
      {'permissions': [
        {'action_keys': [action], 'requires': <String>[],
          'requires_grants': {letter: ['write']},
          'grantable': true, 'editable': true},
      ]},
    ];
    expect(changeActionSelection(action, true, groups, selected, catalog, grants), isNotNull);
    expect(grants, isEmpty);
    expect(selected, isEmpty);
    grants[letter] = ['write'];
    expect(changeActionSelection(action, true, groups, selected, catalog, grants), isNull);
    expect(selected, {action});
    expect(grants, {letter: ['write']});
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('one secretariat section with a locked admin matrix at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(
          body: ListView(children: [
            AccessPermissionMatrix(catalog: native, enabled: false,
              grants: const {'ASOUD Secretariat': ['read'], letter: ['read']},
              actionGroups: groups,
              selectedActions: const {read, view, attachment, download},
              onChanged: () => fail('read-only view changed')),
          ]),
        )),
      ));
      expect(find.text('دبیرخانه'), findsOneWidget);
      await tester.tap(find.text('دبیرخانه'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('دسترسی به مکاتبات'));
      await tester.pumpAndSettle();
      // Expand the nested section explicitly: this test checks the locked
      // permission values, independently of the surrounding scroll position.
      ExpansibleController.of(
        tester.element(find.text('دسترسی به مکاتبات')),
      ).expand();
      await tester.pumpAndSettle();
      for (final key in [read, view, attachment, download]) {
        final check = tester.widget<CheckboxListTile>(find.byKey(ValueKey(key)));
        expect(check.value, isTrue);
        expect(check.onChanged, isNull);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('dynamic inactive form grant can be revoked but never newly selected', (tester) async {
    const action = 'form.aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.read';
    final selected = <String>{action};
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, update) => SecretariatPermissionGroups(groups: const [{
        'key': 'form.aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.access',
        'group': 'access', 'title': 'فرم آزمایشی', 'status': 'غیرفعال',
        'permissions': [{
          'title': 'مشاهده فرم', 'action_keys': [action], 'grantable': false,
          'editable': false, 'revocable': true, 'status': 'فرم غیرفعال است.',
        }],
      }], selected: selected, onChanged: (key, enabled) => update(() {
        expect(enabled, isFalse);
        selected.remove(key);
      })),
    ))));
    await tester.tap(find.text('فرم آزمایشی'));
    await tester.pumpAndSettle();
    final checkbox = find.byKey(const ValueKey(action));
    expect(tester.widget<CheckboxListTile>(checkbox).value, isTrue);
    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    expect(selected, isEmpty);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text('فرم غیرفعال است.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  setUpAll(() async {
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  const source = [
    ('management', 'مدیریت دبیرخانه', 'مدیریت اعضا'),
    ('access', 'دسترسی به مکاتبات', 'اطلاعات ثبتی فقط‌خواندنی'),
    ('operations', 'عملیات دبیرخانه', 'ثبت رسمی وارده'),
    ('oversight', 'کنترل و نظارت', 'تعیین تکلیف وظیفه'),
  ];
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('the contract is RTL and never renders a grant at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 810);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(fontFamily: 'Vazirmatn'),
        home: RepaintBoundary(
          key: boundary,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  SecretariatPermissionGroups(groups: [
                    for (final (key, title, item) in source)
                      {
                        'key': key,
                        'title': title,
                        'status': 'قابل واگذاری نیست',
                        'items': [item],
                        if (key != 'management')
                          'permissions': [
                            {
                              'title': item,
                              'grantable': false,
                              'status': 'فقط‌خواندنی',
                            },
                          ],
                      }
                  ]),
                ],
              ),
            ),
          ),
        ),
      ));
      for (final (_, title, item) in source) {
        expect(find.text(item), findsNothing);
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
        expect(find.text(item), findsOneWidget);
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('دسترسی به مکاتبات'));
      await tester.pumpAndSettle();
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('فقط‌خواندنی'), findsOneWidget);
      expect(find.text('۱ عنوان · قابل واگذاری نیست'), findsNWidgets(4));
      expect(tester.takeException(), isNull);
      if (const bool.fromEnvironment('ASOUD_PHASE651_CAPTURE')) {
        await capture(
            tester, boundary, 'phase651-permissions-${width.toInt()}');
      }
    });

    testWidgets('grant and revoke render independently at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 850);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const incoming = 'form.aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.read';
      const outgoing = 'form.aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.submit';
      final selection = <String>{outgoing};
      final boundary = GlobalKey();
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(fontFamily: 'Vazirmatn'),
        home: RepaintBoundary(
          key: boundary,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: StatefulBuilder(builder: (context, setState) {
                return ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    SecretariatPermissionGroups(
                      groups: [
                        for (final (key, title, item) in source)
                          {
                            'key': key,
                            'title': title,
                            'status': 'وضعیت مجوزها',
                            'permissions': [
                              if (key == 'operations')
                                for (final (action, title, editable) in [
                                  (incoming, item, true),
                                  (outgoing, 'ثبت رسمی صادره', true),
                                  (
                                    'form.bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb.read',
                                    'ارجاع مکاتبات',
                                    false
                                  ),
                                ])
                                  {
                                    'title': title,
                                    'action_keys': [action],
                                    'grantable': true,
                                    'editable': editable,
                                    'status': 'تابع شرایط فرم، سند و گردش کار',
                                  }
                              else
                                {'title': item, 'status': 'فقط‌خواندنی'},
                            ],
                          },
                      ],
                      selected: selection,
                      onChanged: (key, enabled) => setState(() {
                        if (enabled) {
                          selection.add(key);
                        } else {
                          selection.remove(key);
                        }
                      }),
                    ),
                  ],
                );
              }),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('عملیات دبیرخانه'));
      await tester.pumpAndSettle();
      final first = find.byKey(const ValueKey(incoming));
      final second = find.byKey(const ValueKey(outgoing));
      expect(tester.widget<CheckboxListTile>(first).value, false);
      expect(tester.widget<CheckboxListTile>(second).value, true);
      expect(
          tester
              .widget<CheckboxListTile>(
                find.byKey(const ValueKey('form.bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb.read')),
              )
              .onChanged,
          isNull);
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(second).value, true);
      await tester.tap(second);
      await tester.pumpAndSettle();
      expect(selection, {incoming});
      expect(tester.takeException(), isNull);
      if (const bool.fromEnvironment('ASOUD_PHASE651B_CAPTURE')) {
        await capture(
            tester, boundary, 'phase651b-permissions-${width.toInt()}');
      }
    });
  }
}
