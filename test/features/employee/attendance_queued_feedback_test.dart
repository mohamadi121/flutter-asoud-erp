import '../../helpers/authorized_test_client.dart';
import 'package:asoud_erp/features/employee/data/self_service_repository.dart';
import 'package:asoud_erp/features/employee/presentation/pages/my_attendance_page.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements SelfServiceRepository {}

class _CaptureClient extends Fake implements FrappeApiClient {
  Map<String, dynamic>? sent;
  @override
  Stream<bool> get authenticationChanges => idleTestAuthenticationChanges();
  @override
  Future<FrappeUserContext> getCurrentUser() async =>
      const FrappeUserContext(userId: 'staff@example.com', fullName: 'Staff', roles: [], company: 'Tabaan');

  @override
  bool get isAuthenticated => true;

  @override
  Future<dynamic> callAsoudMethod(String method,
      {Map<String, dynamic>? data}) async {
    if (method == 'asoud_erp.api.v1.personnel_file.get_my_home') {
      return {'company': 'Tabaan', 'daily_links': {'attendance': true, 'attendance_create': true}};
    }
    expect(method, FrappeClient.employeeCheckinMethod);
    sent = data;
    return {'status': 'accepted'};
  }
}

void main() {
  late _Repository repository;

  setUpAll(() => registerFallbackValue(DateTime(2026, 9, 25)));

  setUp(() {
    repository = _Repository();
    when(() => repository.client).thenReturn(_CaptureClient());
    when(() => repository.isLocal).thenReturn(false);
    when(() => repository.attendance(any(), any())).thenAnswer((_) async => []);
    when(() => repository.checkins()).thenAnswer((_) async => []);
    when(() => repository.pendingCheckins()).thenAnswer((_) async => []);
    when(() => repository.checkinReviews()).thenAnswer((_) async => []);
  });

  test('preserves the original timestamp and request key for retry', () async {
    final client = _CaptureClient();
    final repository = SelfServiceRepository(client);
    final local = DateTime.parse('2026-09-25T10:00:00+03:30');
    final result = await repository.checkin('OUT',
        occurredAt: local, requestId: '6884d3e2-46c8-4f4a-a238-66050d253b26');
    expect(result, CheckinResult.accepted);
    expect(client.sent, {
      'log_type': 'OUT',
      'occurred_at': '2026-09-25T06:30:00.000Z',
      'request_id': '6884d3e2-46c8-4f4a-a238-66050d253b26',
    });
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MyAttendancePage(
          repository: repository,
          today: DateTime(2026, 9, 25, 8),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('queued check-in shows the queued message and a pending entry',
      (tester) async {
    when(() => repository.checkin('IN',
        occurredAt: any(named: 'occurredAt'), requestId: any(named: 'requestId')))
        .thenAnswer((invocation) async {
          when(() => repository.pendingCheckins()).thenAnswer((_) async => [{
            'request_id': invocation.namedArguments[#requestId], 'log_type': 'IN',
            'time': (invocation.namedArguments[#occurredAt] as DateTime).toIso8601String(),
            'pending': true,
          }]);
          return CheckinResult.queued;
        });
    await pump(tester);

    await tester.tap(find.text('ثبت ورود'));
    await tester.pumpAndSettle();

    expect(find.text('ذخیره شد؛ پس از اتصال ارسال می‌شود'), findsOneWidget);
    expect(find.text('ثبت شد'), findsNothing);
    // The pending entry is visible in today's list.
    expect(find.text('در انتظار ارسال'), findsOneWidget);
  });

  testWidgets('self attendance requests the Jalali month and keeps a failed read visible', (tester) async {
    when(() => repository.attendance(any(), any())).thenThrow(StateError('network failed'));
    await pump(tester);
    verify(() => repository.attendance('2026-09-23', '2026-09-25')).called(1);
    final retry = find.ancestor(
      of: find.textContaining(RegExp('کارکرد ماهانه:.*تلاش دوباره')),
      matching: find.byWidgetPredicate((widget) => widget is TextButton),
    );
    expect(retry, findsOneWidget);
    expect(find.text('حضوری ثبت نشده'), findsNothing);
    expect(find.text('ثبت ورود'), findsOneWidget);
    // The attendance failure must not mark the independent check-in read as failed.
    expect(find.text('دریافت آخرین تردد انجام نشد.'), findsNothing);
    expect(find.text('امروز ورودی ثبت نشده است.'), findsOneWidget);
    when(() => repository.attendance(any(), any())).thenAnswer((_) async => []);
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    verify(() => repository.attendance('2026-09-23', '2026-09-25')).called(1);
    expect(retry, findsNothing);
  });

  testWidgets('server day controls the personal month across a timezone boundary', (tester) async {
    DateTime? serverDay;
    when(() => repository.attendanceToday).thenAnswer((_) => serverDay);
    when(() => repository.attendance(any(), any())).thenAnswer((_) async {
      serverDay = DateTime(2026, 9, 23);
      return [];
    });
    await tester.pumpWidget(MaterialApp(home: MyAttendancePage(repository: repository)));
    await tester.pumpAndSettle();
    verify(() => repository.attendance('2026-09-23', '2026-09-23')).called(1);
  });

  testWidgets('accepted check-in still says ثبت شد', (tester) async {
    when(() => repository.checkin('IN',
        occurredAt: any(named: 'occurredAt'), requestId: any(named: 'requestId')))
        .thenAnswer((_) async => CheckinResult.accepted);
    await pump(tester);

    await tester.tap(find.text('ثبت ورود'));
    await tester.pumpAndSettle();

    expect(find.text('ورود ثبت شد.'), findsOneWidget);
    expect(find.text('ذخیره شد؛ پس از اتصال ارسال می‌شود'), findsNothing);
    expect(find.text('در انتظار ارسال'), findsNothing);
  });

  testWidgets('a submitted review remains visibly separate from confirmed attendance',
      (tester) async {
    when(() => repository.checkin('IN',
        occurredAt: any(named: 'occurredAt'), requestId: any(named: 'requestId')))
        .thenAnswer((_) async => CheckinResult.pendingReview);
    await pump(tester);
    when(() => repository.checkinReviews()).thenAnswer((_) async => [
      {'request_id': 'reviewed', 'status': 'pending_review',
        'log_type': 'IN', 'time': '2026-09-25 08:00:00'},
    ]);

    await tester.tap(find.text('ثبت ورود'));
    await tester.pumpAndSettle();
    expect(find.text('ثبت برای بررسی منابع انسانی ارسال شد.'), findsOneWidget);
    expect(find.text('در انتظار بررسی منابع انسانی'), findsOneWidget);
    expect(find.text('ورود ثبت شد.'), findsNothing);
  });
}
