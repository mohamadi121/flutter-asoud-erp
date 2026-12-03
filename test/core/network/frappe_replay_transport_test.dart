import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/offline/local_database_store.dart';
import 'package:asoud_erp/core/offline/local_record.dart';
import 'package:asoud_erp/core/offline/offline_failure.dart';
import 'package:asoud_erp/core/offline/offline_mutation_store.dart';
import 'package:asoud_erp/core/offline/queued_offline_exception.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _server = 'https://erp.example.test';
const _mutationPath = '/api/method/asoud_erp.api.v1.sync.execute_mutation';

Map<String, dynamic> _envelope(Map<String, dynamic> data) => {
      'message': {
        'ok': true,
        'data': data,
        'meta': {'api_version': 'v1'},
      },
    };

class _Sent {
  _Sent(this.path, this.body, this.headers);
  final String path;
  final Map<String, dynamic> body;
  final Map<String, dynamic> headers;
}

Dio _fakeDio(
  List<_Sent> sent, {
  required Future<void> Function(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) onMutation,
}) {
  final dio = Dio(BaseOptions(baseUrl: _server));
  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) async {
      if (options.path == _mutationPath) {
        await onMutation(options, handler);
        return;
      }
      handler.reject(DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      ));
    },
  ));
  return dio;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = LocalDatabaseStore.instance;
  late Directory directory;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    directory = await Directory.systemTemp.createTemp('asoud-replay-');
    await databaseFactory.setDatabasesPath(directory.path);
  });
  tearDownAll(() async {
    await (await store.database).close();
    await directory.delete(recursive: true);
  });
  setUp(() async => (await store.database).delete('local_records'));

  test('initial HTTP 200 refusal retains the row and its distinct message',
      () async {
    final client = FrappeClient(
      baseUrl: _server,
      dio: _fakeDio(<_Sent>[], onMutation: (options, handler) async {
        handler
            .resolve(Response(requestOptions: options, statusCode: 200, data: {
          'message': {
            'ok': false,
            'error': {'code': 'REPLAY_RESULT_UNAVAILABLE'},
            'meta': {'api_version': 'v1'},
          },
        }));
      }),
    );
    addTearDown(client.close);
    const target = 'asoud_erp.api.v1.workflow_runtime.save_workflow_task_draft';
    await expectLater(
        client.callAsoudMethod(target),
        throwsA(isA<ApiException>()
            .having((error) => error.code, 'code', 'REPLAY_RESULT_UNAVAILABLE')
            .having((error) => error.message, 'message',
                startsWith('نتیجه عملیات قابل بازیابی نیست'))));
    final rows = await store.list(entityType: target);
    expect(rows, hasLength(1));
    expect(rows.single.status, LocalSyncStatus.syncFailed);
    expect(rows.single.lastError, startsWith('نتیجه عملیات قابل بازیابی نیست'));
  });

  const taskMethod =
      'asoud_erp.api.v1.workflow_runtime.save_workflow_task_draft';
  const task = {'task': 'TASK-1'};
  test(
      'processing receipt keeps the first send pending with a distinct message',
      () async {
    final client = FrappeClient(
      baseUrl: _server,
      dio: _fakeDio(<_Sent>[], onMutation: (options, handler) async {
        handler
            .resolve(Response(requestOptions: options, statusCode: 200, data: {
          'message': {
            'ok': false,
            'error': {
              'code': 'REQUEST_IN_PROGRESS',
              'message': 'این درخواست هنوز در حال پردازش است.'
            },
            'meta': {'api_version': 'v1'},
          },
        }));
      }),
    );
    addTearDown(client.close);
    await expectLater(
        client.callAsoudMethod(taskMethod, data: task),
        throwsA(isA<QueuedOfflineException>()
            .having((e) => e.message, 'message', contains('در حال پردازش'))));
    final row = (await store.list()).single;
    expect(row.status, LocalSyncStatus.pendingSync);
    expect(row.lastError, contains('در حال پردازش'));
  });

  for (final (label, body, kind) in <(String, Object, ApiFailureKind?)>[
    ('valid', _envelope({'task': 'TASK-1', 'saved': true}), null),
    ('invalid envelope', {'message': []}, ApiFailureKind.protocol),
    (
      'missing data',
      {
        'message': {
          'ok': true,
          'meta': {'api_version': 'v1'}
        }
      },
      ApiFailureKind.protocol
    ),
    (
      'invalid result',
      _envelope({'task': 'TASK-1', 'saved': false}),
      ApiFailureKind.protocol
    ),
    (
      'wrong task',
      _envelope({'task': 'TASK-2', 'saved': true}),
      ApiFailureKind.protocol
    ),
    (
      'invalid response',
      {
        'message': {
          'ok': false,
          'meta': {'api_version': 'v1'},
          'error': {'code': 'INVALID_RESPONSE'}
        }
      },
      ApiFailureKind.protocol
    ),
    (
      'business refusal',
      {
        'message': {
          'ok': false,
          'meta': {'api_version': 'v1'},
          'error': {'code': 'NOT_ALLOWED'}
        }
      },
      ApiFailureKind.validation
    ),
  ]) {
    test('SQLite status follows validated result: $label', () async {
      final client = FrappeClient(
        baseUrl: _server,
        dio: _fakeDio(<_Sent>[], onMutation: (options, handler) async {
          expect((await store.list()).single.status, LocalSyncStatus.localOnly);
          handler.resolve(
              Response(requestOptions: options, statusCode: 200, data: body));
        }),
      );
      addTearDown(client.close);
      final sending = client.callAsoudMethod(taskMethod, data: task);
      if (kind == null) {
        expect(await sending, {'task': 'TASK-1', 'saved': true});
      } else {
        await expectLater(sending,
            throwsA(isA<ApiException>().having((e) => e.kind, 'kind', kind)));
      }
      final row = (await store.list()).single;
      expect(row.status,
          kind == null ? LocalSyncStatus.synced : LocalSyncStatus.syncFailed);
      expect(row.payload['task'], 'TASK-1');
    });
  }

  test(
      'SQLite refusal to write synced leaves the original key and payload recoverable',
      () async {
    final db = await store.database;
    await db.execute("""
      CREATE TRIGGER reject_test_sync BEFORE UPDATE ON local_records
      WHEN NEW.sync_status = 'synced'
      BEGIN SELECT RAISE(FAIL, 'test write failure'); END
    """);
    addTearDown(() => db.execute('DROP TRIGGER reject_test_sync'));
    String? sentKey;
    final client = FrappeClient(
      baseUrl: _server,
      dio: _fakeDio(<_Sent>[], onMutation: (options, handler) async {
        sentKey = (options.data as Map)['request_key'] as String;
        handler.resolve(Response(
            requestOptions: options,
            statusCode: 200,
            data: _envelope({'task': 'TASK-1', 'saved': true})));
      }),
    );
    addTearDown(client.close);
    await expectLater(client.callAsoudMethod(taskMethod, data: task),
        throwsA(isA<DatabaseException>()));
    final row = (await store.list()).single;
    expect(row.id, sentKey);
    expect(row.payload['task'], 'TASK-1');
    expect(row.status, LocalSyncStatus.localOnly);
    final reopened = await databaseFactory.openDatabase(db.path,
        options: OpenDatabaseOptions(singleInstance: false));
    addTearDown(reopened.close);
    expect((await reopened.query('local_records')).single['id'], sentKey);
  });

  test('late reply from previous office is not delivered to its caller',
      () async {
    final dio = Dio(BaseOptions(baseUrl: _server));
    final sent = Completer<void>();
    final finish = Completer<void>();
    dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) async {
      if (options.path == _mutationPath) {
        sent.complete();
        await finish.future;
        handler.resolve(Response(
            requestOptions: options,
            statusCode: 200,
            data: _envelope({'task': 'TASK-1', 'saved': true})));
        return;
      }
      handler.resolve(Response(
          requestOptions: options,
          statusCode: 200,
          data: _envelope(
              {'selected_office': (options.data as Map)['company']})));
    }));
    final client = FrappeClient(baseUrl: _server, dio: dio);
    addTearDown(client.close);
    const select = 'asoud_erp.api.v1.session.select_office';
    await client.callMethod(select, data: {'company': 'A'});
    final sending = client.callAsoudMethod(taskMethod, data: task);
    final checked =
        expectLater(sending, throwsA(same(FrappeClient.queueContextChanged)));
    await sent.future;
    final inFlight = (await store.list()).single.id;
    expect(OfflineMutationStore.instance.isSending(inFlight), isTrue);
    await client.callMethod(select, data: {'company': 'B'});
    finish.complete();
    await checked;
    final row = (await store.list()).single;
    expect(row.payload['_asoud_queue_office'], 'A');
    expect(client.queueOffice, 'B');
    expect(row.status, LocalSyncStatus.synced);
    expect(OfflineMutationStore.instance.isSending(inFlight), isFalse);
  });

  test(
      'a read started while office selection is in flight cannot return old data',
      () async {
    final dio = Dio(BaseOptions(baseUrl: _server));
    final selecting = Completer<void>();
    final allowSelection = Completer<void>();
    final reading = Completer<void>();
    final allowRead = Completer<void>();
    dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) async {
      if (options.path.endsWith('session.select_office')) {
        final office = (options.data as Map)['company'];
        if (office == 'B') {
          selecting.complete();
          await allowSelection.future;
        }
        handler.resolve(Response(
            requestOptions: options,
            statusCode: 200,
            data: _envelope({'selected_office': office})));
      } else {
        reading.complete();
        await allowRead.future;
        handler.resolve(Response(
            requestOptions: options,
            statusCode: 200,
            data: _envelope({'office': 'A'})));
      }
    }));
    final client = FrappeClient(baseUrl: _server, dio: dio);
    addTearDown(client.close);
    const select = 'asoud_erp.api.v1.session.select_office';
    await client.callMethod(select, data: {'company': 'A'});
    final switched = client.callMethod(select, data: {'company': 'B'});
    await selecting.future;
    final checked = expectLater(
        client.callAsoudMethod('asoud_erp.api.v1.workflow.get_workflow_design'),
        throwsA(same(FrappeClient.queueContextChanged)));
    await reading.future;
    allowSelection.complete();
    await switched;
    allowRead.complete();
    await checked;
    expect(client.queueOffice, 'B');
  });

  for (final (label, status, expected) in const [
    ('permission denied', 403, LocalSyncStatus.syncFailed),
    ('missing mutation endpoint', 404, LocalSyncStatus.syncFailed),
    ('temporary server error', 503, LocalSyncStatus.pendingSync),
  ]) {
    test('HTTP $label is not recorded as synced', () async {
      final client = FrappeClient(
        baseUrl: _server,
        dio: _fakeDio(<_Sent>[], onMutation: (options, handler) async {
          // A deployment may configure Dio to accept this status; transport
          // validation still prevents an otherwise successful body passing.
          handler.resolve(Response(
              requestOptions: options,
              statusCode: status,
              data: _envelope({'task': 'TASK-1', 'saved': true})));
        }),
      );
      addTearDown(client.close);
      final sending = client.callAsoudMethod(taskMethod, data: task);
      await expectLater(
          sending,
          throwsA(status < 500
              ? isA<ApiException>()
                  .having((e) => e.statusCode, 'status', status)
              : isA<QueuedOfflineException>()));
      expect((await store.list()).single.status, expected);
    });
  }

  test('payload that SQLite would rewrite fails before staging or sending',
      () async {
    final client = FrappeClient(
      baseUrl: _server,
      dio: _fakeDio(<_Sent>[],
          onMutation: (_, __) async => fail('unexpected send')),
    );
    addTearDown(client.close);
    await expectLater(
        client.callAsoudMethod(taskMethod,
            data: {'task': 'TASK-1', 'token': 'fixture'}),
        throwsA(isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiFailureKind.validation)));
    expect(await store.list(), isEmpty);
  });

  test('timeout keeps the SQLite row and replay uses the same key and payload',
      () async {
    final wire = <Map<String, dynamic>>[];
    final client = FrappeClient(
      baseUrl: _server,
      dio: _fakeDio(<_Sent>[], onMutation: (options, handler) async {
        wire.add(Map<String, dynamic>.from(options.data as Map));
        if (wire.length == 1) {
          handler.reject(DioException(
              requestOptions: options, type: DioExceptionType.receiveTimeout));
          return;
        }
        handler.resolve(Response(
            requestOptions: options,
            statusCode: 200,
            data: _envelope({'task': 'TASK-1', 'saved': true})));
      }),
    );
    addTearDown(client.close);
    final values = <String, dynamic>{
      'task': 'TASK-1',
      'response': {'report': 'اول'}
    };
    final sending = client.callAsoudMethod(taskMethod, data: values);
    values['response']['report'] = 'دوم';
    await expectLater(sending, throwsA(isA<QueuedOfflineException>()));
    final row = (await store.list()).single;
    expect(row.status, LocalSyncStatus.pendingSync);
    expect(row.id, wire.first['request_key']);
    final replay = <String, dynamic>{
      'task': row.payload['task'],
      'response': row.payload['response']
    };
    expect(replay['response'], {'report': 'اول'});
    await client.replayOfflineMutation(
      mutationId: row.id,
      operation: 'asoud_method',
      target: taskMethod,
      data: replay,
    );
    expect(wire.last, wire.first);
    expect(await store.list(), hasLength(1));
  });

  for (final (method, marker, value) in [
    (
      'workflow.create_workflow_draft',
      'current',
      {'name': 'WF-PILOT', 'status': 'Inactive'}
    ),
    (
      'workflow_runtime.mark_workflow_notification_read',
      'acknowledgement',
      {'read': true}
    ),
  ]) {
    test('replay keeps the $marker response and the original key', () async {
      final sent = <_Sent>[];
      final client = FrappeClient(
        baseUrl: _server,
        dio: _fakeDio(sent, onMutation: (options, handler) async {
          final body = Map<String, dynamic>.from(options.data as Map);
          sent.add(_Sent(
              options.path, body, Map<String, dynamic>.from(options.headers)));
          handler.resolve(
              Response(requestOptions: options, statusCode: 200, data: {
            'message': {
              'ok': true,
              'data': value,
              'meta': {'api_version': 'v1', 'replay': marker},
            },
          }));
        }),
      );
      addTearDown(client.close);
      expect(
          await client.replayOfflineMutation(
            mutationId: 'original-pilot-key',
            operation: 'asoud_method',
            target: 'asoud_erp.api.v1.$method',
            data: const {},
          ),
          value);
      expect(sent.single.body['request_key'], 'original-pilot-key');
    });
  }

  test('replay sends a stable request key with the exact payload', () async {
    final sent = <_Sent>[];
    final client = FrappeClient(
      baseUrl: _server,
      dio: _fakeDio(sent, onMutation: (options, handler) async {
        sent.add(_Sent(
          options.path,
          Map<String, dynamic>.from(options.data as Map),
          Map<String, dynamic>.from(options.headers),
        ));
        handler.resolve(Response(
          requestOptions: options,
          statusCode: 200,
          data: _envelope(const {'name': 'REMOTE-1'}),
        ));
      }),
    );
    addTearDown(client.close);

    final result = await client.replayOfflineMutation(
      mutationId: 'mutation-1',
      operation: 'asoud_method',
      target: 'asoud_erp.api.v1.setup.save_office',
      data: const {'company_name': 'دفتر نمونه'},
    );

    expect(result, {'name': 'REMOTE-1'});
    expect(sent, hasLength(1));
    expect(sent.single.path, _mutationPath);
    expect(sent.single.body['request_key'], 'mutation-1');
    expect(sent.single.body['target_method'],
        'asoud_erp.api.v1.setup.save_office');
    expect(jsonDecode(sent.single.body['payload'] as String),
        {'company_name': 'دفتر نمونه'});
    expect(sent.single.headers['X-ASOUD-Idempotency-Key'], 'mutation-1');
  });

  test('retry after a timeout resends the same key and payload', () async {
    final sent = <_Sent>[];
    final writes = <String, int>{};
    var failFirstWithTimeout = true;
    final client = FrappeClient(
      baseUrl: _server,
      dio: _fakeDio(sent, onMutation: (options, handler) async {
        final body = Map<String, dynamic>.from(options.data as Map);
        sent.add(_Sent(
          options.path,
          body,
          Map<String, dynamic>.from(options.headers),
        ));
        final key = body['request_key'] as String;
        if (failFirstWithTimeout) {
          // The server committed before the client observed the timeout.
          writes[key] = (writes[key] ?? 0) + 1;
          failFirstWithTimeout = false;
          handler.reject(DioException(
            requestOptions: options,
            type: DioExceptionType.receiveTimeout,
          ));
          return;
        }
        if (writes.containsKey(key)) {
          // Idempotent replay of an already committed key writes nothing new.
          handler.resolve(Response(
            requestOptions: options,
            statusCode: 200,
            data: _envelope(const {'name': 'REMOTE-1'}),
          ));
          return;
        }
        writes[key] = (writes[key] ?? 0) + 1;
        handler.resolve(Response(
          requestOptions: options,
          statusCode: 200,
          data: _envelope(const {'name': 'REMOTE-1'}),
        ));
      }),
    );
    addTearDown(client.close);

    const data = {'company_name': 'دفتر نمونه'};
    await expectLater(
      client.replayOfflineMutation(
        mutationId: 'mutation-1',
        operation: 'asoud_method',
        target: 'asoud_erp.api.v1.setup.save_office',
        data: data,
      ),
      throwsA(isA<ApiException>()
          .having((error) => error.kind, 'kind', ApiFailureKind.timeout)),
    );
    final result = await client.replayOfflineMutation(
      mutationId: 'mutation-1',
      operation: 'asoud_method',
      target: 'asoud_erp.api.v1.setup.save_office',
      data: data,
    );

    expect(result, {'name': 'REMOTE-1'});
    expect(sent, hasLength(2));
    expect(sent[1].body['request_key'], sent[0].body['request_key']);
    expect(sent[1].body['request_key'], 'mutation-1');
    expect(sent[1].body['payload'], sent[0].body['payload']);
    expect(jsonDecode(sent[1].body['payload'] as String),
        {'company_name': 'دفتر نمونه'});
    expect(writes['mutation-1'], 1);
  });

  /// Replays one mutation against a server answering with a `failure()`
  /// envelope: `{ok: false, error: {code, message}, meta}`. [message] may be
  /// null to omit the `message` key (the server sent a code without a
  /// sentence).
  Future<ApiException> replayFailureEnvelope(String code, String? message) async {
    final client = FrappeClient(
      baseUrl: _server,
      dio: _fakeDio(<_Sent>[], onMutation: (options, handler) async {
        handler.resolve(Response(
          requestOptions: options,
          statusCode: 200,
          data: {
            'message': {
              'ok': false,
              'error': {
                'code': code,
                if (message != null) 'message': message,
              },
              'meta': {'api_version': 'v1'},
            },
          },
        ));
      }),
    );
    addTearDown(client.close);
    try {
      await client.replayOfflineMutation(
        mutationId: 'mutation-1',
        operation: 'asoud_method',
        target: 'asoud_erp.api.v1.setup.save_office',
        data: const {'company_name': 'دفتر نمونه'},
      );
    } on ApiException catch (error) {
      return error;
    }
    fail('the replay should have failed');
  }

  /// Replays one mutation against a server answering with a `failure()`
  /// envelope: `{ok: false, error: {code, message}, meta}`.
  Future<ApiException> replayFailure(String code, String message) =>
      replayFailureEnvelope(code, message);

  test('REQUEST_IN_PROGRESS قابل تلاش دوباره است و پیام سرور حفظ می‌شود',
      () async {
    final error = await replayFailure(
        'REQUEST_IN_PROGRESS', 'این درخواست در حال پردازش است.');

    expect(isRetryableOfflineFailure(error), isTrue);
    expect(error.message, 'این درخواست در حال پردازش است.');
  });

  test('an ok:false envelope surfaces the server Persian sentence', () async {
    final error = await replayFailure(
        'NATIVE_NOT_RETRYABLE', 'سند این درخواست قابل تلاش مجدد نیست.');

    expect(error.kind, ApiFailureKind.validation);
    expect(error.message, 'سند این درخواست قابل تلاش مجدد نیست.');
    expect(isRetryableOfflineFailure(error), isFalse);
  });

  test('an ok:false envelope without a message keeps the generic sentence',
      () async {
    final error = await replayFailureEnvelope('NATIVE_NOT_RETRYABLE', null);

    expect(error.kind, ApiFailureKind.validation);
    expect(error.message,
        'عملیات در سرور تکمیل نشد. اطلاعات واردشده را بررسی کنید.');
    expect(isRetryableOfflineFailure(error), isFalse);
  });

  test('an ok:false envelope with an English-only message shows the generic Persian sentence',
      () async {
    final error = await replayFailure(
        'NATIVE_NOT_RETRYABLE', 'This document cannot be retried.');

    expect(error.kind, ApiFailureKind.validation);
    expect(error.message,
        'عملیات در سرور تکمیل نشد. اطلاعات واردشده را بررسی کنید.');
    expect(isRetryableOfflineFailure(error), isFalse);
  });

  for (final code in [
    'REQUEST_KEY_CONFLICT',
    'INVALID_REQUEST_KEY',
    'METHOD_NOT_ALLOWED',
    'REPLAY_RESULT_UNAVAILABLE',
    'INVALID_RESPONSE',
  ]) {
    test('$code پایدار می‌ماند و تلاش خودکار ندارد', () async {
      final error = await replayFailure(code, 'پیام سرور');

      expect(error.code, code);
      expect(isRetryableOfflineFailure(error), isFalse);
    });
  }
}
