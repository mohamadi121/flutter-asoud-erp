import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/calendar/calendar_page.dart';
import 'package:asoud_erp/features/calendar/calendar_repository.dart';
import 'package:asoud_erp/features/calendar/official_holiday_import.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements CalendarRepository {}

void main() {
  for (final width in [320.0, 390.0, 430.0, 1200.0]) {
    testWidgets('reviewed import stays scrollable in RTL at $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(theme: AsoudTheme.light,
        builder: (context, child) => Directionality(textDirection: TextDirection.rtl,
          child: MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.3)), child: child!)),
        home: Scaffold(body: OfficialHolidayImport(repository: _Repository()))));
      await tester.pumpAndSettle();
      expect(find.text('ورود تعطیلات رسمی تأییدشده'), findsOneWidget);
      expect(find.byType(SingleChildScrollView), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('server reminder setting is separate from device delivery at $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(theme: AsoudTheme.light,
        builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
        home: Scaffold(body: SingleChildScrollView(child: CalendarEntryEditor(
          date: DateTime.now(), kind: 'Reminder', busy: false, deviceNotifications: false,
          row: const {'title': 'یادآور', 'server_reminder_minutes': 15},
          onSave: (_) async {}, onCancel: () {},
        )))));
      await tester.pumpAndSettle();
      expect(find.text('یادآوری در سامانه پس از همگام‌سازی'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
