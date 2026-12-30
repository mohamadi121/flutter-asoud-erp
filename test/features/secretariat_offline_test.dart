import 'dart:convert';
import 'dart:io';

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/network/session_vault.dart';
import 'package:asoud_erp/core/offline/local_database_store.dart';
import 'package:asoud_erp/core/offline/local_record.dart';
import 'package:asoud_erp/core/offline/offline_sync_service.dart';
import 'package:asoud_erp/core/offline/queued_offline_exception.dart';
import 'package:asoud_erp/features/secretariats/data/secretariat_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _server = 'https://erp.example.test';
const _user = 'synthetic@example.test';
const _company = 'دفتر الف';
const _other = 'دفتر ب';

class _Vault implements SessionVault {
  _Vault(this.value);
  String? value;

  @override
  Future<String?> read(String server) async => value;
  @override
  Future<void> write(String server, String value) async => this.value = value;
  @override
  Future<void> delete(String server) async => value = null;
}

class _Fixture {
  String selected = _company;
  bool offline = false,
      denied = false,
      invalidReceipt = false,
      oldServer = false;
  final writes = <Map<String, dynamic>>[];

  Future<FrappeClient> client([String user = _user]) async {
    final identity = {
      'user_id': user,
      'full_name': 'آزمایشی',
      'roles': ['System Manager'],
      'permissions': ['site.admin']
    };
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      final method = options.path.split('/').last;
      final payload = Map<String, dynamic>.from(options.data as Map? ?? {});
      if (method == secretariatCreateMethod) writes.add(payload);
      if (offline) {
        return handler.reject(DioException(
            requestOptions: options, type: DioExceptionType.connectionError));
      }
      if (oldServer && method == secretariatCreateMethod) {
        return handler.reject(DioException(
          requestOptions: options,
          type: DioExceptionType.badResponse,
          response: Response(requestOptions: options, statusCode: 417, data: {
            '_server_messages': jsonEncode([
              jsonEncode(
                  {'message': 'Failed to get method for command $method'})
            ]),
          }),
        ));
      }
      if (denied && method.endsWith('list_secretariats')) {
        return handler.reject(DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            response: Response(requestOptions: options, statusCode: 403)));
      }
      final Map<String, dynamic> data;
      if (method.endsWith('current_user')) {
        data = identity;
      } else if (method.endsWith('login_state')) {
        data = {'selected_office': selected};
      } else if (method.endsWith('list_secretariats')) {
        data = {
          'company': payload['company'],
          'can_create': true,
          'counts': {'all': 1, 'active': 1, 'inactive': 0},
          'total': 1,
          'next_start': null,
          'items': [
            {
              'id': 'secretariat-1',
              'title': 'دبیرخانه مرکزی',
              'code': 'SEC-001',
              'active': true,
              'coverage': 'Company',
              'units': <String>[],
              'primary_contact': 'نام محرمانه',
            }
          ],
        };
      } else if (method == secretariatCreateMethod) {
        data = {
          'company': invalidReceipt ? _other : payload['company'],
          'id': 'secretariat-1',
          'code': 'SEC-001',
        };
      } else {
        fail('Unexpected method: $method');
      }
      handler.resolve(Response(requestOptions: options, statusCode: 200, data: {
        'message': {
          'ok': true,
          'data': data,
          'meta': {'api_version': 'v1'}
        },
      }));
    }));
    final api = FrappeClient(
        baseUrl: _server,
        dio: dio,
        sessionVault: _Vault(jsonEncode({
          'offline_until':
              DateTime.now().add(const Duration(hours: 1)).toIso8601String(),
          'user': identity,
          'cookie': 'sid=synthetic-cookie; Path=/; Secure',
      'last_entered_office': _company,
        })));
    expect(await api.restoreSession(), true);
    return api;
  }
}

Future<SecretariatPageData> _list(SecretariatRepository repo,
        [String company = _company]) =>
    repo.list(company: company, status: SecretariatStatus.all, search: '');

Future<String> _create(SecretariatCreateRepository repo) =>
    repo.create(_company,
        title: 'دبیرخانه مرکزی',
        wholeOffice: true,
        departments: [],
        active: true,
        requestKey: 'synthetic-create-request-key');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = LocalDatabaseStore.instance;
  late Directory directory;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    directory =
        await Directory.systemTemp.createTemp('asoud-secretariat-offline-');
    await databaseFactory.setDatabasesPath(directory.path);
  });
  setUp(() async => (await store.database).delete('local_records'));
  tearDownAll(() async {
    await (await store.database).close();
    await directory.delete(recursive: true);
  });

  test(
      'offline snapshot is scoped, omits personnel, and an online denial invalidates it',
      () async {
    final fixture = _Fixture();
    final api = await fixture.client();
    expect(api.canResumeSecretariatOffline(_company), true);
    expect(api.canResumeSecretariatOffline(_other), false);
    final repo = ServerSecretariatRepository(api);
    expect((await _list(repo)).items.single.primaryContact, 'نام محرمانه');
    fixture.offline = true;
    final cached = await _list(repo);
    expect(cached.offline && cached.cached, true);
    expect(cached.items.single.primaryContact, isNull);
    expect((await _list(repo, _other)).cached, false);
    expect(
        (await _list(ServerSecretariatRepository(
                await fixture.client('other@example.test'))))
            .cached,
        false);
    fixture.offline = false;
    fixture.denied = true;
    await expectLater(
        _list(repo),
        throwsA(isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiFailureKind.forbidden)));
    fixture.offline = true;
    expect((await _list(repo)).cached, false);
  });

  test(
      'offline create persists and replays unchanged only in the confirmed correct office',
      () async {
    final fixture = _Fixture()..offline = true;
    final api = await fixture.client();
    final repo = ServerSecretariatRepository(api);
    expect((await _list(repo)).offline, true);
    expect((await _list(repo)).canCreate, true);
    await expectLater(_create(repo), throwsA(isA<QueuedOfflineException>()));
    final row = (await repo.pendingCreates(_company)).single;
    expect(row.status, LocalSyncStatus.pendingSync);
    expect(await repo.pendingCreates(_other), isEmpty);

    // A restart creates a new client without a confirmed office.
    fixture.offline = false;
    fixture.selected = _other;
    final restored = await fixture.client();
    final sync = OfflineSyncService(restored);
    expect((await sync.syncNow()).synced, 0);
    expect(fixture.writes, hasLength(1));
    fixture.selected = _company;
    await restored.callMethod('asoud_erp.api.v1.session.login_state');
    expect((await sync.syncNow()).synced, 1);
    expect(fixture.writes.last, fixture.writes.first);
    expect((await store.get(row.id))?.status, LocalSyncStatus.synced);
    expect((await sync.syncNow()).synced, 0);
    expect(fixture.writes, hasLength(2));
  });

  test(
      'missing API keeps the create pending and wrong-office response never confirms it',
      () async {
    final fixture = _Fixture()..oldServer = true;
    final api = await fixture.client();
    final repo = ServerSecretariatRepository(api);
    await expectLater(_create(repo), throwsA(isA<QueuedOfflineException>()));
    expect((await repo.pendingCreates(_company)).single.status,
        LocalSyncStatus.pendingSync);
    fixture.oldServer = false;
    fixture.invalidReceipt = true;
    await api.callMethod('asoud_erp.api.v1.session.login_state');
    final report = await OfflineSyncService(api).syncNow();
    expect(report.synced, 0);
    expect(report.failed, 1);
    expect((await repo.pendingCreates(_company)).single.status,
        LocalSyncStatus.syncFailed);
  });
}
