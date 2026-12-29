import 'dart:convert';

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/offline/local_record.dart';
import 'package:asoud_erp/features/parties/data/repositories/frappe_party_repository.dart';
import 'package:asoud_erp/features/parties/data/repositories/server_first_party_repository.dart';
import 'package:asoud_erp/features/parties/domain/entities/party_profile.dart';
import 'package:asoud_erp/features/parties/domain/repositories/party_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_local_record_store.dart';

void main() {
  const profile = PartyProfile(
    id: 'PARTY-1',
    company: 'دفتر',
    kind: PartyKind.individual,
    displayName: 'مشتری نمونه',
    roles: {PartyRole.customer},
    mobile: '09120000000',
  );

  test('شخص آنلاین روی سرور و سپس کش synced ذخیره می‌شود', () async {
    final local = FakeLocalRecordStore();
    final remote = _PartyRepository(profile);
    final repository = ServerFirstPartyRepository(remote, local: local);

    await repository.save(profile);

    expect(remote.saveCalls, 1);
    expect(local.records.values.single.status, LocalSyncStatus.synced);
  });

  test('پیش‌نویس آفلاین حفظ می‌شود اما جای مجوز تازه فهرست را نمی‌گیرد', () async {
    final local = FakeLocalRecordStore();
    final repository = ServerFirstPartyRepository(
      _PartyRepository(profile, error: _networkError),
      local: local,
    );

    final saved = await repository.save(profile);

    expect(saved.displayName, profile.displayName);
    expect(local.records.values.single.status, LocalSyncStatus.pendingSync);
    await expectLater(repository.list(company: 'دفتر'), throwsA(isA<ApiException>()));
    expect(local.records.values.single.payload['display_name'], profile.displayName);
    expect(local.records.values.single.payload['mobile'], profile.mobile);
  });

  test('pending and synced save results differ even with an existing server id', () async {
    final local = FakeLocalRecordStore();
    final pending = await ServerFirstPartyRepository(
      _PartyRepository(profile, error: _networkError), local: local,
    ).save(profile);
    final synced = await ServerFirstPartyRepository(
      _PartyRepository(profile), local: local,
    ).save(profile);

    expect(pending.id, synced.id);
    expect(pending.displayName, synced.displayName);
    // Save status must remain observable even when all person fields match.
    expect(pending, isNot(equals(synced)));
    expect(local.records.values.single.status, LocalSyncStatus.synced);
  });

  test('ویرایش شخص بدون انتخاب گروه، detail_group نمی‌فرستد', () async {
    final client = _Client();
    when(() => client.callAsoudMethod(any(), data: any(named: 'data')))
        .thenAnswer((_) async => {
              'name': 'PARTY-1',
              'party_type': 'Individual',
              'display_name': 'مشتری نمونه',
              'roles': const <String>[],
              'floating_details': const <Map<String, dynamic>>[],
            });
    final repository = ServerFirstPartyRepository(
      FrappePartyRepository(client),
      local: FakeLocalRecordStore(),
    );

    await repository.save(profile, detailGroups: const <String>{});

    final sent = verify(() => client.callAsoudMethod(
          'asoud_erp.api.v1.party.save_party',
          data: captureAny(named: 'data'),
        )).captured.single as Map<String, dynamic>;
    expect(sent['detail_groups'], '[]');
  });

  test('ویرایش شخص با انتخاب گروه، همان گروه را می‌فرستد', () async {
    final client = _Client();
    when(() => client.callAsoudMethod(any(), data: any(named: 'data')))
        .thenAnswer((_) async => {
              'name': 'PARTY-1',
              'party_type': 'Individual',
              'display_name': 'مشتری نمونه',
              'roles': const <String>[],
              'floating_details': const <Map<String, dynamic>>[],
            });
    final repository = ServerFirstPartyRepository(
      FrappePartyRepository(client),
      local: FakeLocalRecordStore(),
    );

    await repository.save(profile, detailGroups: const {'30000'});

    final sent = verify(() => client.callAsoudMethod(
          'asoud_erp.api.v1.party.save_party',
          data: captureAny(named: 'data'),
        )).captured.single as Map<String, dynamic>;
    expect(jsonDecode(sent['detail_groups'] as String), ['30000']);
  });

  test('کد آفلاین از ابتدای بازه گروه و سپس به‌ترتیب ساخته می‌شود', () async {
    final local = FakeLocalRecordStore();
    final repository = ServerFirstPartyRepository(
      _PartyRepository(profile, error: _networkError),
      local: local,
    );

    await local.save(
        id: 'detail-group:people',
        entityType: 'detail_group',
        payload: {
          'id': 'people',
          'code': '01000',
          'title': 'اشخاص و شرکت‌ها',
          'disabled': false
        });
    expect(await repository.previewNextCode('people'), '01000');
    await expectLater(
      repository.createDetail(
        title: 'مشتری نمونه',
        type: 'Customer',
        detailGroup: 'people',
        profileId: 'PARTY-1',
      ),
      throwsA(_networkError),
    );
    expect(await repository.previewNextCode('people'), '01001');
  });
}

const _networkError = ApiException(
  kind: ApiFailureKind.network,
  message: 'offline',
);

class _Client extends Mock implements FrappeApiClient {}

class _PartyRepository implements PartyRepository {
  _PartyRepository(this.profile, {this.error});
  final PartyProfile profile;
  final ApiException? error;
  int saveCalls = 0;
  void _check() {
    if (error != null) throw error!;
  }

  @override
  Future<PartyProfile> save(PartyProfile value,
      {PartyRole? primaryRole, Set<String> detailGroups = const {}}) async {
    saveCalls++;
    _check();
    return value;
  }

  @override
  Future<List<PartyProfile>> list(
      {String? company, PartyRole? role, String? search}) async {
    _check();
    return [profile];
  }

  @override
  Future<String> previewNextCode(String detailGroup) async {
    _check();
    return detailGroup;
  }

  @override
  Future<List<FloatingDetail>> listDetails(
      {String? detailGroup, String? search}) async {
    _check();
    return const [];
  }

  @override
  Future<void> disableParty(String id) async => _check();
  @override
  Future<FloatingDetail> createDetail(
      {required String title,
      required String type,
      required String detailGroup,
      required String profileId}) async {
    _check();
    throw StateError('unreachable');
  }

  @override
  Future<void> linkDetail(
          {required String detailId, required String profileId}) async =>
      _check();
}
