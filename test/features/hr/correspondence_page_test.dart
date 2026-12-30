import 'dart:async';

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/hr/data/correspondence_repository.dart';
import 'package:asoud_erp/features/hr/presentation/pages/correspondence_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client extends Fake implements FrappeApiClient {
  final changes = StreamController<bool>.broadcast();
  @override
  bool get isAuthenticated => true;
  @override
  Stream<bool> get authenticationChanges => changes.stream;
}

class _Repository extends CorrespondenceRepository {
  _Repository(FrappeApiClient client) : super(client, 'office');
  Object? failure;
  bool canCompose = false, canSend = false;
  Completer<Map<String, dynamic>>? pending;
  final calls = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> call(String method,
      [Map<String, dynamic> data = const {}]) async {
    calls.add({'method': method, ...data});
    if (failure case final error?) throw error;
    if (pending case final future?) return future.future;
    return {
      'company': company,
      'items': [
        {
          'id': 'letter',
          'subject': 'مکاتبه محرمانه',
          'sender': 'فرستنده',
          'confidential': 1
        }
      ],
      'total': 31,
      'next_start': data['start'] == 30 ? null : 30,
      'can_create': canCompose,
      'can_send': canSend,
    };
  }
}

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('correspondence pages and clears revoked data at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final client = _Client();
      addTearDown(client.changes.close);
      final repository = _Repository(client);
      await tester.pumpWidget(MaterialApp(
          builder: (_, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          home: CorrespondencePage(repository: repository)));
      await tester.pumpAndSettle();
      expect(find.text('مکاتبه محرمانه'), findsOneWidget);
      await tester.tap(find.text('بعدی'));
      await tester.pumpAndSettle();
      expect(repository.calls.last['start'], 30);
      repository.pending = Completer<Map<String, dynamic>>();
      await tester.tap(find.text('قبلی'));
      await tester.pump();
      client.changes.add(false);
      await tester.pump();
      repository.pending!.complete({
        'items': [
          {'subject': 'اطلاعات قدیمی'}
        ],
        'total': 1
      });
      await tester.pumpAndSettle();
      expect(find.text('اطلاعات قدیمی'), findsNothing);
      expect(find.text('مکاتبه محرمانه'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final send in [false, true]) {
    testWidgets('compose and send have separate grants ($send)', (tester) async {
      final client = _Client();
      addTearDown(client.changes.close);
      final repository = _Repository(client)
        ..canCompose = true
        ..canSend = send;
      await tester.pumpWidget(
          MaterialApp(home: CorrespondencePage(repository: repository)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('مکاتبه جدید'));
      await tester.pumpAndSettle();
      expect(find.text('ذخیره پیش‌نویس'), findsOneWidget);
      expect(find.text('ارسال مکاتبه'), send ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('permission failure is not an empty mailbox', (tester) async {
    final client = _Client();
    addTearDown(client.changes.close);
    final repository = _Repository(client)
      ..failure = const ApiException(
          kind: ApiFailureKind.forbidden, message: 'اجازه دسترسی ندارید.');
    await tester.pumpWidget(
        MaterialApp(home: CorrespondencePage(repository: repository)));
    await tester.pumpAndSettle();
    expect(find.text('مکاتبه‌ای برای نمایش وجود ندارد'), findsNothing);
    expect(find.text('تلاش دوباره'), findsOneWidget);
  });
}
