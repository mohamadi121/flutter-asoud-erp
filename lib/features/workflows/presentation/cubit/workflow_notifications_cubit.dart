import '../../../../core/network/api_exception.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/failure_message.dart';
import '../../domain/entities/workflow_notification.dart';
import '../../domain/repositories/workflow_notification_repository.dart';

enum WorkflowNotificationsStatus { loading, ready, failure }

class WorkflowNotificationsState extends Equatable {
  const WorkflowNotificationsState({
    this.status = WorkflowNotificationsStatus.loading,
    this.items = const [],
    this.unreadOnly = false,
    this.offline = false,
    this.message,
    this.nextCursor,
    this.unreadTotal,
    this.busy = false,
  });
  final WorkflowNotificationsStatus status;
  final List<WorkflowNotification> items;
  final bool unreadOnly, offline;
  final String? message;
  final String? nextCursor;
  final int? unreadTotal;
  final bool busy;
  int get unreadCount => unreadTotal ?? items.where((item) => !item.isRead).length;
  @override
  List<Object?> get props => [status, items, unreadOnly, offline, message, nextCursor, unreadTotal, busy];
}

class WorkflowNotificationsCubit extends Cubit<WorkflowNotificationsState> {
  WorkflowNotificationsCubit(this._repository)
      : super(const WorkflowNotificationsState());
  final WorkflowNotificationRepository _repository;
  final _pendingReads = <String>{};
  int _loadGeneration = 0;

  void invalidate() {
    ++_loadGeneration;
    emit(WorkflowNotificationsState(status: WorkflowNotificationsStatus.failure,
      unreadOnly: state.unreadOnly, message: 'نشست یا دسترسی تغییر کرده است؛ دوباره وارد شوید.'));
  }

  bool get canRefresh => !state.busy && _pendingReads.isEmpty &&
      state.status != WorkflowNotificationsStatus.loading;

  Future<void> load({bool? unreadOnly}) async {
    final generation = ++_loadGeneration;
    final filter = unreadOnly ?? state.unreadOnly;
    emit(WorkflowNotificationsState(unreadOnly: filter));
    try {
      final repository = _repository;
      final page = repository is WorkflowNotificationPages
          ? await (repository as WorkflowNotificationPages).getPage(unreadOnly: filter)
          : null;
      final items = page?.items ?? await repository.getNotifications(unreadOnly: filter);
      if (isClosed || generation != _loadGeneration) return;
      emit(WorkflowNotificationsState(
        status: WorkflowNotificationsStatus.ready,
        items: items,
        nextCursor: page?.nextCursor, unreadTotal: page?.unread,
        unreadOnly: filter,
        offline: _repository.isOfflinePreview,
      ));
    } catch (error) {
      if (isClosed || generation != _loadGeneration) return;
      emit(WorkflowNotificationsState(
        status: WorkflowNotificationsStatus.failure,
        unreadOnly: filter,
        message: failureMessage(error),
      ));
    }
  }

  Future<void> refresh() async {
    if (!canRefresh) return;
    if (state.status != WorkflowNotificationsStatus.ready || state.items.isEmpty) {
      await load();
      return;
    }
    final generation = ++_loadGeneration;
    final previous = state;
    final boundary = previous.items.last;
    final oldest = boundary.createdAt;
    emit(WorkflowNotificationsState(status: previous.status, items: previous.items,
      unreadOnly: previous.unreadOnly, offline: previous.offline,
      nextCursor: previous.nextCursor, unreadTotal: previous.unreadTotal, busy: true));
    try {
      final repository = _repository;
      final rows = <String, WorkflowNotification>{};
      String? cursor;
      int? unread;
      final cursors = <String>{};
      do {
        // Revalidate the loaded range with fewer requests, without changing ordinary
        // pagination or retaining any row not freshly authorized by the server.
        final remaining = previous.items.length - rows.length;
        final pageSize = (((remaining + 199) ~/ 200) * 200).clamp(200, 1000).toInt();
        final page = repository is WorkflowNotificationWindowPages && pageSize > 200
            ? await (repository as WorkflowNotificationWindowPages).getWindow(
                unreadOnly: previous.unreadOnly, cursor: cursor, pageSize: pageSize)
            : repository is WorkflowNotificationPages
                ? await (repository as WorkflowNotificationPages).getPage(
                    unreadOnly: previous.unreadOnly, cursor: cursor)
                : null;
        final items = page?.items ?? await repository.getNotifications(unreadOnly: previous.unreadOnly);
        if (isClosed || generation != _loadGeneration) return;
        for (final item in items) { rows[item.id] = item; }
        unread = page?.unread;
        cursor = page?.nextCursor;
        if (cursor != null && !cursors.add(cursor)) throw const ApiException.protocol();
        final reachedBoundary = oldest == null
            ? rows.length >= previous.items.length
            : items.any((item) {
                final date = item.createdAt;
                if (date == null) return false;
                final order = date.compareTo(oldest);
                return order < 0 || (order == 0 && item.id.compareTo(boundary.id) <= 0);
              });
        if (cursor == null || reachedBoundary) break;
      } while (true);
      // Every retained row was freshly authorized; revoked records disappear.
      final items = rows.values.toList()..sort((a, b) {
        final byDate = (b.createdAt ?? DateTime(1970)).compareTo(a.createdAt ?? DateTime(1970));
        return byDate == 0 ? b.id.compareTo(a.id) : byDate;
      });
      emit(WorkflowNotificationsState(status: WorkflowNotificationsStatus.ready,
        items: items, unreadOnly: previous.unreadOnly, offline: previous.offline,
        nextCursor: cursor, unreadTotal: unread));
    } catch (error) {
      if (!isClosed && generation == _loadGeneration) _error(error);
    }
  }

