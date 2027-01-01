import 'dart:async';
import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/features/workflows/data/repositories/preview_workflow_notification_repository.dart';
import 'package:asoud_erp/features/workflows/domain/entities/workflow_notification.dart';
import 'package:asoud_erp/features/workflows/domain/repositories/workflow_notification_repository.dart';
import 'package:asoud_erp/features/workflows/presentation/cubit/workflow_notifications_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OfflineRepository implements WorkflowNotificationRepository {
  @override
  bool get isOfflinePreview => false;

  @override
  Future<List<WorkflowNotification>> getNotifications(
          {bool unreadOnly = false}) async =>
      throw const ApiException(
        kind: ApiFailureKind.network,
        message: 'offline',
      );

  @override
  Future<void> markRead(String notification) async => throw const ApiException(
        kind: ApiFailureKind.network,
        message: 'offline',
      );
}

class _BulkRepository implements WorkflowNotificationRepository, WorkflowNotificationBulkRead {
  final calls = <(String?, String?)>[];
  @override
  bool get supportsBulkRead => true;
  @override
  bool get isOfflinePreview => false;
  @override
  Future<List<WorkflowNotification>> getNotifications({bool unreadOnly = false}) async =>
      [WorkflowNotification(id: calls.isEmpty ? 'old' : 'new', title: 'اعلان')];
  @override
  Future<void> markRead(String notification) async => throw StateError('Expected bounded bulk operation');
  @override
  Future<WorkflowNotificationReadBatch> markReadBatch({String? cutoff, String? cursor}) async {
    calls.add((cutoff, cursor));
    return WorkflowNotificationReadBatch(cutoff: '2026-12-28 10:00:00',
      nextCursor: calls.length == 1 ? 'anchor' : null);
  }
}

class _DeferredRepository extends _OfflineRepository {
  final response = Completer<List<WorkflowNotification>>();
  @override
  Future<List<WorkflowNotification>> getNotifications({bool unreadOnly = false}) => response.future;
}

class _RefreshRepository extends _OfflineRepository implements WorkflowNotificationPages {
  bool refreshing = false;
  final pending = Completer<WorkflowNotificationPage>();
  @override
  Future<WorkflowNotificationPage> getPage({bool unreadOnly = false, String? cursor}) async {
    if (refreshing && cursor == null) return pending.future;
    return WorkflowNotificationPage([WorkflowNotification(id: cursor == null ? 'newer' : 'older',
      title: 'اعلان', createdAt: DateTime(2026, 1, cursor == null ? 2 : 1))],
      unread: 2, nextCursor: cursor == null ? 'older-page' : null);
  }
}

class _EqualTimestampRepository extends _OfflineRepository implements WorkflowNotificationPages {
  final date = DateTime(2026, 1, 2);
  bool refreshing = false;
  final refreshedCursors = <String?>[];

  @override
  Future<WorkflowNotificationPage> getPage({bool unreadOnly = false, String? cursor}) async {
    if (refreshing) refreshedCursors.add(cursor);
    return WorkflowNotificationPage([
      WorkflowNotification(id: cursor == null ? 'z' : 'a', title: 'اعلان', createdAt: date),
    ], unread: 2, nextCursor: cursor == null ? 'older-page' : null);
  }
}

