import 'dart:async';

import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/workflows/data/workflow_pending_operation.dart';
import 'package:asoud_erp/features/workflows/domain/entities/workflow_task.dart';
import 'package:asoud_erp/features/workflows/domain/repositories/workflow_task_repository.dart';
import 'package:asoud_erp/features/workflows/presentation/cubit/workflow_tasks_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements WorkflowTaskRepository, WorkflowPagedRepository, WorkflowTaskCounts {}
class _ReceiptClient extends Mock implements FrappeClient {}

WorkflowTask task(String id) => WorkflowTask(id: id, instance: 'I', stage: 'S', title: id, status: 'Open');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _ReceiptClient receiptClient;
  final receiptCalls = <Map<String, dynamic>>[];
  Map<String, dynamic> receipt = {};
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    receiptCalls.clear();
    receipt = {'state': 'unknown'};
    receiptClient = _ReceiptClient();
    when(() => receiptClient.officeCacheScope()).thenReturn('server-user-office');
    when(() => receiptClient.queueOffice).thenReturn('office');
    when(() => receiptClient.queueContext).thenReturn((session: 1, office: 1));
    when(() => receiptClient.serverIdentity).thenReturn('https://example.test');
    when(() => receiptClient.localStorageUserId).thenReturn('operator');
    when(() => receiptClient.isRepresentingPersonnel).thenReturn(false);
    when(() => receiptClient.callAsoudMethod(
      'asoud_erp.api.v1.workflow_operations.get_receipt', data: any(named: 'data'),
    )).thenAnswer((invocation) async {
      receiptCalls.add(invocation.namedArguments[#data] as Map<String, dynamic>);
      return receipt;
    });
  });

  test('uncertain changed decision recovers original but never reports new success', () async {
    const pending = WorkflowPendingOperation();
    final sent = <Map<String, dynamic>>[];
    Future<String> send(Map<String, dynamic> data) async {
      sent.add(data);
      if (sent.length == 1) throw const ApiException(kind: ApiFailureKind.timeout, message: 'timeout');
      return 'confirmed';
    }
    String decode(Map<String, dynamic> value) => value['status'] as String;
    await expectLater(pending.run({'action': 'Approve', 'private': 'private note'}, send,
      client: receiptClient, operation: 'task', target: 'T', decode: decode),
      throwsA(isA<ApiException>()));
    final stored = await const FlutterSecureStorage().readAll();
    expect(stored.values.single, isNot(contains('private note')));
    receipt = {'state': 'completed', 'result': {'status': 'confirmed'}};
    await expectLater(const WorkflowPendingOperation().run({'action': 'Reject'}, send,
      client: receiptClient, operation: 'task', target: 'T', decode: decode),
        throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiFailureKind.conflict)));
    expect(sent, hasLength(1));
    expect(receiptCalls.single['request_id'], sent.single['request_id']);
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
  });

  for (final action in ['Start', 'Follow Up', 'Blocked']) {
    test('$action retries same payload and allows deliberate repeat', () async {
      final pending = WorkflowPendingOperation();
      final ids = <String>[];
      Future<void> send(Map<String, dynamic> data) async {
        ids.add(data['request_id'] as String);
        if (ids.length == 1) throw const ApiException(kind: ApiFailureKind.timeout, message: 'timeout');
      }
      Future<void> run(Map<String, dynamic> payload) =>
        pending.run(payload, send, client: receiptClient, operation: 'task',
          target: 'T', decode: (_) {});
      await expectLater(run({'action': action, 'values': {'a': 1, 'b': 2}}), throwsA(isA<ApiException>()));
      await run({'values': {'b': 2, 'a': 1}, 'action': action});
      await run({'action': action, 'values': {'a': 1, 'b': 2}});
      expect(ids[0], ids[1]);
      expect(ids[2], isNot(ids[1]));
    });
  }

  late _Repo repo;
  setUp(() {
    repo = _Repo();
    when(() => repo.isOfflinePreview).thenReturn(false);
    when(() => repo.getMyTaskCount(company: any(named: 'company'), allOffices: any(named: 'allOffices')))
        .thenAnswer((_) async => 900);
  });

  for (final failOld in [false, true]) {
    test('late office response ignored (failure=$failOld)', () async {
      final old = Completer<WorkflowPage<WorkflowTask>>();
      when(() => repo.getTasksPage(status: any(named: 'status'), company: any(named: 'company'), allOffices: any(named: 'allOffices')))
          .thenAnswer((inv) => inv.namedArguments[#company] == 'A' ? old.future : Future.value(WorkflowPage([task('B')])));
      final cubit = WorkflowTasksCubit(repo);
      final first = cubit.load('Open', 'A');
      await cubit.load('Completed', 'B');
      if (failOld) { old.completeError(StateError('old')); } else { old.complete(WorkflowPage([task('A')])); }
      await first;
      expect(cubit.state.company, 'B');
      expect(cubit.state.filter, 'Completed');
      expect(cubit.state.tasks.single.id, 'B');
      await cubit.close();
    });
  }

  test('next-page failure retains data; retry deduplicates and count stays server-wide', () async {
    when(() => repo.getTasksPage(status: 'Open', company: null, allOffices: false))
        .thenAnswer((_) async => WorkflowPage([task('A')], nextCursor: '1'));
    var calls = 0;
    when(() => repo.getTasksPage(status: 'Open', company: null, allOffices: false, cursor: '1'))
        .thenAnswer((_) async {
      if (++calls == 1) throw StateError('failed page');
      return WorkflowPage([task('A'), task('B')]);
    });
    final cubit = WorkflowTasksCubit(repo);
    await cubit.load();
    expect(calls, 0);
    await cubit.loadMore();
    expect(cubit.state.tasks.single.id, 'A');
    expect(cubit.state.pageError, isNotNull);
    expect(cubit.state.nextCursor, '1');
    await cubit.loadMore();
    expect(cubit.state.tasks.map((t) => t.id), ['A', 'B']);
    expect(cubit.state.taskCount, 900);
    expect(cubit.state.nextCursor, isNull);
    await cubit.close();
  });

  test('close suppresses pending response', () async {
    final result = Completer<WorkflowPage<WorkflowTask>>();
    when(() => repo.getTasksPage(status: 'Open', company: null, allOffices: false)).thenAnswer((_) => result.future);
    final cubit = WorkflowTasksCubit(repo);
    final load = cubit.load();
    await cubit.close();
    result.complete(WorkflowPage([task('A')]));
    await load;
  });

  test('concurrent next-page calls coalesce and refresh invalidates the old page', () async {
    var loads = 0;
    final oldPage = Completer<WorkflowPage<WorkflowTask>>();
    when(() => repo.getTasksPage(status: 'Open', company: null, allOffices: false))
        .thenAnswer((_) async => WorkflowPage([task(++loads == 1 ? 'A' : 'B')], nextCursor: '1'));
    when(() => repo.getTasksPage(status: 'Open', company: null, allOffices: false, cursor: '1'))
        .thenAnswer((_) => oldPage.future);
    final cubit = WorkflowTasksCubit(repo);
    await cubit.load();
    final pending = cubit.loadMore();
    await cubit.loadMore();
    verify(() => repo.getTasksPage(status: 'Open', company: null, allOffices: false, cursor: '1')).called(1);
    await cubit.load();
    oldPage.complete(WorkflowPage([task('OLD')]));
    await pending;
    expect(cubit.state.tasks.single.id, 'B');
    expect(cubit.state.nextCursor, '1');
    await cubit.close();
  });
}
