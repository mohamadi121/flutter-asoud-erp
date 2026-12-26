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
  WorkflowInstancesCubit(this._repository)
      : super(const WorkflowInstancesState());
  final WorkflowTaskRepository _repository;
  int _generation = 0;

  Future<void> load({bool more = false}) async {
    if (isClosed || (more && (state.loadingMore || state.nextCursor == null))) return;
    final generation = more ? _generation : ++_generation;
    final previous = state;
    emit(more ? WorkflowInstancesState(status: WorkflowInstancesStatus.ready,
        instances: previous.instances, offline: previous.offline,
        nextCursor: previous.nextCursor, loadingMore: true) : const WorkflowInstancesState());
    try {
      final repository = _repository;
      final page = repository is WorkflowTaskPages
          ? await (repository as WorkflowTaskPages).getInstancePage(cursor: more ? previous.nextCursor : null)
          : WorkflowPage(await repository.getMyInstances());
      if (isClosed || generation != _generation) return;
      final rows = {if (more) for (final item in previous.instances) item.id: item};
      for (final item in page.items) { rows[item.id] = item; }
      emit(WorkflowInstancesState(status: WorkflowInstancesStatus.ready,
          instances: rows.values.toList(), offline: repository.isOfflinePreview,
          nextCursor: page.nextCursor));
    } catch (error) {
      if (isClosed || generation != _generation) return;
      emit(WorkflowInstancesState(status: more ? WorkflowInstancesStatus.ready : WorkflowInstancesStatus.failure,
          instances: more ? previous.instances : const [],
          nextCursor: more ? previous.nextCursor : null,
          pageError: more ? failureMessage(error) : null, message: failureMessage(error)));
    }
  }
}