class _WindowRepository extends _OfflineRepository
    implements WorkflowNotificationPages, WorkflowNotificationWindowPages {
  final windowSizes = <int>[];
  final date = DateTime(2026, 1, 2);

  List<WorkflowNotification> rows(int start, int end) => [
    for (var i = start; i > end; i--)
      WorkflowNotification(id: i.toString().padLeft(4, '0'), title: 'اعلان', createdAt: date),
  ];

  @override
  Future<WorkflowNotificationPage> getPage({bool unreadOnly = false, String? cursor}) async =>
      WorkflowNotificationPage(cursor == null ? rows(400, 200) : rows(200, 0),
        unread: 400, nextCursor: cursor == null ? '0201' : null);

  @override
  Future<WorkflowNotificationPage> getWindow(
      {bool unreadOnly = false, String? cursor, required int pageSize}) async {
    windowSizes.add(pageSize);
    return WorkflowNotificationPage(rows(400, 0).where((row) => row.id != '0399').toList(),
      unread: 399);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('refresh retains loaded pages while pending and revalidates the full window', () async {
    final repository = _RefreshRepository();
    final cubit = WorkflowNotificationsCubit(repository);
    await cubit.load();
    await cubit.loadMore();
    repository.refreshing = true;
    final refreshing = cubit.refresh();
    expect(cubit.state.status, WorkflowNotificationsStatus.ready);
    expect(cubit.state.items.map((row) => row.id), ['newer', 'older']);
    expect(cubit.state.busy, isTrue);
    repository.pending.complete(WorkflowNotificationPage([
      WorkflowNotification(id: 'arrival', title: 'جدید', createdAt: DateTime(2026, 1, 3)),
    ], unread: 3, nextCursor: 'older-page'));
    await refreshing;
    expect(cubit.state.items.map((row) => row.id), ['arrival', 'older']);
    expect(cubit.state.unreadCount, 3);
    expect(cubit.state.busy, isFalse);
    await cubit.close();
  });

  test('refresh fetches the loaded window once and removes revoked rows', () async {
    final repository = _WindowRepository();
    final cubit = WorkflowNotificationsCubit(repository);
    await cubit.load();
    await cubit.loadMore();
    expect(cubit.state.items.length, 400);
    await cubit.refresh();
    expect(repository.windowSizes, [400]);
    expect(cubit.state.items.length, 399);
    expect(cubit.state.items.any((row) => row.id == '0399'), isFalse);
    expect(cubit.state.unreadCount, 399);
    expect(cubit.state.nextCursor, isNull);
    await cubit.close();
  });

  test('refresh preserves both pages when timestamps match', () async {
    final repository = _EqualTimestampRepository();
    final cubit = WorkflowNotificationsCubit(repository);
    await cubit.load();
    await cubit.loadMore();
    repository.refreshing = true;
    await cubit.refresh();
    expect(repository.refreshedCursors, [null, 'older-page']);
    expect(cubit.state.items.map((row) => row.id), ['z', 'a']);
    expect(cubit.state.nextCursor, isNull);
    await cubit.close();
  });

  test('bulk read preserves the server cutoff across batches and reloads new arrivals', () async {
    final repository = _BulkRepository();
    final cubit = WorkflowNotificationsCubit(repository);
    await cubit.load();
    await cubit.markAllRead();
    expect(repository.calls, [(null, null), ('2026-12-28 10:00:00', 'anchor')]);
    expect(cubit.state.items.single.id, 'new');
    expect(cubit.state.unreadCount, 1);
    await cubit.close();
  });

  test('an old session response cannot repopulate invalidated notifications', () async {
    final repository = _DeferredRepository();
    final cubit = WorkflowNotificationsCubit(repository);
    final loading = cubit.load();
    cubit.invalidate();
    repository.response.complete([const WorkflowNotification(id: 'old', title: 'محرمانه')]);
    await loading;
    expect(cubit.state.items, isEmpty);
    expect(cubit.state.status, WorkflowNotificationsStatus.failure);
    await cubit.close();
  });

  test('marking read preserves the typed destination', () {
    const item = WorkflowNotification(id: 'event', title: 'تقویم',
      instance: 'EVENT-1', documentType: 'Event', company: 'office',
      target: {'calendar_id': 'reminder-1', 'date': '2026-12-28'});
    final read = item.copyWith(isRead: true);
    expect(read.documentType, 'Event');
    expect(read.instance, 'EVENT-1');
    expect(read.company, 'office');
    expect(read.target['calendar_id'], 'reminder-1');
    expect(read.target['date'], '2026-12-28');
    expect(read.isRead, isTrue);
  });


  test('a real session with a network error does not show demo notifications', () async {
    final repository = PreviewWorkflowNotificationRepository(
      _OfflineRepository(),
      isPreview: () => false,
    );
    final cubit = WorkflowNotificationsCubit(repository);
    await cubit.load();
    expect(cubit.state.status, WorkflowNotificationsStatus.failure);
    expect(cubit.state.offline, isFalse);
    expect(cubit.state.items, isEmpty);
    await cubit.close();
  });

  test('explicit demo renders its local notifications',
      () async {
    final repository = PreviewWorkflowNotificationRepository(
      _OfflineRepository(),
      isPreview: () => true,
    );
    final cubit = WorkflowNotificationsCubit(repository);
    await cubit.load();
    expect(cubit.state.status, WorkflowNotificationsStatus.ready);
    expect(cubit.state.offline, isTrue);
    expect(cubit.state.items, isNotEmpty);
    expect(cubit.state.unreadCount, cubit.state.items.length);
    await cubit.close();
  });

  test('خواندن اعلان آفلاین روی گوشی باقی می‌ماند', () async {
    final repository = PreviewWorkflowNotificationRepository(
      _OfflineRepository(),
      isPreview: () => true,
    );
    final cubit = WorkflowNotificationsCubit(repository);
    await cubit.load();
    final item = cubit.state.items.first;
    await cubit.markRead(item);
    expect(cubit.state.items.first.isRead, isTrue);

    final another = WorkflowNotificationsCubit(
      PreviewWorkflowNotificationRepository(_OfflineRepository(), isPreview: () => true),
    );
    await another.load();
    expect(
        another.state.items.firstWhere((value) => value.id == item.id).isRead,
        isTrue);
    await cubit.close();
    await another.close();
  });
}
