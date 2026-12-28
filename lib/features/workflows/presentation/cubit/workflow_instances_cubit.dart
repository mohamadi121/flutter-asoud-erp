import '../../../../core/network/api_exception.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/workflow_task.dart';
import '../../domain/repositories/workflow_task_repository.dart';
import '../../../../core/utils/failure_message.dart';

enum WorkflowInstancesStatus { loading, ready, failure }

class WorkflowInstancesState extends Equatable {
  const WorkflowInstancesState({
    this.status = WorkflowInstancesStatus.loading,
    this.instances = const [],
    this.offline = false,
    this.message,
    this.nextCursor,
    this.loadingMore = false,
    this.pageError,
  });
  final WorkflowInstancesStatus status;
  final List<WorkflowInstanceSummary> instances;
  final bool offline;
  final String? message;
  final String? nextCursor;
  final bool loadingMore;
  final String? pageError;
  @override
  List<Object?> get props => [status, instances, offline, message, nextCursor, loadingMore, pageError];
}

class WorkflowInstancesCubit extends Cubit<WorkflowInstancesState> {
  WorkflowInstancesCubit(this._repository, {this.company, this.allOffices = false})
      : super(const WorkflowInstancesState());
  final WorkflowTaskRepository _repository;
  final String? company;
  final bool allOffices;
  int _generation = 0;
  final _cursors = <String>{};
  bool _active(int generation) => !isClosed && generation == _generation;

  Future<void> load() async {
    if (isClosed) return;
    final generation = ++_generation;
    _cursors.clear();
    emit(const WorkflowInstancesState());
    try {
      final repository = _repository;
      final page = repository is WorkflowPagedRepository
          ? await (repository as WorkflowPagedRepository).getInstancesPage(company: company, allOffices: allOffices)
          : WorkflowPage(await repository.getMyInstances());
      if (!_active(generation)) return;
      _cursors.add('0');
      emit(WorkflowInstancesState(
        status: WorkflowInstancesStatus.ready,
        instances: {for (final item in page.items) item.id: item}.values.toList(),
        nextCursor: page.nextCursor,
        offline: _repository.isOfflinePreview,
      ));
    } catch (error) {
      if (!_active(generation)) return;
      emit(WorkflowInstancesState(
        status: WorkflowInstancesStatus.failure,
        message: failureMessage(error),
      ));
    }
  }
  Future<void> loadMore() async {
    final repository = _repository;
    final cursor = state.nextCursor;
    if (isClosed || state.loadingMore || state.status != WorkflowInstancesStatus.ready ||
        cursor == null || repository is! WorkflowPagedRepository) { return; }
    final generation = _generation;
    void update({bool loading = false, String? error, List<WorkflowInstanceSummary>? items,
        String? next, bool replaceCursor = false}) {
      emit(WorkflowInstancesState(status: WorkflowInstancesStatus.ready,
        instances: items ?? state.instances, offline: state.offline,
        nextCursor: replaceCursor ? next : state.nextCursor,
        loadingMore: loading, pageError: error));
    }
    update(loading: true);
    try {
      if (_cursors.contains(cursor)) throw const ApiException.protocol();
      final page = await (repository as WorkflowPagedRepository).getInstancesPage(cursor: cursor, company: company, allOffices: allOffices);
      if (!_active(generation)) return;
      _cursors.add(cursor);
      if (page.nextCursor != null && _cursors.contains(page.nextCursor)) throw const ApiException.protocol();
      update(items: {for (final item in [...state.instances, ...page.items]) item.id: item}.values.toList(),
        next: page.nextCursor, replaceCursor: true);
    } catch (error) {
      if (_active(generation)) {
        _cursors.remove(cursor);
        if (error is ApiException && {ApiFailureKind.forbidden, ApiFailureKind.unauthenticated,
            ApiFailureKind.conflict}.contains(error.kind)) {
          ++_generation;
          emit(WorkflowInstancesState(status: WorkflowInstancesStatus.failure, message: failureMessage(error)));
          return;
        }
        update(error: failureMessage(error));
      }
    }
  }

}
