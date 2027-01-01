import '../entities/workflow_notification.dart';

abstract interface class WorkflowNotificationRepository {
  bool get isOfflinePreview;
  Future<List<WorkflowNotification>> getNotifications(
      {bool unreadOnly = false});
  Future<void> markRead(String notification);
}

class WorkflowNotificationPage {
  const WorkflowNotificationPage(this.items, {this.nextCursor, required this.unread});
  final List<WorkflowNotification> items;
  final String? nextCursor;
  final int unread;
}

abstract interface class WorkflowNotificationPages {
  Future<WorkflowNotificationPage> getPage({bool unreadOnly = false, String? cursor});
}

/// Optional bounded multi-page refresh without repeated unread-count scans.
abstract interface class WorkflowNotificationWindowPages {
  Future<WorkflowNotificationPage> getWindow(
      {bool unreadOnly = false, String? cursor, required int pageSize});
}

/// Optional online capability; existing repository fakes remain valid.
abstract interface class WorkflowNotificationBulkRead {
  bool get supportsBulkRead;
  Future<WorkflowNotificationReadBatch> markReadBatch({String? cutoff, String? cursor});
}

class WorkflowNotificationReadBatch {
  const WorkflowNotificationReadBatch({required this.cutoff, this.nextCursor});
  final String cutoff;
  final String? nextCursor;
}
