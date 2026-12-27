part of 'workflow_list_cubit.dart';

enum WorkflowListLoadStatus { initial, loading, success, failure }

class WorkflowListState extends Equatable {
  const WorkflowListState({
    this.status = WorkflowListLoadStatus.initial,
    this.items = const [],
    this.search = '',
    this.filter,
    this.orderBy = 'modified desc',
    this.message,
    this.offlinePreview = false,
    this.nextCursor,
    this.total,
    this.loadingMore = false,
    this.pageError,
  });

  final WorkflowListLoadStatus status;
  final List<WorkflowDefinition> items;
  final String search, orderBy;
  final WorkflowDefinitionStatus? filter;
  final String? message;
  final bool offlinePreview;
  final String? nextCursor, pageError;
  final int? total;
  final bool loadingMore;

  WorkflowListState copyWith({
    WorkflowListLoadStatus? status,
    List<WorkflowDefinition>? items,
    String? search,
    WorkflowDefinitionStatus? filter,
    bool clearFilter = false,
    String? orderBy,
    String? message,
    bool clearMessage = false,
    bool? offlinePreview,
    String? nextCursor,
    int? total,
    bool? loadingMore,
    String? pageError,
    bool resetPaging = false,
    bool clearPageError = false,
  }) =>
      WorkflowListState(
        status: status ?? this.status,
        items: items ?? this.items,
        search: search ?? this.search,
        filter: clearFilter ? null : filter ?? this.filter,
        orderBy: orderBy ?? this.orderBy,
        message: clearMessage ? null : message ?? this.message,
        offlinePreview: offlinePreview ?? this.offlinePreview,
        nextCursor: nextCursor ?? (resetPaging ? null : this.nextCursor),
        total: total ?? (resetPaging ? null : this.total),
        loadingMore: loadingMore ?? (!resetPaging && this.loadingMore),
        pageError: pageError ?? (resetPaging || clearPageError ? null : this.pageError),
      );

  @override
  List<Object?> get props =>
      [status, items, search, filter, orderBy, message, offlinePreview,
        nextCursor, total, loadingMore, pageError];
}
