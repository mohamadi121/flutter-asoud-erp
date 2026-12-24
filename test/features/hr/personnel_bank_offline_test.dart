import 'dart:convert';
import 'dart:io';

import 'package:asoud_erp/core/data/bank_repository.dart';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/offline/local_database_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _server = 'https://erp.example.test';
const _iban = '470120000000000000000123';
const _account = '0012345';
const _card = '6037990000000006';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = LocalDatabaseStore.instance;
  late Directory directory;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    directory = await Directory.systemTemp.createTemp('asoud-bank-');
    await databaseFactory.setDatabasesPath(directory.path);
  });
  tearDownAll(() async {
    await (await store.database).close();
    await directory.delete(recursive: true);
  });
  setUp(() async => (await store.database).delete('local_records'));

  Future<String> everythingStored() async =>
      jsonEncode(await (await store.database).query('local_records'));

  void expectNoNumbers(String text) {
    for (final secret in [_iban, _account, _card]) {
      expect(text, isNot(contains(secret)));
    }
  }

  (FrappeClient, List<String>) offline() {
    final paths = <String>[];
    final dio = Dio(BaseOptions(baseUrl: _server))
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        paths.add(options.path);
        handler.reject(DioException(
            requestOptions: options, type: DioExceptionType.connectionError));
      }));
    final client = FrappeClient(baseUrl: _server, dio: dio);
    addTearDown(client.close);
    return (client, paths);
  }

  test('an offline bank save fails and nothing is queued, cached or logged',
      () async {
    final (client, paths) = offline();
    final logged = StringBuffer();
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => logged.writeln(message);
    Object? failure;
    try {
      await BankRepository(client).save(
          'P-1',
          {'iban': _iban, 'account_number': _account, 'card_number': _card},
          'rev-1');
    } catch (error) {
      failure = error;
    } finally {
      debugPrint = print;
    }
    expect(failure, isA<ApiException>());
    expect((failure! as ApiException).kind, ApiFailureKind.network);
    expect(paths,
        ['/api/method/asoud_erp.api.v1.personnel_bank.save_bank_details']);
    expect(await store.list(), isEmpty);
    expectNoNumbers(await everythingStored());
    expectNoNumbers('$failure $logged');
  });

  test('an offline reveal and read fail without writing anything', () async {
    final (client, _) = offline();
    final repository = BankRepository(client);
    await expectLater(repository.reveal('P-1'), throwsA(isA<ApiException>()));
    await expectLater(repository.details('P-1'), throwsA(isA<ApiException>()));
    expect(await store.list(), isEmpty);
  });

  test('a revealed answer is never written to the device', () async {
    final dio = Dio(BaseOptions(baseUrl: _server))
      ..interceptors.add(InterceptorsWrapper(
          onRequest: (options, handler) => handler
                  .resolve(Response(requestOptions: options, statusCode: 200, data: {
                'message': {
                  'ok': true,
                  'data': {
                    'profile_id': 'P-1',
                    'masked': false,
                    'iban': 'IR$_iban',
                    'account_number': _account,
                    'card_number': _card
                  },
                  'meta': {'api_version': 'v1'},
                },
              }))));
    final client = FrappeClient(baseUrl: _server, dio: dio);
    addTearDown(client.close);
    final value = await BankRepository(client).reveal('P-1');
    expect(value.cardNumber, _card);
    expect(await store.list(), isEmpty);
  });

  test('a malformed answer is not quoted in the error', () async {
    final dio = Dio(BaseOptions(baseUrl: _server))
      ..interceptors.add(InterceptorsWrapper(
          onRequest: (options, handler) => handler
                  .resolve(Response(requestOptions: options, statusCode: 200, data: {
                'message': {
                  'ok': true,
                  'data': [_card],
                  'meta': {'api_version': 'v1'},
                },
              }))));
    final client = FrappeClient(baseUrl: _server, dio: dio);
    addTearDown(client.close);
    try {
      await BankRepository(client).reveal('P-1');
      fail('expected a protocol error');
    } on ApiException catch (error) {
      expectNoNumbers('$error ${error.message}');
    }
  });
}