  void _error(Object error) {
    if (isClosed) return;
    final denied = error is ApiException && {
      ApiFailureKind.forbidden, ApiFailureKind.unauthenticated,
    }.contains(error.kind);
    if (denied) ++_loadGeneration;
    emit(WorkflowNotificationsState(
      status: denied ? WorkflowNotificationsStatus.failure : WorkflowNotificationsStatus.ready,
      items: denied ? const [] : state.items, unreadOnly: state.unreadOnly,
      offline: state.offline, message: failureMessage(error),
      nextCursor: denied ? null : state.nextCursor, unreadTotal: denied ? null : state.unreadTotal));
  }

  Future<void> loadMore() async {
    final repository = _repository;
    final cursor = state.nextCursor;
    if (state.busy || _pendingReads.isNotEmpty || cursor == null || repository is! WorkflowNotificationPages) return;
    final generation = _loadGeneration;
    emit(WorkflowNotificationsState(status: state.status, items: state.items,
      unreadOnly: state.unreadOnly, offline: state.offline, nextCursor: cursor,
      unreadTotal: state.unreadTotal, busy: true));
    try {
      final page = await (repository as WorkflowNotificationPages).getPage(unreadOnly: state.unreadOnly, cursor: cursor);
      if (isClosed || generation != _loadGeneration) return;
      if (page.nextCursor == cursor) throw const ApiException.protocol();
      emit(WorkflowNotificationsState(status: WorkflowNotificationsStatus.ready,
        items: {for (final row in [...state.items, ...page.items]) row.id: row}.values.toList(),
        unreadOnly: state.unreadOnly, offline: state.offline,
        nextCursor: page.nextCursor, unreadTotal: page.unread));
    } catch (error) {
      if (!isClosed && generation == _loadGeneration) _error(error);
    }
  }

  Future<bool> markRead(WorkflowNotification item) async {
    if (state.busy) return false;
    if (!_pendingReads.add(item.id)) return false;
    final generation = _loadGeneration;
    try {
      await _repository.markRead(item.id);
      if (isClosed || generation != _loadGeneration || state.status != WorkflowNotificationsStatus.ready) return false;
      emit(WorkflowNotificationsState(status: WorkflowNotificationsStatus.ready,
        items: state.items.map((row) => row.id == item.id ? row.copyWith(isRead: true) : row)
            .where((row) => !state.unreadOnly || !row.isRead).toList(),
        unreadOnly: state.unreadOnly, offline: state.offline, nextCursor: state.nextCursor,
        unreadTotal: state.unreadTotal == null ? null : (state.unreadTotal! - (item.isRead ? 0 : 1)).clamp(0, state.unreadTotal!)));
      return true;
    } catch (error) {
      if (!isClosed && generation == _loadGeneration) _error(error);
      return false;
    } finally { _pendingReads.remove(item.id); }
  }

  Future<void> markAllRead() async {
    if (state.busy || _pendingReads.isNotEmpty || state.status != WorkflowNotificationsStatus.ready) return;
    final generation = _loadGeneration;
    final repository = _repository;
    emit(WorkflowNotificationsState(status: state.status, items: state.items,
      unreadOnly: state.unreadOnly, offline: state.offline, nextCursor: state.nextCursor,
      unreadTotal: state.unreadTotal, busy: true));
    try {
      if (repository is WorkflowNotificationBulkRead &&
          (repository as WorkflowNotificationBulkRead).supportsBulkRead) {
        final bulk = repository as WorkflowNotificationBulkRead;
        String? cutoff, cursor;
        final seen = <String>{};
        do {
          final result = await bulk.markReadBatch(cutoff: cutoff, cursor: cursor);
          if (isClosed || generation != _loadGeneration) return;
          if (cutoff != null && cutoff != result.cutoff) throw const ApiException.protocol();
          cutoff = result.cutoff;
          cursor = result.nextCursor;
          if (cursor != null && !seen.add(cursor)) throw const ApiException.protocol();
        } while (cursor != null);
        await load();
        return;
      }
      String? cursor;
      final seen = <String>{};
      do {
        final page = repository is WorkflowNotificationPages
          ? await (repository as WorkflowNotificationPages).getPage(unreadOnly: true, cursor: cursor)
          : WorkflowNotificationPage(await repository.getNotifications(unreadOnly: true), unread: 0);
        if (isClosed || generation != _loadGeneration) return;
        for (final item in page.items) {
          await repository.markRead(item.id);
          if (isClosed || generation != _loadGeneration) return;
        }
        cursor = page.nextCursor;
        if (cursor != null && !seen.add(cursor)) throw const ApiException.protocol();
      } while (cursor != null);
      await load();
    } catch (error) {
      if (!isClosed && generation == _loadGeneration) _error(error);
    }
  }
}
