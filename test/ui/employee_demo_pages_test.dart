import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/core/utils/jalali_date.dart';
import 'package:asoud_erp/features/employee/data/preview_hr_repository.dart';
import 'package:asoud_erp/features/employee/data/self_service_repository.dart';
import 'package:asoud_erp/features/employee/presentation/pages/employee_home_page.dart';
import 'package:asoud_erp/features/employee/presentation/pages/my_attendance_page.dart';
import 'package:asoud_erp/features/workflows/data/demo/task_notification_demo_data.dart';
import 'package:asoud_erp/features/workflows/domain/entities/workflow_notification.dart';
import 'package:asoud_erp/features/workflows/domain/repositories/workflow_notification_repository.dart';
import 'package:asoud_erp/features/hr/domain/hr_models.dart';
import 'package:asoud_erp/features/hr/domain/hr_repository.dart';
import 'package:asoud_erp/features/hr/presentation/pages/hr_home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Client extends Mock implements FrappeApiClient {}

class _Notifications extends Fake implements WorkflowNotificationRepository {
  @override
  bool get isOfflinePreview => true;

  @override
  Future<List<WorkflowNotification>> getNotifications(
          {bool unreadOnly = false}) async =>
      demoNotifications()
          .where((item) => !unreadOnly || !item.isRead)
          .toList(growable: false);

  @override
  Future<void> markRead(String notification) async {}
}

class _ThrowingHr extends Fake implements HrRepository {
  @override
  Future<HrDashboard> dashboard(String company) => throw UnimplementedError();
  @override
  Future<HrEmployee> myProfile() => throw UnimplementedError();
  @override
  Future<List<HrEmployee>> team({String query = ''}) =>
      throw UnimplementedError();
  @override
  Future<List<Map<String, dynamic>>> organization(String company) =>
      throw UnimplementedError();
  @override
  Future<List<WorkReport>> reports() => throw UnimplementedError();
  @override
  Future<WorkReport> saveReport(WorkReport report) =>
      throw UnimplementedError();
  @override
  Future<List<HrCommunication>> communications({String box = 'inbox'}) =>
      throw UnimplementedError();
  @override
  Future<HrCommunication> sendCommunication(HrCommunication communication) =>
      throw UnimplementedError();
  @override
  Future<List<Map<String, dynamic>>> notifications() =>
      throw UnimplementedError();
}

Widget _app(Widget page, {FrappeApiClient? client, HrRepository? hr}) =>
    RepositoryProvider<FrappeApiClient>.value(
      value: client ?? _Client(),
      child: RepositoryProvider<HrRepository>.value(
        value: hr ?? _ThrowingHr(),
        child: RepositoryProvider<WorkflowNotificationRepository>.value(
          value: _Notifications(),
          child: RepositoryProvider<WorkflowNotificationRepository?>.value(
            value: _Notifications(),
            child: MaterialApp(
                theme: AsoudTheme.light,
                home: Directionality(
                    textDirection: TextDirection.rtl, child: page)),
          ),
        ),
      ),
    );

void main() {
  late _Client client;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = _Client();
    when(() => client.isAuthenticated).thenReturn(false);
    when(() => client.authenticationChanges)
        .thenAnswer((_) => const Stream.empty());
  });

  PreviewHrRepository previewHr() =>
      PreviewHrRepository(_ThrowingHr(), isPreview: () => true);

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('preview employee home greets and announces at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(
        const EmployeeHomePage(company: 'شرکت نمونه آسود', demoPreview: true),
        client: client,
      ));
      await tester.pumpAndSettle();

      expect(find.text('سارا محمدی'), findsOneWidget);
      expect(find.text('کارشناس فروش · فروش'), findsOneWidget);
      await tester.tap(find.byTooltip('اعلان‌ها'));
      await tester.pumpAndSettle();
      expect(find.text('اعلان‌ها'), findsWidgets);
      await tester.dragUntilVisible(
        find.text('تنخواه تیر تأیید شد'),
        find.byType(Scrollable).first,
        const Offset(0, -200),
      );
      expect(find.text('تنخواه تیر تأیید شد'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('preview attendance shows history at $width', (tester) async {
      // A completed month always has enough history for the sample leave day.
      // The current month may contain only one to three days when CI runs.
      final now = DateTime.now();
      final completedMonth = DateTime(now.year, now.month, 0);
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(
        MyAttendancePage(repository: SelfServiceRepository(client), today: completedMonth),
        client: client,
      ));
      await tester.pumpAndSettle();

      expect(find.textContaining('آخرین ثبت: ورود'), findsOneWidget);
      expect(find.text('حاضر'), findsWidgets);
      await tester.dragUntilVisible(
        find.text('مرخصی'),
        find.byType(Scrollable).first,
        const Offset(0, -200),
      );
      expect(find.text('مرخصی'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('preview attendance on month start has no invented leave at $width', (tester) async {
      final first = parseJalaliDate('1405/7/1')!;
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(
        MyAttendancePage(repository: SelfServiceRepository(client), today: first),
        client: client,
      ));
      await tester.pumpAndSettle();

      expect(find.textContaining('آخرین ثبت: ورود'), findsOneWidget);
      expect(find.text(first.weekday == DateTime.friday ? 'غایب' : 'حاضر'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('ثبت‌های اخیر'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('مرخصی'), findsNothing);
      expect(find.text('حضوری ثبت نشده'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('preview work reports show draft and feedback at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(
        const WorkReportsPage(company: 'شرکت نمونه آسود'),
        client: client,
        hr: previewHr(),
      ));
      await tester.pumpAndSettle();

      expect(find.text('150 دقیقه • پیش‌نویس'), findsOneWidget);
      expect(find.text('300 دقیقه • ارسال‌شده'), findsOneWidget);
      expect(find.text('هنوز گزارش کاری ثبت نشده است'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('preview communications list the inbox at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(
        const HrCommunicationsPage(company: 'شرکت نمونه آسود'),
        client: client,
        hr: previewHr(),
      ));
      await tester.pumpAndSettle();

      expect(find.text('جلسه هماهنگی فروش'), findsOneWidget);
      expect(find.text('تحویل اسناد تنخواه'), findsOneWidget);
      expect(find.text('احمد رضایی • زیاد'), findsOneWidget);
      expect(find.text('مکاتبه‌ای برای نمایش وجود ندارد'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('preview HR notifications list five items at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(
        const HrNotificationsPage(company: 'شرکت نمونه آسود'),
        client: client,
        hr: previewHr(),
      ));
      await tester.pumpAndSettle();

      // HR now opens the shared inbox, backed by the same five demo records.
      expect(find.text('خوانده‌نشده: ۵'), findsOneWidget);
      for (final notification in demoNotifications()) {
        await tester.scrollUntilVisible(find.text(notification.title), 150,
            scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
        expect(find.text(notification.title), findsOneWidget);
      }
      expect(find.text('اعلان جدیدی وجود ندارد'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
