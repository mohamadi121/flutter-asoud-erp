import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/workflow_task.dart';
import '../../domain/repositories/workflow_task_repository.dart';
import '../../../../core/utils/failure_message.dart';

enum WorkflowTasksStatus { loading, ready, saving, failure }

class WorkflowTasksState extends Equatable {
  const WorkflowTasksState({
    this.status = WorkflowTasksStatus.loading,
    this.tasks = const [],
    this.offline = false,
    this.filter = 'Open',
    this.company,
    this.allOffices = false,
    this.taskCount,
    this.message,
    this.nextCursor,
    this.loadingMore = false,
    this.pageError,
  });
  final WorkflowTasksStatus status;
  final List<WorkflowTask> tasks;
  final bool offline;
  final String filter;

  /// The office the list is scoped to; `null` with [allOffices] false means
  /// every permitted office (the server default).
  final String? company;
  final bool allOffices;

  /// The server's count of open, actionable tasks for this scope, read from
  /// the same shared rule the home `my_open_tasks` and the cartable use.
  /// `null` while loading or when the repository cannot report it.
  final int? taskCount;
  final String? message;
  final String? nextCursor;
  final bool loadingMore;
  final String? pageError;
  @override
  List<Object?> get props =>
      [status, tasks, offline, filter, company, allOffices, taskCount, message, nextCursor, loadingMore, pageError];
}

class WorkflowTasksCubit extends Cubit<WorkflowTasksState> {
  WorkflowTasksCubit(this._repository) : super(const WorkflowTasksState());
  final WorkflowTaskRepository _repository;
  int _generation = 0;
  bool _current(int generation) => !isClosed && generation == _generation;

  Future<void> load([String? filter, String? company, bool allOffices = false]) async {
    if (isClosed) return;
    final generation = ++_generation;
    final selected = filter ?? state.filter;
    // A new scope (office or all-offices) starts from an empty list so the
    // previous office's rows and counts never linger while the new one loads.
    final scopeChanged =
        company != state.company || allOffices != state.allOffices;
    emit(WorkflowTasksState(
      filter: selected,
      company: company,
      allOffices: allOffices,
      tasks: scopeChanged ? const [] : state.tasks,
    ));
    try {
      final repository = _repository;
      final page = repository is WorkflowTaskPages
          ? await (repository as WorkflowTaskPages).getTaskPage(
              status: selected, company: company, allOffices: allOffices)
          : WorkflowPage(await repository.getMyTasks(
              status: selected, company: company, allOffices: allOffices));
      if (!_current(generation)) return;
      final tasks = await _withSubjects(page.items);
      if (!_current(generation)) return;
      final count = selected == 'Open' ? (page.total ?? await _count(company, allOffices)) : null;
      if (!_current(generation)) return;
      emit(WorkflowTasksState(
        status: WorkflowTasksStatus.ready,
        tasks: tasks,
        nextCursor: page.nextCursor,
        offline: _repository.isOfflinePreview,
        filter: selected,
        company: company,
        allOffices: allOffices,
        taskCount: count,
      ));
    } catch (error) {
      if (!_current(generation)) return;
      emit(WorkflowTasksState(
          status: WorkflowTasksStatus.failure,
          filter: selected,
          company: company,
          allOffices: allOffices,
          message: failureMessage(error)));
    }
  }

  Future<void> loadMore() async {
    final previous = state;
    final repository = _repository;
    if (isClosed || previous.loadingMore || previous.nextCursor == null ||
        previous.status != WorkflowTasksStatus.ready || repository is! WorkflowTaskPages) { return; }
    final generation = _generation;
    void publish({List<WorkflowTask>? tasks, String? cursor, bool busy = false, String? error}) {
      if (!_current(generation)) return;
      emit(WorkflowTasksState(status: WorkflowTasksStatus.ready,
          tasks: tasks ?? previous.tasks, offline: previous.offline,
          filter: previous.filter, company: previous.company,
          allOffices: previous.allOffices, taskCount: previous.taskCount,
          nextCursor: cursor, loadingMore: busy, pageError: error));
    }
    publish(cursor: previous.nextCursor, busy: true);
    try {
      final page = await (repository as WorkflowTaskPages).getTaskPage(
          status: previous.filter, company: previous.company,
          allOffices: previous.allOffices, cursor: previous.nextCursor);
      if (!_current(generation)) return;
      final tasks = await _withSubjects(page.items);
      if (!_current(generation)) return;
      final merged = {for (final task in previous.tasks) task.id: task};
      for (final task in tasks) { merged[task.id] = task; }
      publish(tasks: merged.values.toList(), cursor: page.nextCursor);
    } catch (error) {
      publish(cursor: previous.nextCursor, error: failureMessage(error));
    }
  }

  /// The shared open-task count for the scope, when the repository reports it.
  /// A count failure must not hide the list, so it degrades to `null`.
  Future<int?> _count(String? company, bool allOffices) async {
    final repository = _repository;
    if (repository is! WorkflowTaskCounts) return null;
    try {
      final count = await (repository as WorkflowTaskCounts)
          .getMyTaskCount(company: company, allOffices: allOffices);
      return count;
    } catch (_) {
      return null;
    }
  }

  /// The task list does not carry the instance subject, so resolve it in one
  /// batch call for the cards. A failure here must not hide the tasks: the
  /// list is shown and the cards fall back to the instance id.
  Future<List<WorkflowTask>> _withSubjects(List<WorkflowTask> tasks) async {
    final repository = _repository;
    if (repository is! WorkflowInstanceSummariesRepository) return tasks;
    final summariesRepository = repository as WorkflowInstanceSummariesRepository;
    final names = tasks
        .map((task) => task.instance)
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (names.isEmpty) return tasks;
    try {
      final summaries = await summariesRepository.getInstanceSummaries(names);
      final subjects = {for (final item in summaries) item.id: item.subject};
      return [
        for (final task in tasks)
          subjects.containsKey(task.instance)
              ? task.copyWith(subject: subjects[task.instance]!)
              : task,
      ];
    } catch (_) {
      return tasks;
    }
  }

  Future<void> complete(WorkflowTask task, String action) async {
    if (isClosed) return;
    final generation = ++_generation;
    emit(WorkflowTasksState(
        status: WorkflowTasksStatus.saving,
        tasks: state.tasks,
        offline: state.offline,
        filter: state.filter,
        company: state.company,
        allOffices: state.allOffices));
    try {
      await _repository.completeTask(task: task.id, action: action);
      if (!_current(generation)) return;
      // Keep the current office scope so the counter and list refresh for the
      // same scope the user is viewing.
      await load(null, state.company, state.allOffices);
    } catch (error) {
      if (!_current(generation)) return;
      emit(WorkflowTasksState(
          status: WorkflowTasksStatus.failure,
          tasks: state.tasks,
          offline: state.offline,
          filter: state.filter,
          company: state.company,
          allOffices: state.allOffices,
          message: failureMessage(error)));
    }
  }
}
