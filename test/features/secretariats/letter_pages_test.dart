import 'dart:async';

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/secretariats/data/letter_repository.dart';
import 'package:asoud_erp/features/secretariats/presentation/letter_pages.dart';
import 'package:asoud_erp/features/secretariats/presentation/letter_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client extends Fake implements FrappeApiClient {
  final changes = StreamController<bool>.broadcast();
  final calls = <Map<String, dynamic>>[];
  Completer<Map<String, dynamic>>? pending;
  Object? failure;
  Map<String, dynamic>? detail;
  bool authenticated = true;
  bool registerOnly = false;
  @override
  bool get isAuthenticated => authenticated;
  @override
  Stream<bool> get authenticationChanges => changes.stream;
  @override
  Future<Map<String, dynamic>> callMethod(String method,
      {Map<String, dynamic>? data}) async {
    calls.add({'method': method, ...?data});
    if (failure case final error?) throw error;
    if (pending case final future?) return future.future;
    return {
      'message': {
        'ok': true,
        'data': detail ?? {
          'company': 'office',
          'total': 31,
          'next_start': data?['start'] == 30 ? null : 30,
          'capabilities': {
            'Incoming': false,
            'Outgoing': false,
            'registration.read': true,
            'correspondence.read': !registerOnly,
          },
          'items': [
            {
              if (!registerOnly) 'id': 'private-id',
              if (!registerOnly) 'subject': 'نامه آزمایشی',
              'state': 'Registered',
              'direction': 'Incoming',
              'official_number': '۱۴۰۵/۱',
              'delivery_status': 'Received',
              if (!registerOnly) 'sender': 'فرستنده'
            }
          ],
        },
        'meta': {'api_version': 'v1'}
      }
    };
  }
}

void main() {
  testWidgets('explicit referenced draft edit uses bounded edit projection', (tester) async {
    final client = _Client()..detail = {
      'company': 'office', 'id': 'draft-id', 'revision': 'one',
      'letter_direction': 'Incoming', 'letter_state': 'Draft',
      'subject': 'پیش‌نویس خودم', 'content': 'متن مجاز',
      'capabilities': {'draft.update': true, 'correspondence.read': true},
    };
    addTearDown(client.changes.close);
    await tester.pumpWidget(MaterialApp(home: LetterDetailPage(
        repository: LetterRepository(client, 'office'), name: 'draft-id', forEdit: true)));
    await tester.pumpAndSettle();
    expect(client.calls.single['for_edit'], 1);
    expect(client.calls.single['name'], 'draft-id');
    expect(find.byType(LetterEditor), findsOneWidget);
    expect(find.text('ثبت قطعی و تخصیص شماره'), findsNothing);
    client.changes.add(false);
    await tester.pumpAndSettle();
    expect(find.byType(LetterEditor), findsNothing);
  });

  testWidgets('denied referenced edit does not display editor or query a list', (tester) async {
    final client = _Client()..failure = const ApiException(
        kind: ApiFailureKind.forbidden, message: 'دسترسی ندارید.');
    addTearDown(client.changes.close);
    await tester.pumpWidget(MaterialApp(home: LetterDetailPage(
        repository: LetterRepository(client, 'office'), name: 'foreign-id', forEdit: true)));
    await tester.pumpAndSettle();
    expect(client.calls.single['for_edit'], 1);
    expect(find.byType(LetterEditor), findsNothing);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
        'letter page preserves server paging and clears scope at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final client = _Client();
      addTearDown(client.changes.close);
      await tester.pumpWidget(MaterialApp(
          home: LetterListPage(
              repository: LetterRepository(client, 'office'),
              title: 'مکاتبات')));
      await tester.pumpAndSettle();
      expect(find.text('نامه آزمایشی'), findsOneWidget);
      expect(find.text('نامه وارده جدید'), findsNothing);
      await tester.ensureVisible(find.text('بیشتر'));
      await tester.tap(find.text('بیشتر'));
      await tester.pumpAndSettle();
      expect(client.calls.last['start'], 30);
      client.changes.add(false);
      await tester.pumpAndSettle();
      expect(find.text('نامه آزمایشی'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('registration metadata cannot open correspondence', (tester) async {
    final client = _Client()..registerOnly = true;
    addTearDown(client.changes.close);
    await tester.pumpWidget(MaterialApp(
        home: LetterListPage(
            repository: LetterRepository(client, 'office'), title: 'مکاتبات')));
    await tester.pumpAndSettle();
    expect(find.text('نامه وارده'), findsOneWidget);
    expect(find.textContaining('۱۴۰۵/۱'), findsOneWidget);
    expect(find.text('نامه آزمایشی'), findsNothing);
    expect(tester.widget<ListTile>(find.byType(ListTile).last).onTap, isNull);
  });

  test('repository rejects a late response after sign-out', () async {
    final client = _Client()..pending = Completer<Map<String, dynamic>>();
    addTearDown(client.changes.close);
    final future = LetterRepository(client, 'office').call('list_letters');
    final assertion = expectLater(future, throwsA(isA<ApiException>()));
    client.authenticated = false;
    client.pending!.complete({
      'message': {
        'ok': true,
        'data': {'company': 'office'}
      }
    });
    await assertion;
  });

  testWidgets('denied letters are an error, never a successful empty list',
      (tester) async {
    final client = _Client()
      ..failure = const ApiException(
          kind: ApiFailureKind.forbidden, message: 'دسترسی ندارید.');
    addTearDown(client.changes.close);
    await tester.pumpWidget(MaterialApp(
        home: LetterListPage(
            repository: LetterRepository(client, 'office'), title: 'مکاتبات')));
    await tester.pumpAndSettle();
    expect(find.text('نامه‌ای در این محدوده یافت نشد.'), findsNothing);
    expect(find.text('اجازه دسترسی به این بخش را ندارید'), findsOneWidget);
  });
}
