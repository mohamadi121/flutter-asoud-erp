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
