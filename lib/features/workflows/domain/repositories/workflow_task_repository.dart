import '../entities/workflow_task.dart';

class WorkflowPage<T> {
  const WorkflowPage(this.items, {this.nextCursor, this.total, this.counts, this.documentTypes = const {}, this.documentModules = const {}});
  final List<T> items;
  final String? nextCursor;
  final int? total;
  final Map<String, int>? counts;
  final Map<String, String> documentTypes, documentModules;
}

abstract interface class WorkflowPagedRepository {
  Future<WorkflowPage<WorkflowTask>> getTasksPage({String status = 'Open',
    String? company, bool allOffices = false, String cursor = '0', String query = '',
    bool cartableCounts = false, String? documentType, String? sortOrder, String? view, Map<String, String> filters = const {}});
  Future<WorkflowPage<WorkflowInstanceSummary>> getInstancesPage({String? status,
    String cursor = '0', String? company, bool allOffices = false, String query = '',
    String? documentType, String? sortOrder, String? view, Map<String, String> filters = const {}});
}

/// Optional capability for repositories that fetch every server page.
abstract interface class CompleteWorkflowLists {
  bool get listsAreComplete;
}

/// Optional capability for repositories that can fetch many instance summaries
/// in one call (the cartable's "missing summaries" batch, PA-032).
///
/// Inaccessible or missing names are omitted from the result, never an error.
/// Implementations must fall back to per-instance fetches when the server does
/// not have the batch method, so the cartable keeps working against an older
/// server.
abstract interface class WorkflowInstanceSummariesRepository {
  Future<List<WorkflowInstanceSummary>> getInstanceSummaries(List<String> names);
}

abstract interface class WorkflowTaskRepository {
  bool get isOfflinePreview;
  /// The user's tasks. [company] scopes to one office; [allOffices] covers
  /// every permitted office; neither covers every permitted office (the
  /// server's backward-compatible default). The offline preview ignores both.
  Future<List<WorkflowTask>> getMyTasks(
      {String status = 'Open',
      String? company,
      bool allOffices = false});
  Future<List<WorkflowInstanceSummary>> getMyInstances({String? status});
  Future<WorkflowInstanceDetail> getInstance(String instance);
  Future<WorkflowTaskDetail> getTask(String task);
  Future<void> saveDraft(String task, Map<String, dynamic> values);
  Future<String> uploadAttachment({
    required String task,
    required String filename,
    required List<int> bytes,
  });
  Future<void> completeTask({
    required String task,
    required String action,
    String? comment,
    Map<String, dynamic> response = const {},
  });
}

/// Optional capability for repositories that can report the server's count of
/// the user's open, actionable tasks without fetching the rows.
///
/// The count comes from the same shared open-task rule the cartable list and
/// the home `my_open_tasks` figure use, so the home card, the cartable and the
/// «نیازمند اقدام من» page all read one number for the same office scope.
abstract interface class WorkflowTaskCounts {
  Future<int> getMyTaskCount({String? company, bool allOffices = false});
}

/// Additive capability; existing task repositories and preview fakes stay valid.
abstract interface class WorkflowHistoryRepository {
  Future<WorkflowInstanceDetail> getInstanceHistory(String instance, String cursor);
}
