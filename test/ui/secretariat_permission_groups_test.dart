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
      const incoming = 'secretariat.registration.incoming';
      const outgoing = 'secretariat.registration.outgoing';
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
                                    'secretariat.correspondence.route',
                                    'ارجاع مکاتبات',
                                    false
                                  ),
                                ])
                                  {
                                    'title': title,
                                    'action_keys': [action],
                                    'grantable': true,
                                    'editable': editable,
                                    'status': 'عملیات هنوز فعال نیست.',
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
                find.byKey(const ValueKey('secretariat.correspondence.route')),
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
