import '../../../../core/network/api_exception.dart';
import '../../../../core/network/frappe_client.dart';
import 'dart:convert';
import '../workflow_mutation_attempts.dart';
import '../../domain/entities/workflow_task.dart';
import '../../domain/entities/workflow_definition.dart';
import '../../domain/repositories/workflow_task_repository.dart';
import '../../domain/repositories/workflow_task_supplementary_repository.dart';

class FrappeWorkflowTaskRepository
    implements
        WorkflowTaskRepository,
        CompleteWorkflowLists,
        WorkflowTaskPages,
        WorkflowTaskSupplementaryRepository,
        WorkflowInstanceSummariesRepository,
        WorkflowTaskCounts {
  FrappeWorkflowTaskRepository(this._client);
  final FrappeClient _client;
  bool _complete = true;

  final _attempts = WorkflowMutationAttempts();

  @override
  bool get isOfflinePreview => false;

  @override
  bool get listsAreComplete => _complete;

  /// The server caps a single batch call at 100 instance names.
  static const _summaryBatchSize = 100;

  @override
  Future<List<WorkflowInstanceSummary>> getInstanceSummaries(
      List<String> names) async {
    final summaries = <String, WorkflowInstanceSummary>{};
    for (var offset = 0; offset < names.length; offset += _summaryBatchSize) {
      final chunk = names.skip(offset).take(_summaryBatchSize).toList();
      try {
        final data = await _client.callAsoudMethod(
          'asoud_erp.api.v1.workflow_runtime.get_workflow_instance_summaries',
          data: {'names': chunk},
        );
        if (data is! List) {
          throw StateError('پاسخ خلاصهٔ گردش‌ها معتبر نیست.');
        }
        for (final raw in data.whereType<Map>()) {
          final summary = _instance(Map<String, dynamic>.from(raw));
          if (summary.id.isNotEmpty) summaries[summary.id] = summary;
        }
      } on ApiException catch (error) {
        // An older server has no batch method: Frappe answers 417 with the raw
        // "Failed to get method" text. Fall back to the per-instance fetch so
        // the cartable still works against the live server.
        if (error.statusCode == 417 &&
            error.message.contains('get_workflow_instance_summaries')) {
          await _fetchSummariesOneByOne(chunk, summaries);
        } else {
          rethrow;
        }
      }
    }
    return summaries.values.toList(growable: false);
  }

  Future<void> _fetchSummariesOneByOne(
      List<String> names, Map<String, WorkflowInstanceSummary> into) async {
    for (final name in names) {
      try {
        final detail = await getInstance(name);
        into[detail.summary.id] = detail.summary;
      } catch (_) {
        // A single unreadable instance must not break the whole cartable; the
        // page already reports the count of unavailable records.
      }
    }
  }

  Future<WorkflowPage<dynamic>> _page(
      String method, Map<String, dynamic> filters, String? cursor) async {
    final response = await _client.callAsoudMethod(method,
        data: {...filters, 'start': cursor ?? '0', 'paged': true});
    if (response is List) {
      _complete = false;
      return WorkflowPage(response);
    }
    if (response is! Map || response['items'] is! List) {
      throw StateError('Invalid workflow page');
    }
    final next = response['next_cursor']?.toString();
    if (next != null && (int.tryParse(next) == null ||
        int.parse(next) <= (int.tryParse(cursor ?? '0') ?? 0))) {
      throw StateError('Invalid workflow cursor');
    }
    _complete = next == null;
    return WorkflowPage(response['items'] as List, nextCursor: next,
        total: response['total'] is int ? response['total'] as int : null,
        counts: response['cartable_counts'] is Map
            ? Map<String, int>.from(response['cartable_counts'] as Map) : null);
  }

  @override
  Future<List<WorkflowTask>> getMyTasks({String status = 'Open',
      String? company, bool allOffices = false}) async =>
      (await getTaskPage(status: status, company: company,
          allOffices: allOffices)).items;

  @override
  Future<WorkflowPage<WorkflowTask>> getTaskPage(
      {String status = 'Open',
      String? company,
      bool allOffices = false, String? cursor, String query = ''}) async {
    final page = await _page(
      'asoud_erp.api.v1.workflow_runtime.list_my_workflow_tasks',
      {
        'status': status,
        if (status == 'Open' && cursor == null) 'cartable_counts': true,
        if (query.isNotEmpty) 'query': query,
        if (allOffices) 'all_offices': 1,
        if (!allOffices && company != null && company.isNotEmpty)
          'company': company,
      }, cursor,
    );
    final items = page.items.whereType<Map>().map((raw) {
      final item = Map<String, dynamic>.from(raw);
      return WorkflowTask(
        id: item['name']?.toString() ?? '',
        instance: item['workflow_instance']?.toString() ?? '',
        stage: item['workflow_stage']?.toString() ?? '',
        title: item['task_title']?.toString() ?? '',
        status: item['status']?.toString() ?? '',
        assignedOn: DateTime.tryParse(item['assigned_on']?.toString() ?? ''),
        dueOn: DateTime.tryParse(item['due_on']?.toString() ?? ''),
        reminderSentOn:
            DateTime.tryParse(item['reminder_sent_on']?.toString() ?? ''),
        escalatedOn: DateTime.tryParse(item['escalated_on']?.toString() ?? ''),
        followup: item['followup']?.toString() ?? '',
        action: item['action']?.toString() ?? '',
      );
    }).toList(growable: false);
    return WorkflowPage(items, nextCursor: page.nextCursor, total: page.total, counts: page.counts);
  }

  @override
  Future<int> getMyTaskCount({String? company, bool allOffices = false}) async {
    // One paged call: the server counts the shared open-task rule in SQL and
    // returns it in `meta.total`, so this is the same figure the cartable's
    // `meta.total` and the home `my_open_tasks` report.
    final response = await _client.callMethod(
      'asoud_erp.api.v1.workflow_runtime.list_my_workflow_tasks',
      data: {
        'status': 'Open',
        'start': 0,
        'paged': true,
        if (allOffices) 'all_offices': 1,
        if (!allOffices && company != null && company.isNotEmpty)
          'company': company,
      },
    );
    final envelope = response['message'];
    if (envelope is! Map) throw StateError('پاسخ شمارش کارتابل معتبر نیست.');
    final meta = envelope['meta'];
    if (meta is! Map || meta['total'] is! int) {
      throw StateError('پاسخ شمارش کارتابل معتبر نیست.');
    }
    return meta['total'] as int;
  }

  @override
  Future<List<WorkflowInstanceSummary>> getMyInstances({String? status}) async =>
      (await getInstancePage(status: status)).items;

  @override
  Future<WorkflowPage<WorkflowInstanceSummary>> getInstancePage(
      {String? status, String? cursor, String? company, bool allOffices = false, String query = ''}) async {
    final page = await _page(
      'asoud_erp.api.v1.workflow_runtime.list_my_workflow_instances',
      {if (status != null) 'status': status,
       if (company != null) 'company': company, if (allOffices) 'all_offices': 1,
       if (query.isNotEmpty) 'query': query}, cursor);
    return WorkflowPage(page.items.whereType<Map>()
        .map((raw) => _instance(Map<String, dynamic>.from(raw))).toList(),
        nextCursor: page.nextCursor, total: page.total);
  }

  @override
  Future<WorkflowInstanceDetail> getInstance(String instance) async {
    final data = await _client.callAsoudMethod(
      'asoud_erp.api.v1.workflow_runtime.get_workflow_instance',
      data: {'instance': instance},
    );
    if (data is! Map) throw StateError('Invalid workflow instance detail');
    final item = Map<String, dynamic>.from(data);
    final rawActivities = item['activities'];
    return WorkflowInstanceDetail(
      summary: _instance(item),
      canRestart: item['can_restart'] == true || item['can_restart'] == 1,
      activities: rawActivities is List
          ? rawActivities.whereType<Map>().map(_activity).toList(growable: false)
          : const [],
    );
  }

  Map<String, dynamic> _completeData({
    required String task,
    required String action,
    String? comment,
    Map<String, dynamic> response = const {},
    Map<String, dynamic>? supplementaryValues,
    required String requestId,
  }) =>
      {
        'task': task,
        'action': action,
        if (comment?.trim().isNotEmpty == true) 'comment': comment!.trim(),
        'response': response,
        // The supplementary form travels separately from the decision response.
        if (supplementaryValues != null && supplementaryValues.isNotEmpty)
          'supplementary_values': supplementaryValues,
        'request_id': requestId,
      };

  /// Sends a completion with an idempotent `request_id`. The id is reused when
  /// the previous attempt failed with an unknown outcome (network/timeout) so
  /// the server replays the stored result; a definitive answer (success or a
  /// server refusal) clears it so the next attempt starts fresh.
  Future<void> _sendCompletion({
    required String task,
    required String action,
    String? comment,
    Map<String, dynamic> response = const {},
    Map<String, dynamic>? supplementaryValues,
  }) async {
    final payload = _completeData(task: task, action: action, comment: comment,
      response: response, supplementaryValues: supplementaryValues, requestId: '')
      ..remove('request_id');
    try {
      await _attempts.run('complete', payload, (data) async {
        final result = await _client.callAsoudMethod(
          'asoud_erp.api.v1.workflow_runtime.complete_workflow_task', data: data);
        if (result is! Map || result['task'] != task ||
            (result['action'] != null && result['action'] != action)) {
          throw const ApiException.protocol();
        }
        return result;
      });
    } catch (error) {
      if (WorkflowMutationAttempts.outcomeUnknown(error)) {
        // Refresh authoritative status after an ambiguous response. Never infer
        // success from the task alone: a retry must match the server receipt.
        try {
          await _client.callMethod('asoud_erp.api.v1.workflow_runtime.get_workflow_task',
            data: {'task': task});
        } catch (_) {
          // Still unknown; retain the ID and expose the original failure.
        }
      }
      rethrow;
    }
  }

  @override
  Future<void> completeTask({
    required String task,
    required String action,
    String? comment,
    Map<String, dynamic> response = const {},
  }) =>
      _sendCompletion(
          task: task, action: action, comment: comment, response: response);

  @override
  Future<void> completeTaskWithSupplementary({
    required String task,
    required String action,
    String? comment,
    Map<String, dynamic> response = const {},
    required Map<String, dynamic> supplementaryValues,
  }) =>
      _sendCompletion(
          task: task,
          action: action,
          comment: comment,
          response: response,
          supplementaryValues: supplementaryValues);

  @override
  Future<WorkflowTaskDetail> getTask(String task) async {
    final data = await _client.callAsoudMethod(
      'asoud_erp.api.v1.workflow_runtime.get_workflow_task',
      data: {'task': task},
    );
    if (data is! Map) throw StateError('Invalid task detail response');
    final item = Map<String, dynamic>.from(data);
    final config = item['config'] is Map
        ? Map<String, dynamic>.from(item['config'] as Map)
        : <String, dynamic>{};
    final rawFields = config['form_fields'];
    final rawHistory = item['history'];
    final rawPreviousData = item['previous_data'];
    final document = item['document'] is Map
        ? Map<String, dynamic>.from(item['document'] as Map)
        : const <String, dynamic>{};
    final documentValues = document['values'];
    final taskEntity = WorkflowTask(
      id: item['name']?.toString() ?? '',
      instance: item['workflow_instance']?.toString() ?? '',
      stage: item['workflow_stage']?.toString() ?? '',
      title: item['task_title']?.toString() ?? '',
      status: item['status']?.toString() ?? '',
      action: item['action']?.toString() ?? '',
    );
    return WorkflowTaskDetail(
      task: taskEntity,
      stageType: item['stage_type']?.toString() ?? '',
      fields: rawFields is List
          ? rawFields
              .whereType<Map>()
              .map(WorkflowFormFieldDefinition.fromMap)
              .toList(growable: false)
          : const [],
      actionSchema: item['action_schema'] is Map ? Map<String, dynamic>.from(item['action_schema'] as Map) : const {},
      actionForm: item['action_form']?.toString() ?? '', actionCompany: item['action_company']?.toString() ?? '',
      actionMode: config['result_mode']?.toString() ?? '', requiresClaim: item['requires_claim'] == true,
      allowDraft: item['allow_draft'] != false, allowAddAttachments: item['allow_add_attachments'] == true,
      documentAccess: config['document_access']?.toString() ?? 'Read Only',
      allowReassign: item['allow_reassign'] == true,
      allowOriginalAccess: item['allow_original_access'] != false,
      values: item['action_values'] is Map ? Map<String, dynamic>.from(item['action_values'] as Map) : item['draft'] is Map
          ? Map<String, dynamic>.from(item['draft'] as Map)
          : const {},
      activities: rawHistory is List
          ? rawHistory.whereType<Map>().map(_activity).toList(growable: false)
          : const [],
      allowReject: config['allow_reject'] == true,
      allowReturn: config['allow_return'] == true,
      commentRequired: config['comment_required'] == true,
      activityType: config['activity_type']?.toString() ?? '',
      previousData: rawPreviousData is List
          ? rawPreviousData.whereType<Map>().map((raw) {
              final section = Map<String, dynamic>.from(raw);
              final values = section['values'];
              return WorkflowTaskDataSection(
                title: section['title']?.toString() ?? 'اطلاعات مرحله قبل',
                values: values is List
                    ? values.whereType<Map>().map((rawValue) {
                        final value = Map<String, dynamic>.from(rawValue);
                        return WorkflowTaskDataValue(
                          key: value['key']?.toString() ?? '',
                          label: value['label']?.toString() ?? '',
                          value: value['value'],
                        );
                      }).toList(growable: false)
                    : const [],
              );
            }).toList(growable: false)
          : const [],
      referenceDoctype: document['doctype']?.toString() ?? '',
      referenceName: document['name']?.toString() ?? '',
      requestName: item['request_name']?.toString() ?? '',
      submittedForm: item['submitted_form'] is Map
          ? Map<String, dynamic>.from(item['submitted_form'] as Map) : const {},
      requestCompany: item['request_company']?.toString() ?? '',
      documentValues: documentValues is List
          ? documentValues.whereType<Map>().map((raw) {
              final value = Map<String, dynamic>.from(raw);
              return WorkflowTaskDataValue(
                key: value['key']?.toString() ?? '',
                label: value['label']?.toString() ?? '',
                value: value['value'],
                fieldtype: value['fieldtype']?.toString(),
              );
            }).toList(growable: false)
          : const [],
      requestValues: item['request_values'] is Map
          ? Map<String, dynamic>.from(item['request_values'] as Map)
          : const {},
      supplementaryForm: item['supplementary_form'] is Map
          ? Map<String, dynamic>.from(item['supplementary_form'] as Map)
          : const {},
    );
  }

  @override
  Future<void> saveDraft(String task, Map<String, dynamic> values) async {
    await _client.callAsoudMethod(
      'asoud_erp.api.v1.workflow_runtime.save_workflow_task_draft',
      data: {'task': task, 'response': values},
    );
  }

  @override
  Future<void> saveDraftWithSupplementary(
    String task,
    Map<String, dynamic> values, {
    required Map<String, dynamic> supplementaryValues,
  }) async {
    await _client.callAsoudMethod(
      'asoud_erp.api.v1.workflow_runtime.save_workflow_task_draft',
      data: {
        'task': task,
        'response': values,
        if (supplementaryValues.isNotEmpty)
          'supplementary_values': supplementaryValues,
      },
    );
  }

  @override
  Future<String> uploadAttachment({
    required String task,
    required String filename,
    required List<int> bytes,
  }) async {
    final data = await _client.callAsoudMethod(
      'asoud_erp.api.v1.workflow_runtime.upload_workflow_attachment',
      data: {
        'task': task,
        'filename': filename,
        'content_base64': base64Encode(bytes),
      },
    );
    if (data is! Map) throw StateError('Invalid attachment response');
    return data['file_url']?.toString() ?? '';
  }
}

