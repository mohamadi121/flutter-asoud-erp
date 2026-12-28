import 'dart:async';

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/hr/presentation/widgets/announcement_detail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements FrappeApiClient {}

void main() {
  const detail = 'asoud_erp.api.v1.personnel_file.get_announcement';
  const read = 'asoud_erp.api.v1.personnel_file.mark_announcement_read';
  late _Client client;
  late StreamController<bool> sessions;

  setUp(() {
    client = _Client();
    sessions = StreamController<bool>.broadcast();
    when(() => client.authenticationChanges).thenAnswer((_) => sessions.stream);
    when(() => client.callAsoudMethod(read, data: any(named: 'data'))).thenAnswer((_) async => {'read': true});
  });
  tearDown(() async { await sessions.close(); });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => TextButton(
      onPressed: () => showAnnouncementDetail(context, client, 'N1'), child: const Text('Open')))));
    await tester.tap(find.text('Open'));
    await tester.pump();
  }

  testWidgets('full detail is displayed only after the authorized read succeeds', (tester) async {
    when(() => client.callAsoudMethod(detail, data: any(named: 'data'))).thenAnswer((_) async =>
      {'name': 'N1', 'title': 'Authorized announcement', 'content': 'Full authorized content'});
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Full authorized content'), findsOneWidget);
    verify(() => client.callAsoudMethod(read, data: {'name': 'N1'})).called(1);
  });

  testWidgets('logout discards a late detail response and does not mark it read', (tester) async {
    final pending = Completer<dynamic>();
    when(() => client.callAsoudMethod(detail, data: any(named: 'data'))).thenAnswer((_) => pending.future);
    await open(tester);
    sessions.add(false);
    await tester.pump();
    pending.complete({'name': 'N1', 'title': 'Old session', 'content': 'Old private content'});
    await tester.pumpAndSettle();
    expect(find.text('Old private content'), findsNothing);
    expect(find.textContaining('نشست تغییر'), findsOneWidget);
    verifyNever(() => client.callAsoudMethod(read, data: any(named: 'data')));
  });

  testWidgets('revoked permission at read time never displays the loaded content', (tester) async {
    when(() => client.callAsoudMethod(detail, data: any(named: 'data'))).thenAnswer((_) async =>
      {'name': 'N1', 'title': 'Private', 'content': 'Revoked content'});
    when(() => client.callAsoudMethod(read, data: any(named: 'data'))).thenThrow(
      const ApiException(kind: ApiFailureKind.forbidden, message: 'دسترسی لغو شده است.'));
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Revoked content'), findsNothing);
    expect(find.text('تلاش دوباره'), findsOneWidget);
  });
}
