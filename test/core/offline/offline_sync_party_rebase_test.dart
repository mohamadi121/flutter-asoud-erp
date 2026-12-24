import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/offline/local_record.dart';
import 'package:asoud_erp/core/offline/offline_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_record_store.dart';

const _save = 'asoud_erp.api.v1.party.save_party';
const _other = 'asoud_erp.api.v1.personnel.update_personnel';
const _stale = ApiException(
    kind: ApiFailureKind.validation, statusCode: 417, message: 'قدیمی است');

/// One person behind `save_party`, with the revision check and the receipts of
/// `sync.execute_mutation`: a key replays its answer and refuses other content.
class _Server extends Fake implements FrappeApiClient {
  int version = 1;
  final values = <String, dynamic>{};
  final receipts = <String, (String, dynamic)>{};
  final sent = <({String key, Map<String, dynamic> data})>[];
  /// The call (counted from one) whose answer is lost after it was applied.
  int? loseAt;

  @override
  bool get isAuthenticated => true;

  @override
  Future<FrappeUserContext> getCurrentUser() async =>
      const FrappeUserContext(userId: 'user', fullName: 'کاربر', roles: []);

  @override
  Future<dynamic> replayOfflineMutation(
      {required String mutationId,
      required String operation,
      required String target,
      required Map<String, dynamic> data}) async {
    sent.add((key: mutationId, data: data));
    final receipt = receipts[mutationId];
    if (receipt != null) {
      expect(receipt.$1, '$data', reason: 'key reused with other content');
      return receipt.$2;
    }
    if (target == _save) {
      if (data['revision'] != 'rev-$version') throw _stale;
      version++;
      values.addAll(data);
    }
    final answer = {'name': data['name'], 'profile_revision': 'rev-$version'};
    receipts[mutationId] = ('$data', answer);
    if (sent.length == loseAt) {
      throw const ApiException(kind: ApiFailureKind.timeout, message: 'x');
    }
    return answer;
  }
}

Future<void> _queue(FakeLocalRecordStore local, String id,
    {String target = _save,
    String name = 'P-1',
    String revision = 'rev-1',
    String owner = 'user',
    Map<String, dynamic> extra = const {}}) async {
  await local.save(
      id: id,
      entityType: target,
      payload: {
        'operation': 'asoud_method',
        '_asoud_owner': owner,
        '_asoud_server': 'injected-client',
        'name': name,
        'revision': revision,
        ...extra,
      },
      status: LocalSyncStatus.pendingSync);
}

void main() {
  late FakeLocalRecordStore local;
  late _Server server;
  var now = DateTime(2026, 1, 1);
  OfflineSyncService service() =>
      OfflineSyncService(server, local: local, clock: () => now);
  LocalSyncStatus status(String id) => local.records[id]!.status;

  setUp(() {
    local = FakeLocalRecordStore();
    server = _Server();
  });

  test('edits made one after the other all arrive', () async {
    await _queue(local, 'a', extra: {'city': 'ورامین'});
    await _queue(local, 'b', extra: {'phone': '02111111111'});
    await _queue(local, 'c', extra: {'website': 'example.ir'});
    final report = await service().syncNow();
    expect(report.synced, 3);
    expect(server.version, 4);
    expect(server.values['city'], 'ورامین');
    expect(server.values['phone'], '02111111111');
    expect(server.sent.map((call) => call.data['revision']),
        ['rev-1', 'rev-2', 'rev-3']);
    // Changed content goes under a new key; the first keeps its own.
    expect(server.sent[0].key, 'a');
    expect(server.sent[1].key, isNot('b'));
    expect(server.sent[1].data.keys, isNot(contains('_asoud_replay_key')));
  });

  test('a change by someone else in between refuses all of them', () async {
    await _queue(local, 'a');
    await _queue(local, 'b');
    server.version = 2;
    await service().syncNow();
    expect(status('a'), LocalSyncStatus.syncFailed);
    expect(status('b'), LocalSyncStatus.pendingSync);
    await service().retryAll();
    expect(status('a'), LocalSyncStatus.syncFailed);
    expect(status('b'), LocalSyncStatus.syncFailed);
    expect(local.records['b']!.payload['revision'], 'rev-1');
    expect(server.values, isEmpty);
    expect(server.version, 2);
  });

  test('a lost answer is replayed under the same new key', () async {
    await _queue(local, 'a');
    await _queue(local, 'b');
    await _queue(local, 'c');
    // The first edit goes through, the answer of the second is lost.
    server.loseAt = 2;
    await service().syncNow();
    expect(status('b'), LocalSyncStatus.pendingSync);
    now = now.add(const Duration(hours: 1));
    await service().syncNow();
    expect([status('a'), status('b'), status('c')],
        everyElement(LocalSyncStatus.synced));
    expect(server.version, 4);
    expect(server.sent[1].key, server.sent[2].key);
  });

  test('only later edits of the same person, base and owner are moved',
      () async {
    await _queue(local, 'a');
    await _queue(local, 'other-person', name: 'P-2');
    await _queue(local, 'other-base', revision: 'rev-0');
    await _queue(local, 'other-owner', owner: 'someone');
    await _queue(local, 'other-type', target: _other);
    final before = {
      for (final id in [
        'other-person',
        'other-base',
        'other-owner',
        'other-type'
      ])
        id: local.records[id]!.payload
    };
    await service().syncNow();
    for (final entry in before.entries) {
      expect(local.records[entry.key]!.payload, entry.value,
          reason: entry.key);
    }
    expect(server.sent.firstWhere((call) => call.key == 'other-type').data,
        {'name': 'P-1', 'revision': 'rev-1'});
  });
}
