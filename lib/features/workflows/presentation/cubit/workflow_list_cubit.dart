import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/utils/failure_message.dart';
import '../../domain/entities/workflow_definition.dart';
import '../../domain/repositories/workflow_repository.dart';
import '../../domain/repositories/workflow_task_repository.dart';

part 'workflow_list_state.dart';

class WorkflowListCubit extends Cubit<WorkflowListState> {
  WorkflowListCubit({required this.repository, this.company})
      : super(const WorkflowListState());

  final WorkflowRepository repository;
  final String? company;
  Timer? _searchTimer;
  int _loadGeneration = 0;
  WorkflowDefinitionPages? _pageSource;

  void recordMutation(String id, {WorkflowDefinition? updated}) {
    if (isClosed) return;
    _loadGeneration++;
    emit(state.copyWith(items: [for (final row in state.items)
      if (row.id != id) row
      else if (updated != null && (state.filter == null || updated.status == state.filter)) updated],
      clearMessage: true, resetPaging: true));
  }

  Future<void> load({WorkflowRepository? authoritativeRepository}) async {
    if (isClosed) return;
    final generation = ++_loadGeneration;
    final source = authoritativeRepository ?? repository;
    _pageSource = source is WorkflowDefinitionPages
        ? source as WorkflowDefinitionPages : null;
    emit(state.copyWith(status: WorkflowListLoadStatus.loading, resetPaging: true));
    try {
      final paged = _pageSource;
      final page = paged == null
          ? WorkflowPage(await source.getWorkflows(search: state.search,
              status: state.filter, company: company, orderBy: state.orderBy))
          : await _page(paged, '0');
      if (isClosed || generation != _loadGeneration) return;
      emit(state.copyWith(
        status: WorkflowListLoadStatus.success,
        items: page.items, nextCursor: page.nextCursor, total: page.total,
        offlinePreview: source is OfflinePreviewAware &&
            (source as OfflinePreviewAware).isOfflinePreview,
        clearMessage: true,
      ));
    } catch (error) {
      if (isClosed || generation != _loadGeneration) return;
      emit(state.copyWith(
        status: WorkflowListLoadStatus.failure,
        message: failureMessage(error),
      ));
    }
  }

  Future<WorkflowPage<WorkflowDefinition>> _page(
      WorkflowDefinitionPages source, String cursor) => source.getWorkflowPage(
    search: state.search, status: state.filter, company: company,
    orderBy: state.orderBy, cursor: cursor,
  );

  Future<void> loadMore() async {
    final source = _pageSource;
    final cursor = state.nextCursor;
    if (source == null || cursor == null || state.loadingMore || isClosed) return;
    final generation = _loadGeneration;
    emit(state.copyWith(loadingMore: true, clearPageError: true));
    try {
      final page = await _page(source, cursor);
      if (isClosed || generation != _loadGeneration) return;
      final merged = {for (final item in state.items) item.id: item};
      for (final item in page.items) {
        merged.putIfAbsent(item.id, () => item);
      }
      emit(state.copyWith(items: merged.values.toList(), resetPaging: true,
        nextCursor: page.nextCursor, total: page.total ?? state.total));
    } catch (error) {
      if (isClosed || generation != _loadGeneration) return;
      emit(state.copyWith(loadingMore: false, pageError: failureMessage(error)));
    }
  }

  void search(String value) {
    _searchTimer?.cancel();
    _loadGeneration++;
    emit(state.copyWith(search: value, resetPaging: true));
    _searchTimer = Timer(const Duration(milliseconds: 350), load);
  }

  Future<void> setFilter(WorkflowDefinitionStatus? value) async {
    emit(state.copyWith(filter: value, clearFilter: value == null));
    await load();
  }

  Future<void> setOrder(String value) async {
    emit(state.copyWith(orderBy: value));
    await load();
  }

  @override
  Future<void> close() {
    _searchTimer?.cancel();
    return super.close();
  }
}
