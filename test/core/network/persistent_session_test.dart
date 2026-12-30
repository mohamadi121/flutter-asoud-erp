import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/network/session_vault.dart';
import 'package:asoud_erp/core/offline/local_record.dart';
import 'package:asoud_erp/core/offline/offline_sync_service.dart';
import 'package:asoud_erp/core/offline/queued_request_adapter.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_record_store.dart';

class _Vault implements SessionVault {
  final values = <String, String>{};
  @override
  Future<String?> read(String server) async => values[server];
  @override
  Future<void> write(String server, String value) async {
    values[server] = value;
  }

  @override
  Future<void> delete(String server) async {
    values.remove(server);
  }
}

class _ServerStore implements ServerAddressStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String server) async => value = server;
}

const server = 'https://erp.example.test';
String _session({DateTime? until, String user = 'hr@example.test'}) =>
    jsonEncode({
      'offline_until': (until ?? DateTime.now().add(const Duration(hours: 1)))
          .toIso8601String(),
      'user': {
        'user_id': user,
        'full_name': 'HR',
        'roles': ['HR Manager']
      },
      'cookie': 'sid=unit-test-session; Path=/; HttpOnly; Secure',
    });

Dio _offlineDio({bool unauthorized = false}) {
  final dio = Dio();
  dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    handler.reject(DioException(
        requestOptions: options,
        type: unauthorized
            ? DioExceptionType.badResponse
            : DioExceptionType.connectionError,
        response: unauthorized
            ? Response(requestOptions: options, statusCode: 401)
            : null));
  }));
  return dio;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('private views are invalidated when the remembered office changes', () async {
    final vault = _Vault()..values[server] = _session();
    final client = FrappeClient(baseUrl: server, dio: _offlineDio(), sessionVault: vault);
    addTearDown(client.close);
    expect(await client.restoreSession(), isTrue);
    final changed = client.accessChanges.first;
    final previous = client.queueContext;
    await client.rememberEnteredOffice('B');
    expect(await changed, isTrue);
    expect(client.queueContext, isNot(previous));
  });

  test(
      'office switch hides queued request subjects and prevents foreign discard',
      () async {
    final vault = _Vault()..values[server] = _session();
    final client =
        FrappeClient(baseUrl: server, dio: _offlineDio(), sessionVault: vault);
    addTearDown(client.close);
    expect(await client.restoreSession(), isTrue);
    final local = FakeLocalRecordStore();
    for (final office in ['A', 'B']) {
      await local.save(
          id: 'request-$office',
          entityType: genericRequestOutboxEntity,
          payload: {
            'scope': jsonEncode([server, 'hr@example.test', office]),
            'data': {'company': office, 'subject': 'only for $office'},
          },
          status: LocalSyncStatus.pendingSync);
    }
    final sync = OfflineSyncService(client, local: local);

    expect(await sync.unsent(), isEmpty);
    await client.rememberEnteredOffice('A');
    expect((await sync.unsent()).map((row) => row.id), ['request-A']);
    expect(await sync.discardReturning('request-B'), isEmpty);
    expect(await local.get('request-B'), isNotNull);

    await client.rememberEnteredOffice('B');
    expect((await sync.unsent()).map((row) => row.id), ['request-B']);
    expect(await local.get('request-A'), isNotNull);
  });

  test('reopens an unexpired secure session offline without saving a password',
      () async {
    final vault = _Vault()..values[server] = _session();
    final first =
        FrappeClient(baseUrl: server, dio: _offlineDio(), sessionVault: vault);
    expect(await first.restoreSession(), true);
    expect((await first.getCurrentUser()).userId, 'hr@example.test');
    await first.close();
    final second =
        FrappeClient(baseUrl: server, dio: _offlineDio(), sessionVault: vault);
    addTearDown(second.close);
    expect(await second.restoreSession(), true);
    expect((await second.getCurrentUser()).roles, ['HR Manager']);
    expect(vault.values[server], isNot(contains('password')));
  });

  test('restores the selected server before reopening its secure session',
      () async {
    final vault = _Vault()..values[server] = _session();
    final servers = _ServerStore()..value = server;
    final client = FrappeClient(
        baseUrl: 'http://localhost:8000',
        dio: _offlineDio(),
        sessionVault: vault,
        serverAddressStore: servers);
    addTearDown(client.close);

    expect(await client.restoreSession(), true);
    expect(client.serverIdentity, server);
    expect((await client.getCurrentUser()).userId, 'hr@example.test');
  });

  test('remembers the last entered office for this session until sign-out',
      () async {
    final vault = _Vault()..values[server] = _session();
    final first =
        FrappeClient(baseUrl: server, dio: _offlineDio(), sessionVault: vault);
    expect(await first.restoreSession(), true);
    expect(first.lastEnteredOffice, isNull);
    await first.rememberEnteredOffice('Office A');
    await first.rememberEnteredOffice('Office B');
    await first.close();
    final next =
        FrappeClient(baseUrl: server, dio: _offlineDio(), sessionVault: vault);
    addTearDown(next.close);
    expect(await next.restoreSession(), true);
    expect(next.lastEnteredOffice, 'Office B');
    await expectLater(next.logout(), throwsA(isA<ApiException>()));
    expect(next.lastEnteredOffice, isNull);
    expect(await next.restoreSession(), false);
  });

  test('expired session and corrupt payload fail closed', () async {
    for (final value in [
      _session(until: DateTime.now().subtract(const Duration(seconds: 1))),
      '{bad'
    ]) {
      final vault = _Vault()..values[server] = value;
      final client = FrappeClient(baseUrl: server, sessionVault: vault);
      expect(await client.restoreSession(), false);
      expect(client.isAuthenticated, false);
      expect(vault.values, isEmpty);
      await client.close();
    }
  });

  test('logout while offline erases persisted access and never restores it',
      () async {
    final vault = _Vault()..values[server] = _session();
    final client =
        FrappeClient(baseUrl: server, dio: _offlineDio(), sessionVault: vault);
    addTearDown(client.close);
    await client.restoreSession();
    await expectLater(client.logout(), throwsA(isA<ApiException>()));
    expect(client.isAuthenticated, false);
    expect(vault.values, isEmpty);
    expect(await client.restoreSession(), false);
  });

  test('server revocation does not fall back to cached identity', () async {
    final vault = _Vault()..values[server] = _session();
    final client = FrappeClient(
        baseUrl: server,
        dio: _offlineDio(unauthorized: true),
        sessionVault: vault);
    addTearDown(client.close);
    await client.restoreSession();
    await expectLater(client.getCurrentUser(), throwsA(isA<ApiException>()));
    expect(client.isAuthenticated, false);
    expect(vault.values, isEmpty);
  });

  test('a different server cannot reuse another server session', () async {
    final vault = _Vault()..values[server] = _session();
    final client = FrappeClient(
        baseUrl: 'https://other.example.test', sessionVault: vault);
    addTearDown(client.close);
    expect(await client.restoreSession(), false);
    expect(vault.values[server], isNotNull);
  });
}
