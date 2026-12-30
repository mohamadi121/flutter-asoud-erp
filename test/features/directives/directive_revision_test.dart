import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:async';

import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/directives/data/directive_repository.dart';
import 'package:asoud_erp/features/directives/domain/directive_models.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client implements FrappeClient {
  int generation = 0;
  bool failIssue = true;
  int saves = 0;
  final issues = <Map<String, dynamic>>[];
  final calls = <({String method, Map<String, dynamic> data})>[];
  Completer<dynamic>? delayed;

  @override
  bool get isAuthenticated => true;
  @override
  bool get isRepresentingPersonnel => false;
  @override
  String? officeCacheScope({String? company}) => 'test:$company';
  @override
  ({int session, int office}) get queueContext =>
      (session: 1, office: generation);
  @override
  String? get queueOffice => 'office';

  @override
  Future<dynamic> callAsoudMethod(String method,
      {Map<String, dynamic>? data}) async {
    calls.add((method: method, data: Map.of(data ?? {})));
    if (method.endsWith('.recover_directive')) return {'completed': true};
    if (method.endsWith('.history') && delayed == null) return {'items': [], 'next_cursor': null};
    if (method.endsWith('.report') || method.endsWith('.archive_directive') ||
        method.endsWith('.discard_directive_draft') || method.endsWith('.mark_directive_read')) {
      return {'id': 'letter'};
    }
    if (method.endsWith('.save_draft')) {
      saves++;
      return {'id': 'letter', 'version': 7};
    }
    if (method.endsWith('.issue')) {
      issues.add(Map.of(data!));
      if (failIssue) {
        failIssue = false;
        throw TimeoutException('lost response');
      }
      return {'id': 'letter'};
    }
    if (delayed != null) return delayed!.future;
    throw StateError('Unexpected method: $method');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('foreign-office history is readable but mutations require active office', () async {
    final client = _Client();
    final repository = ApiDirectiveRepository(client);
    expect((await repository.history('other-office', 'letter')).items, isEmpty);
    await expectLater(repository.start('other-office', 'letter', requestKey: 'foreign-start'),
        throwsA(same(FrappeClient.queueContextChanged)));
    expect(client.calls.length, 1);
  });
  test('recovery can acknowledge success without revealing directive id', () async {
    final client = _Client();
    await ApiDirectiveRepository(client).recover('office', 'letter', 'manager', 2, 'reason',
        requestKey: 'recover-result-without-id');
    expect(client.calls.single.method, endsWith('.recover_directive'));
  });

  const draft = DirectiveDraft(
      subject: 'دستور',
      body: 'شرح',
      priority: 'Medium',
      executorIds: ['executor'],
      primaryId: 'executor',
      allowTransfer: false,
      attachments: []);

  test('terminal actions retain revision and read receipt has no revision', () async {
    final client = _Client();
    final repository = ApiDirectiveRepository(client);
    await repository.saveDraft('office', draft, requestKey: 'saved');
    for (final action in ['archive', 'discard_draft', 'mark_read']) {
      await repository.lifecycle('office', 'letter', action, requestKey: action);
      expect(client.calls.last.data['version'], action == 'mark_read' ? isNull : 7);
      expect(FrappeClient.isAccessOnlineOnly(client.calls.last.method), isTrue);
    }
    expect((client.calls.first.data['payload'] as Map)['confidential'], isFalse);
  });

  test('structured progress is sent with the existing report request', () async {
    final client = _Client();
    await ApiDirectiveRepository(client).report('office', 'letter',
        doneDate: DateTime(2026, 12, 29), progress: true, body: 'work',
        percentage: 70, obstacles: 'dependency', nextSteps: 'review',
        attachments: [], requestKey: 'progress');
    expect(client.calls.single.data['payload'], {
      'done_date': '2026-12-29', 'report_type': 'progress', 'body': 'work',
      'percentage': 70, 'obstacles': 'dependency', 'next_steps': 'review',
      'attachment_ids': [],
    });
  });

  test('issue retry retains the saved revision without saving again', () async {
    final client = _Client();
    final repository = ApiDirectiveRepository(client);
    await expectLater(
        repository.issue('office', draft, requestKey: 'same-request'),
        throwsA(isA<TimeoutException>()));
    expect(await repository.issue('office', draft, requestKey: 'same-request'),
        'letter');
    expect(client.saves, 1);
    expect(client.issues, [
      {
        'company': 'office',
        'directive': 'letter',
        'version': 7,
        'request_key': 'same-request'
      },
      {
        'company': 'office',
        'directive': 'letter',
        'version': 7,
        'request_key': 'same-request'
      },
    ]);
  });

  test('an old editor cannot send after the office context changes', () async {
    final client = _Client();
    final repository = ApiDirectiveRepository(client);
    client.generation++;
    await expectLater(
        repository.saveDraft('office', draft, requestKey: 'old-editor'),
        throwsA(same(FrappeClient.queueContextChanged)));
    expect(client.saves, 0);
  });

  test('a response from the previous office is discarded', () async {
    final client = _Client()..delayed = Completer<dynamic>();
    final pending =
        DirectiveApiTransport(client).call('history', {'company': 'office'});
    final assertion =
        expectLater(pending, throwsA(same(FrappeClient.queueContextChanged)));
    client.generation++;
    client.delayed!.complete({'items': [], 'next_cursor': null});
    await assertion;
  });
}
