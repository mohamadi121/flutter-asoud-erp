@Tags(['golden'])
library;

import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/hr/data/personnel_introduction_letter_repository.dart';
import 'package:asoud_erp/features/hr/presentation/pages/personnel_introduction_letter_template_builder_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Vazirmatn')
      ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  for (final width in [320, 390, 430]) {
    testWidgets('introduction designer RTL at $width px', (tester) async {
      tester.view.physicalSize = Size(width.toDouble(), 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(RepositoryProvider<PersonnelIntroductionLetterRepository>(
        create: (_) => FakePersonnelIntroductionLetterRepository(),
        child: MaterialApp(
          theme: AsoudTheme.light,
          home: const PersonnelIntroductionLetterTemplateBuilderPage(
            company: 'دفتر آزمایشی',
            canManageTemplate: true,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      const before = bool.fromEnvironment('ASOUD_INTRO_BEFORE');
      await expectLater(
        find.byType(PersonnelIntroductionLetterTemplateBuilderPage),
        matchesGoldenFile(before
            ? '../../../../hr-template-stage2c-artifacts/before_$width.png'
            : 'goldens/introduction_designer_$width.png'),
      );
      if (!before) {
        await tester.tap(find.text('پیش‌نمایش'));
        await tester.pumpAndSettle();
        expect(find.text('پیش‌نمایش قالب ـ فاقد اعتبار نهایی'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(PersonnelIntroductionLetterTemplateBuilderPage),
          matchesGoldenFile('goldens/introduction_preview_$width.png'),
        );
      }
    });
  }
}
