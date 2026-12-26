import 'dart:async';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/workflows/data/repositories/workflow_start_execution_repository.dart';
import 'package:asoud_erp/features/workflows/data/workflow_action_repository.dart';
import 'package:asoud_erp/features/workflows/data/workflow_mutation_attempts.dart';
import 'package:asoud_erp/features/workflows/domain/entities/workflow_task.dart';
import 'package:asoud_erp/features/workflows/domain/repositories/workflow_task_repository.dart';
import 'package:asoud_erp/features/workflows/presentation/cubit/workflow_tasks_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements FrappeApiClient {}

class _PagedRepository extends Mock implements WorkflowTaskRepository, WorkflowTaskPages {}
WorkflowTask row(String id) => WorkflowTask(id: id, instance: 'I', stage: 'S', title: id, status: 'Open');

void main() {
  test('manual start retry retains ID and a deliberate new start renews it', () async {
    final client = _Client();
    final ids = <String>[];
    when(() => client.callMethod(any(), data: any(named: 'data'))).thenAnswer((inv) async {
      ids.add((inv.namedArguments[#data] as Map)['request_id'] as String);
      if (ids.length == 1) throw const ApiException(kind: ApiFailureKind.timeout, message: 'timeout');
      return {'message': {'ok': true, 'data': {'name': 'I'}}};
    });
    final repo = WorkflowStartExecutionRepository(client);
    Future<String> start() => repo.start(definition: 'D', subject: 'subject', reason: 'reason');
    await expectLater(start(), throwsA(isA<ApiException>()));
    expect(await start(), 'I');
    expect(await start(), 'I');
    expect(ids[0], ids[1]);
    expect(ids[2], isNot(ids[1]));
  });

  for (final action in ['Follow Up', 'Blocked']) {
    test('$action retry is one operation but a new intentional report is independent', () async {
      final client = _Client();
      final ids = <String>[];
      when(() => client.callMethod(any(), data: any(named: 'data'))).thenAnswer((inv) async {
        ids.add((inv.namedArguments[#data] as Map)['request_id'] as String);
        if (ids.length == 1) throw const ApiException(kind: ApiFailureKind.timeout, message: 'timeout');
        return {'message': {'ok': true, 'data': {'task': 'T', 'saved': true}}};
      });
      final repo = WorkflowActionRepository(client, 'A', 'T', uploads: false);
      Future<void> send() => repo.perform(action, {'action_note': 'note'});
      await expectLater(send(), throwsA(isA<ApiException>()));
      await send();
      await send();
      expect(ids[0], ids[1]);
      expect(ids[2], isNot(ids[1]));
    });
  }

  test('mutation retries canonical payload, coalesces in flight and renews after success', () async {
    final attempts = WorkflowMutationAttempts();
    final ids = <String>[];
    var calls = 0;
    final gate = Completer<String>();
    Future<String> send(Map<String, dynamic> data) async {
      ids.add(data['request_id'] as String);
      if (++calls == 1) throw const ApiException(kind: ApiFailureKind.timeout, message: 'timeout');
      return gate.future;
    }
    await expectLater(attempts.run('start', {'b': 2, 'a': 1}, send), throwsA(isA<ApiException>()));
    final retry = attempts.run('start', {'a': 1, 'b': 2}, send);
    final concurrent = attempts.run('start', {'b': 2, 'a': 1}, send);
    gate.complete('instance');
    expect(await retry, 'instance');
    expect(await concurrent, 'instance');
    expect(calls, 2);
    expect(ids[0], ids[1]);
    await attempts.run('start', {'a': 1, 'b': 2}, send);
    expect(ids.last, isNot(ids.first));
  });

  for (final staleError in [false, true]) {
    test('new office wins over stale ${staleError ? 'error' : 'success'}', () async {
      final repo = _PagedRepository();
      when(() => repo.isOfflinePreview).thenReturn(false);
      final old = Completer<WorkflowPage<WorkflowTask>>();
      when(() => repo.getTaskPage(status: 'Open', company: 'A', allOffices: false)).thenAnswer((_) => old.future);
      when(() => repo.getTaskPage(status: 'Open', company: 'B', allOffices: false)).thenAnswer((_) async => WorkflowPage([row('B')], total: 40));
      final cubit = WorkflowTasksCubit(repo);
      addTearDown(cubit.close);
      final first = cubit.load('Open', 'A');
      await cubit.load('Open', 'B');
      if (staleError) { old.completeError(StateError('old')); }
      else { old.complete(WorkflowPage([row('A')], total: 2)); }
      await first;
      expect(cubit.state.company, 'B');
      expect(cubit.state.tasks.single.id, 'B');
      expect(cubit.state.taskCount, 40);
    });
  }

  test('next-page error preserves rows, retries only cursor and deduplicates', () async {
    final repo = _PagedRepository();
    when(() => repo.isOfflinePreview).thenReturn(false);
    when(() => repo.getTaskPage(status: 'Open', company: 'A', allOffices: false)).thenAnswer((_) async => WorkflowPage([row('1')], nextCursor: '200', total: 500));
    var nextCalls = 0;
    final gate = Completer<WorkflowPage<WorkflowTask>>();
    when(() => repo.getTaskPage(status: 'Open', company: 'A', allOffices: false, cursor: '200')).thenAnswer((_) async {
      if (++nextCalls == 1) throw StateError('page failed');
      return gate.future;
    });
    final cubit = WorkflowTasksCubit(repo);
    addTearDown(cubit.close);
    await cubit.load('Open', 'A');
    await cubit.loadMore();
    expect(cubit.state.tasks.single.id, '1');
    expect(cubit.state.pageError, isNotNull);
    final retry = cubit.loadMore();
    await cubit.loadMore();
    gate.complete(WorkflowPage([row('1'), row('2')], total: 500));
    await retry;
    expect(cubit.state.tasks.map((t) => t.id), ['1', '2']);
    expect(cubit.state.taskCount, 500);
    expect(nextCalls, 2);
    verify(() => repo.getTaskPage(status: 'Open', company: 'A', allOffices: false)).called(1);
  });

  test('closing cubit suppresses pending response', () async {
    final repo = _PagedRepository();
    final gate = Completer<WorkflowPage<WorkflowTask>>();
    when(() => repo.getTaskPage(status: 'Open', company: null, allOffices: false)).thenAnswer((_) => gate.future);
    final cubit = WorkflowTasksCubit(repo);
    final load = cubit.load();
    await cubit.close();
    gate.complete(WorkflowPage([row('late')]));
    await load;
  });
}
