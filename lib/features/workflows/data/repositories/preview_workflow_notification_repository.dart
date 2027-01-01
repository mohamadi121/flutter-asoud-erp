import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/workflow_notification.dart';
import '../../domain/repositories/workflow_notification_repository.dart';
import '../demo/task_notification_demo_data.dart';

class PreviewWorkflowNotificationRepository
    implements WorkflowNotificationRepository, WorkflowNotificationPages, WorkflowNotificationWindowPages, WorkflowNotificationBulkRead {
  PreviewWorkflowNotificationRepository(this._remote, {required this.isPreview});
  final bool Function() isPreview;
  final WorkflowNotificationRepository _remote;
  static const _readKey = 'asoud.preview.workflow_notifications.read';

  @override
  bool get isOfflinePreview => isPreview();

  @override
  Future<List<WorkflowNotification>> getNotifications(
      {bool unreadOnly = false}) async {
    if (!isPreview()) return _remote.getNotifications(unreadOnly: unreadOnly);
    final read = (await SharedPreferences.getInstance())
            .getStringList(_readKey)
            ?.toSet() ??
        <String>{};
    return demoNotifications()
        .map((item) => item.copyWith(isRead: read.contains(item.id)))
        .where((item) => !unreadOnly || !item.isRead)
        .toList(growable: false);
  }

  @override
  Future<WorkflowNotificationPage> getPage({bool unreadOnly = false, String? cursor}) async {
    if (!isPreview() && _remote is WorkflowNotificationPages) {
      return (_remote as WorkflowNotificationPages).getPage(unreadOnly: unreadOnly, cursor: cursor);
    }
    final all = await getNotifications();
    return WorkflowNotificationPage(all.where((row) => !unreadOnly || !row.isRead).toList(),
      unread: all.where((row) => !row.isRead).length);
  }

  @override
  Future<WorkflowNotificationPage> getWindow(
      {bool unreadOnly = false, String? cursor, required int pageSize}) {
    if (!isPreview() && _remote is WorkflowNotificationWindowPages) {
      return (_remote as WorkflowNotificationWindowPages).getWindow(
          unreadOnly: unreadOnly, cursor: cursor, pageSize: pageSize);
    }
    return getPage(unreadOnly: unreadOnly, cursor: cursor);
  }

  @override
  bool get supportsBulkRead => !isPreview() && _remote is WorkflowNotificationBulkRead &&
      (_remote as WorkflowNotificationBulkRead).supportsBulkRead;

  @override
  Future<WorkflowNotificationReadBatch> markReadBatch({String? cutoff, String? cursor}) {
    if (!supportsBulkRead) throw StateError('خواندن گروهی در این نشست در دسترس نیست.');
    return (_remote as WorkflowNotificationBulkRead).markReadBatch(cutoff: cutoff, cursor: cursor);
  }

  @override
  Future<void> markRead(String notification) async {
    if (!isPreview()) {
      await _remote.markRead(notification);
      return;
    }
    if (!demoNotifications().any((item) => item.id == notification)) return;
    final preferences = await SharedPreferences.getInstance();
    if (!isPreview()) return;
    final read = preferences.getStringList(_readKey)?.toSet() ?? <String>{};
    read.add(notification);
    await preferences.setStringList(_readKey, read.toList());
  }

}