/// One activity/history row of `get_workflow_instance` or `get_workflow_task`.
/// The additive keys (`actor_name`, `before`, `after`, `labels`) are parsed
/// defensively: an older server omits them and the row falls back to the raw
/// actor and no change lines.
WorkflowTaskActivity _activity(Map<dynamic, dynamic> raw) {
  final value = Map<String, dynamic>.from(raw);
  return WorkflowTaskActivity(
    actor: value['actor']?.toString() ?? '',
    action: value['action']?.toString() ?? '',
    comment: value['comment']?.toString() ?? '',
    createdOn: DateTime.tryParse(value['created_on']?.toString() ?? ''),
    stageTitle: value['stage_title']?.toString() ?? '',
    actorName: value['actor_name']?.toString() ?? '',
    before: value['before'] is Map
        ? Map<String, dynamic>.from(value['before'] as Map)
        : const {},
    after: value['after'] is Map
        ? Map<String, dynamic>.from(value['after'] as Map)
        : const {},
    labels: value['labels'] is Map
        ? {
            for (final entry in (value['labels'] as Map).entries)
              '${entry.key}': '${entry.value}'
          }
        : const {},
  );
}

WorkflowInstanceSummary _instance(Map<String, dynamic> item) =>
    WorkflowInstanceSummary(
      id: item['name']?.toString() ?? '',
      subject: item['subject']?.toString() ?? '',
      status: item['status']?.toString() ?? '',
      workflowDefinition: item['workflow_definition']?.toString() ?? '',
      currentStage: item['current_stage']?.toString() ?? '',
      currentStageTitle: item['current_stage_title']?.toString() ?? '',
      currentAssignees: item['current_assignees'] is List
          ? (item['current_assignees'] as List)
              .map((value) => value.toString())
              .toList(growable: false)
          : const [],
      referenceDoctype: item['reference_doctype']?.toString() ?? '',
      referenceName: item['reference_name']?.toString() ?? '',
      startedOn: DateTime.tryParse(item['started_on']?.toString() ?? ''),
      completedOn: DateTime.tryParse(item['completed_on']?.toString() ?? ''),
      endOutcome: item['end_outcome']?.toString() ?? '',
    );
