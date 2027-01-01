import '../../../../core/network/frappe_client.dart';
import '../../domain/entities/workflow_notification.dart';
import '../../domain/repositories/workflow_notification_repository.dart';

class FrappeWorkflowNotificationRepository
    implements WorkflowNotificationRepository, WorkflowNotificationPages, WorkflowNotificationWindowPages, WorkflowNotificationBulkRead {
  const FrappeWorkflowNotificationRepository(this._client, {this.company});
  final FrappeApiClient _client;
  final String? company;

  Future<dynamic> _call(String method, {required Map<String, dynamic> data}) async {
    final client = _client;
    final scope = client is FrappeClient ? client.queueContext : null;
    var changed = false;
    final subscription = client.authenticationChanges.listen((_) { changed = true; });
    try {
      final result = await client.callAsoudMethod(method, data: data);
      if (changed || !client.isAuthenticated ||
          (client is FrappeClient && client.queueContext != scope)) {
        throw FrappeClient.queueContextChanged;
      }
      return result;
    } finally { await subscription.cancel(); }
  }

  @override
  bool get isOfflinePreview => false;

  @override
  Future<List<WorkflowNotification>> getNotifications(
      {bool unreadOnly = false}) async {
    final data = await _call(
      'asoud_erp.api.v1.workflow_runtime.list_my_workflow_notifications',
      data: {
        'unread_only': unreadOnly ? 1 : 0,
        if (company != null) 'company': company
      },
    );
    if (data is! List) {
      throw StateError('Invalid workflow notification response');
    }
    return data.whereType<Map>().map((raw) {
      final item = Map<String, dynamic>.from(raw);
      return WorkflowNotification(
        id: item['name']?.toString() ?? '',
        title: item['subject']?.toString() ?? '',
        message: item['email_content']?.toString() ?? '',
        instance: item['document_name']?.toString() ?? '',
        documentType: item['document_type']?.toString() ?? 'ASOUD Workflow Instance',
        target: item['target'] is Map ? Map<String, dynamic>.from(item['target'] as Map) : const {},
        company: item['target'] is Map ? '${item['target']['company'] ?? ''}' : company ?? '',
        isRead: item['read'] == 1 || item['read'] == true,
        createdAt: DateTime.tryParse(item['creation']?.toString() ?? ''),
      );
    }).toList(growable: false);
  }

  @override
  Future<WorkflowNotificationPage> getPage({bool unreadOnly = false, String? cursor}) =>
      _getPage(unreadOnly: unreadOnly, cursor: cursor);

  @override
  Future<WorkflowNotificationPage> getWindow(
      {bool unreadOnly = false, String? cursor, required int pageSize}) =>
      _getPage(unreadOnly: unreadOnly, cursor: cursor, pageSize: pageSize);

  Future<WorkflowNotificationPage> _getPage(
      {required bool unreadOnly, String? cursor, int? pageSize}) async {
    final data = await _call(
      'asoud_erp.api.v1.workflow_runtime.list_my_workflow_notifications', data: {
        'unread_only': unreadOnly ? 1 : 0, 'paged': 1,
        if (company != null && company!.isNotEmpty) 'company': company,
        if (cursor != null) 'cursor': cursor,
        if (pageSize != null) 'page_size': pageSize,
      });
    if (data is! Map || data['items'] is! List || data['unread'] is! num) {
      throw StateError('پاسخ اعلان‌ها معتبر نیست.');
    }
    final items = (data['items'] as List).whereType<Map>().map((item) => WorkflowNotification(
      id: item['name']?.toString() ?? '', title: item['subject']?.toString() ?? '',
      message: item['email_content']?.toString() ?? '', instance: item['document_name']?.toString() ?? '',
        documentType: item['document_type']?.toString() ?? 'ASOUD Workflow Instance',
        target: item['target'] is Map ? Map<String, dynamic>.from(item['target'] as Map) : const {},
        company: item['target'] is Map ? '${item['target']['company'] ?? ''}' : company ?? '',
      isRead: item['read'] == 1 || item['read'] == true,
      createdAt: DateTime.tryParse(item['creation']?.toString() ?? ''),
    )).toList();
    return WorkflowNotificationPage(items, nextCursor: data['next_cursor'] as String?,
      unread: (data['unread'] as num).toInt());
  }

  @override
  Future<void> markRead(String notification) => _call(
        'asoud_erp.api.v1.workflow_runtime.mark_workflow_notification_read',
        data: {'notification': notification, if (company != null) 'company': company},
      );
  @override
  bool get supportsBulkRead => true;

  @override
  Future<WorkflowNotificationReadBatch> markReadBatch({String? cutoff, String? cursor}) async {
    final data = await _call(
      'asoud_erp.api.v1.workflow_runtime.mark_all_workflow_notifications_read', data: {
        'company': company, if (cutoff != null) 'cutoff': cutoff,
        if (cursor != null) 'cursor': cursor,
      });
    if (data is! Map || data['cutoff'] is! String) {
      throw StateError('پاسخ ثبت خوانده‌شدن اعلان‌ها معتبر نیست.');
    }
    return WorkflowNotificationReadBatch(cutoff: data['cutoff'] as String,
      nextCursor: data['next_cursor'] as String?);
  }
}
