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
  Completer<dynamic>? delayed;

  @override
  bool get isAuthenticated => true;
  @override
  ({int session, int office}) get queueContext =>
      (session: 1, office: generation);
  @override
  String? get queueOffice => 'office';

  @override
  Future<dynamic> callAsoudMethod(String method,
      {Map<String, dynamic>? data}) async {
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
  const draft = DirectiveDraft(
      subject: 'دستور',
      body: 'شرح',
      priority: 'Medium',
      executorIds: ['executor'],
      primaryId: 'executor',
      allowTransfer: false,
      attachments: []);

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
