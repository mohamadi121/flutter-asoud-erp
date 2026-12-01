import 'package:asoud_erp/features/workflows/domain/entities/workflow_task.dart';
import 'package:asoud_erp/features/workflows/domain/repositories/workflow_task_repository.dart';
import 'package:asoud_erp/features/workflows/presentation/cubit/workflow_tasks_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

/// A repository that returns a distinct task per office, so a stale row from
/// the previous office would be visible in the list.
class _OfficeRepository implements WorkflowTaskRepository, WorkflowTaskCounts {
  final Map<String, List<WorkflowTask>> byOffice = {
    'شرکت الف': [
      WorkflowTask(
          id: 'TASK-A',
          instance: 'I-A',
          stage: 'S',
          title: 'بررسی الف',
          status: 'Open'),
    ],
    'شرکت ب': [
      WorkflowTask(
          id: 'TASK-B',
          instance: 'I-B',
          stage: 'S',
          title: 'بررسی ب',
          status: 'Open'),
    ],
  };
  final List<String> requestedCompanies = [];
  final List<bool> requestedAllOffices = [];
  int count = 0;
  final List<String> countCompanies = [];

  @override
  bool get isOfflinePreview => false;

  @override
  Future<int> getMyTaskCount({String? company, bool allOffices = false}) async {
    countCompanies.add(company ?? '');
    return count;
  }

  @override
  Future<List<WorkflowTask>> getMyTasks(
      {String status = 'Open',
      String? company,
      bool allOffices = false}) async {
    requestedCompanies.add(company ?? '');
    requestedAllOffices.add(allOffices);
    if (allOffices) {
      return byOffice.values.expand((list) => list).toList();
    }
    return byOffice[company ?? ''] ?? const [];
  }

  @override
  Future<List<WorkflowInstanceSummary>> getMyInstances({String? status}) async =>
      const [];
  @override
  Future<WorkflowInstanceDetail> getInstance(String instance) async =>
      throw UnimplementedError();
  @override
  Future<WorkflowTaskDetail> getTask(String task) async =>
      throw UnimplementedError();
  @override
  Future<void> saveDraft(String task, Map<String, dynamic> values) async {}
  @override
  Future<String> uploadAttachment(
      {required String task,
      required String filename,
      required List<int> bytes}) async =>
      '';
  @override
  Future<void> completeTask(
      {required String task,
      required String action,
      String? comment,
      Map<String, dynamic> response = const {}}) async {}
}

void main() {
  test('switching office clears the previous office rows before loading',
      () async {
    final repository = _OfficeRepository();
    final cubit = WorkflowTasksCubit(repository);
    await cubit.load(null, 'شرکت الف');
    expect(cubit.state.tasks.map((t) => t.id), ['TASK-A']);
    expect(cubit.state.company, 'شرکت الف');

    // Switch to the second office.
    await cubit.load(null, 'شرکت ب');
    expect(cubit.state.tasks.map((t) => t.id), ['TASK-B']);
    expect(cubit.state.company, 'شرکت ب');
    // The repository was asked for the new office, not the old one.
    expect(repository.requestedCompanies.last, 'شرکت ب');
    await cubit.close();
  });

  test('switching to all offices reloads with all_offices and no company',
      () async {
    final repository = _OfficeRepository();
    final cubit = WorkflowTasksCubit(repository);
    await cubit.load(null, 'شرکت الف');
    await cubit.load(null, null, true);
    expect(cubit.state.allOffices, isTrue);
    expect(cubit.state.company, isNull);
    expect(cubit.state.tasks.map((t) => t.id).toSet(),
        {'TASK-A', 'TASK-B'});
    expect(repository.requestedCompanies.last, '');
    expect(repository.requestedAllOffices.last, isTrue);
    await cubit.close();
  });

  test('the counter is the shared getMyTaskCount for the scope', () async {
    final repository = _OfficeRepository()..count = 9;
    final cubit = WorkflowTasksCubit(repository);
    await cubit.load(null, 'شرکت الف');
    // The counter is the server's shared count, not the visible list length.
    expect(cubit.state.taskCount, 9);
    expect(repository.countCompanies.last, 'شرکت الف');
    await cubit.close();
  });

  test('a scope change starts from an empty list (no stale rows)', () async {
    final repository = _OfficeRepository();
    final cubit = WorkflowTasksCubit(repository);
    await cubit.load(null, 'شرکت الف');
    expect(cubit.state.tasks, isNotEmpty);

    // Capture the state emitted immediately after the scope change, before the
    // new office's rows arrive: it must be empty, not the previous office's.
    final states = <WorkflowTasksState>[];
    final subscription = cubit.stream.listen(states.add);
    await cubit.load(null, 'شرکت ب');
    await subscription.cancel();
    // The first emission of the new load is the cleared loading state.
    final first = states.firstWhere((s) => s.company == 'شرکت ب');
    expect(first.tasks, isEmpty);
    expect(first.status, WorkflowTasksStatus.loading);
    await cubit.close();
  });
}
