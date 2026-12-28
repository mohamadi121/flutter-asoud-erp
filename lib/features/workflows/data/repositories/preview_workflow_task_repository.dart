import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/network/api_exception.dart';
import '../../domain/entities/workflow_definition.dart';
import '../../domain/entities/workflow_task.dart';
import '../../domain/repositories/workflow_task_repository.dart';
import '../../domain/repositories/workflow_task_supplementary_repository.dart';
import '../demo/request_demo_data.dart';
import '../demo/task_notification_demo_data.dart';

class PreviewWorkflowTaskRepository
    implements
        WorkflowTaskRepository,
        WorkflowPagedRepository,
        CompleteWorkflowLists,
        WorkflowTaskSupplementaryRepository,
        WorkflowInstanceSummariesRepository,
        WorkflowTaskCounts, WorkflowHistoryRepository {
  PreviewWorkflowTaskRepository(this._remote);
  static const _storageKey = 'asoud_workflow_offline_tasks_v1';
  static const _demoDoneKey = 'asoud_workflow_demo_done_v1';
  final WorkflowTaskRepository _remote;
  bool _offline = false;

  /// Demo tasks the user already acted on; kept on the device.
  Future<Set<String>> _doneDemoTasks() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getStringList(_demoDoneKey)?.toSet() ?? <String>{};
  }

  /// True while the legacy single-task flow was never touched.
  bool _isFreshSeed(Map<String, dynamic> saved) =>
      (saved['status']?.toString() ?? 'Open') == 'Open' &&
      (saved['current_task']?.toString() ?? 'initial') == 'initial' &&
      (saved['draft'] is! Map || (saved['draft'] as Map).isEmpty) &&
      (saved['history'] is! List || (saved['history'] as List).isEmpty);

  @override
  bool get isOfflinePreview => _offline;

  @override
  bool get listsAreComplete =>
      !_offline &&
      _remote is CompleteWorkflowLists &&
      (_remote as CompleteWorkflowLists).listsAreComplete;

  bool _networkFailure(Object error) =>
      error is ApiException &&
      (error.kind == ApiFailureKind.network ||
          error.kind == ApiFailureKind.timeout);

  Future<Map<String, dynamic>> _read() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_storageKey);
    if (raw != null) return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    final seed = <String, dynamic>{
      'status': 'Open',
      'current_task': 'initial',
      'draft': <String, dynamic>{},
      'history': <dynamic>[],
      'attachments': <String, dynamic>{},
    };
    await preferences.setString(_storageKey, jsonEncode(seed));
    return seed;
  }

  Future<void> _write(Map<String, dynamic> value) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_storageKey, jsonEncode(value));
  }

  WorkflowTask _offlineTask(String status, {String current = 'initial'}) =>
      WorkflowTask(
        id: switch (current) {
          'urgent' => 'WFT-OFFLINE-URGENT',
          'normal' => 'WFT-OFFLINE-NORMAL',
          'correction' => 'WFT-OFFLINE-CORRECTION',
          _ => 'WFT-OFFLINE-001',
        },
        instance: 'WFI-OFFLINE-001',
        stage: switch (current) {
          'urgent' => 'STAGE-OFFLINE-URGENT-APPROVAL',
          'normal' => 'STAGE-OFFLINE-NORMAL-REVIEW',
          'correction' => 'STAGE-OFFLINE-CORRECTION',
          _ => 'STAGE-OFFLINE-DATA-ENTRY',
        },
        title: switch (current) {
          'urgent' => 'تأیید فوری مدیر',
          'normal' => 'بررسی عادی درخواست',
          'correction' => 'اصلاح درخواست خرید',
          _ => 'ثبت درخواست خرید',
        },
        status: status,
        assignedOn: DateTime(2026, 8, 9, 9, 30),
        dueOn: DateTime(2026, 8, 10, 17),
        localOnly: true,
      );

  @override
  Future<WorkflowInstanceDetail> getInstanceHistory(String instance, String cursor) async {
    final remote = _remote;
    if (remote is WorkflowHistoryRepository) {
      return (remote as WorkflowHistoryRepository).getInstanceHistory(instance, cursor);
    }
    throw const ApiException.protocol();
  }

  @override
  Future<WorkflowPage<WorkflowTask>> getTasksPage({String status = 'Open',
      String? company, bool allOffices = false, String cursor = '0', String query = '',
      bool cartableCounts = false, String? documentType, String? sortOrder, String? view, Map<String, String> filters = const {}}) async {
    final remote = _remote;
    if (remote is WorkflowPagedRepository) {
      try {
        final page = await (remote as WorkflowPagedRepository).getTasksPage(
          status: status, company: company, allOffices: allOffices, cursor: cursor,
          query: query, cartableCounts: cartableCounts,
          documentType: documentType, sortOrder: sortOrder, view: view, filters: filters);
        _offline = false;
        return page;
      } catch (error) {
        if (cursor != '0' || !_networkFailure(error)) rethrow;
      }
    }
    return WorkflowPage(await getMyTasks(status: status, company: company, allOffices: allOffices));
  }

  @override
  Future<WorkflowPage<WorkflowInstanceSummary>> getInstancesPage({String? status,
      String cursor = '0', String? company, bool allOffices = false, String query = '',
      String? documentType, String? sortOrder, String? view, Map<String, String> filters = const {}}) async {
    final remote = _remote;
    if (remote is WorkflowPagedRepository) {
      try {
        final page = await (remote as WorkflowPagedRepository).getInstancesPage(
          status: status, cursor: cursor, company: company, allOffices: allOffices,
          query: query, documentType: documentType, sortOrder: sortOrder, view: view, filters: filters);
        _offline = false;
        return page;
      } catch (error) {
        if (cursor != '0' || !_networkFailure(error)) rethrow;
      }
    }
    return WorkflowPage(await getMyInstances(status: status));
  }

  @override
  Future<List<WorkflowTask>> getMyTasks(
      {String status = 'Open',
      String? company,
      bool allOffices = false}) async {
    try {
      final result = await _remote.getMyTasks(
          status: status, company: company, allOffices: allOffices);
      _offline = false;
      return result;
    } catch (error) {
      if (!_networkFailure(error)) rethrow;
      _offline = true;
      final saved = await _read();
      if (_isFreshSeed(saved)) {
        // Fresh preview: demo tasks for the demo user.
        if (status != 'Open') return const [];
        final done = await _doneDemoTasks();
        return demoTasks()
            .where((task) => !done.contains(task.id))
            .toList(growable: false);
      }
      final current = saved['status']?.toString() ?? 'Open';
      final currentTask = saved['current_task']?.toString() ?? 'initial';
      return current == status
          ? [_offlineTask(current, current: currentTask)]
          : const [];
    }
  }

  @override
  Future<int> getMyTaskCount({String? company, bool allOffices = false}) async {
    // Forward to the real server count when the wrapped repository has it.
    // While offline the server is unreachable, so count the (local) list the
    // same way getMyTasks does, keeping the preview's figure consistent.
    final remote = _remote;
    if (remote is WorkflowTaskCounts) {
      try {
        final count = await (remote as WorkflowTaskCounts)
            .getMyTaskCount(company: company, allOffices: allOffices);
        return count;
      } on ApiException catch (error) {
        if (!_networkFailure(error)) rethrow;
      }
    }
    return (await getMyTasks(company: company, allOffices: allOffices)).length;
  }

  @override
  Future<List<WorkflowInstanceSummary>> getMyInstances({String? status}) async {
    try {
      final result = await _remote.getMyInstances(status: status);
      _offline = false;
      return result;
    } catch (error) {
      if (!_networkFailure(error)) rethrow;
      _offline = true;
      final saved = await _read();
      final localStatus = saved['status']?.toString() ?? 'Open';
      final instanceStatus = switch (localStatus) {
        'Rejected' => 'Rejected',
        'Completed' => 'Completed',
        _ => 'Running',
      };
      if (status != null && status != instanceStatus) return const [];
      return [
        WorkflowInstanceSummary(
          id: 'WFI-OFFLINE-001',
          subject: 'درخواست خرید آزمایشی',
          status: instanceStatus,
          currentStage: saved['current_task']?.toString() ?? 'initial',
          currentStageTitle: _offlineTask(localStatus,
                  current: saved['current_task']?.toString() ?? 'initial')
              .title,
          currentAssignees: const ['کاربر محلی'],
          referenceDoctype: 'Material Request',
          referenceName: 'LOCAL-MR-001',
          startedOn: DateTime(2026, 8, 11, 9, 30),
          localOnly: true,
        ),
      ];
    }
  }

  @override
  Future<WorkflowInstanceDetail> getInstance(String instance) async {
    if (!instance.startsWith('WFI-OFFLINE-') && !instance.startsWith('DEMO-WFI-')) {
      final detail = await _remote.getInstance(instance);
      _offline = false;
      return detail;
    }
    if (instance.startsWith('DEMO-WFI-')) {
      _offline = true;
      final timeline = demoInstanceTimeline(instance);
      return WorkflowInstanceDetail(
        summary: WorkflowInstanceSummary(
          id: instance,
          subject: _demoInstanceSubject(instance),
          status: _demoInstanceStatus(instance),
          currentStage: 'demo',
          currentStageTitle: 'در انتظار اقدام شما',
          currentAssignees: const ['کاربر پیش‌نمایش'],
          startedOn: DateTime.now().subtract(const Duration(days: 2)),
          localOnly: true,
        ),
        activities: [
          for (final raw in timeline)
            WorkflowTaskActivity(
              actor: '${raw['actor']}',
              action: '${raw['action']}',
              comment: '${raw['comment']}',
              createdOn: DateTime.tryParse('${raw['created_on']}'),
              stageTitle: '${raw['stage_title']}',
            ),
        ],
      );
    }
    if (!_offline) {
      try {
        return await _remote.getInstance(instance);
      } catch (error) {
        if (!_networkFailure(error)) rethrow;
        _offline = true;
      }
    }
    final summaries = await getMyInstances();
    final saved = await _read();
    final history = saved['history'];
    return WorkflowInstanceDetail(
      summary: summaries.first,
      activities: history is List
          ? history.whereType<Map>().map((raw) {
              final item = Map<String, dynamic>.from(raw);
              return WorkflowTaskActivity(
                actor: item['actor']?.toString() ?? 'کاربر محلی',
                action: item['action']?.toString() ?? '',
                comment: item['comment']?.toString() ?? '',
                createdOn:
                    DateTime.tryParse(item['created_on']?.toString() ?? ''),
              );
            }).toList(growable: false)
          : const [],
    );
  }

  String _demoInstanceSubject(String instance) => switch (instance) {
        'DEMO-WFI-002' => 'خرید لپ‌تاپ برای واحد فروش',
        'DEMO-WFI-003' => 'مأموریت تهران — نمایشگاه',
        'DEMO-WFI-004' => 'تنخواه خرداد واحد فروش',
        'DEMO-WFI-005' => 'خرید ملزومات اداری',
        'DEMO-WFI-007' => 'مأموریت اصفهان — بازدید مشتری',
        'DEMO-WFI-008' => 'تنخواه تیر پروژه نمونه',
        'DEMO-WFI-101' => 'مرخصی استحقاقی تابستان',
        'DEMO-WFI-102' => 'تنخواه خرداد',
        _ => 'درخواست نمایشی',
      };

  String _demoInstanceStatus(String instance) => switch (instance) {
        'DEMO-WFI-003' || 'DEMO-WFI-008' => 'Completed',
        'DEMO-WFI-004' => 'Rejected',
        _ => 'Running',
      };

  @override
  Future<List<WorkflowInstanceSummary>> getInstanceSummaries(
      List<String> names) async {
    final remote = _remote;
    if (remote is WorkflowInstanceSummariesRepository) {
      return (remote as WorkflowInstanceSummariesRepository)
          .getInstanceSummaries(names);
    }
    // A wrapped repository without the batch method still resolves the
    // cartable's missing summaries, one instance at a time.
    final results = <WorkflowInstanceSummary>[];
    for (final name in names) {
      try {
        results.add((await getInstance(name)).summary);
      } catch (_) {
        // Omitted, matching the batch contract for unreadable instances.
      }
    }
    return results;
  }

  @override
  Future<WorkflowTaskDetail> getTask(String task) async {
    if (!task.startsWith('WFT-OFFLINE-') && !task.startsWith('WFT-DEMO-')) {
      final detail = await _remote.getTask(task);
      _offline = false;
      return detail;
    }
    if (task.startsWith('WFT-DEMO-')) {
      _offline = true;
      return demoTaskDetail(task);
    }
    if (!_offline) {
      try {
        return await _remote.getTask(task);
      } catch (error) {
        if (!_networkFailure(error)) rethrow;
        _offline = true;
      }
    }
    final saved = await _read();
    final draft = saved['draft'];
    final history = saved['history'];
    final current = saved['current_task']?.toString() ?? 'initial';
    final initial = current == 'initial' || current == 'correction';
    final previousData = !initial && draft is Map && draft.isNotEmpty
        ? [
            WorkflowTaskDataSection(
              title: 'اطلاعات درخواست ثبت‌شده',
              values: Map<String, dynamic>.from(draft)
                  .entries
                  .where((entry) => entry.key != 'confirmed')
                  .map((entry) => WorkflowTaskDataValue(
                        key: entry.key,
                        label: switch (entry.key) {
                          'request_title' => 'عنوان درخواست',
                          'description' => 'توضیحات',
                          'amount' => 'مبلغ برآوردی',
                          'priority' => 'اولویت',
                          _ => entry.key,
                        },
                        value: entry.value,
                      ))
                  .toList(growable: false),
            ),
          ]
        : const <WorkflowTaskDataSection>[];
    return WorkflowTaskDetail(
      task:
          _offlineTask(saved['status']?.toString() ?? 'Open', current: current),
      stageType: current == 'urgent' ? 'Approval' : 'User Task',
      fields: initial
          ? const [
              WorkflowFormFieldDefinition(
                  key: 'request_title',
                  label: 'عنوان درخواست',
                  type: 'Short Text',
                  required: true),
              WorkflowFormFieldDefinition(
                  key: 'description', label: 'توضیحات', type: 'Long Text'),
              WorkflowFormFieldDefinition(
                  key: 'amount', label: 'مبلغ برآوردی', type: 'Currency'),
              WorkflowFormFieldDefinition(
                  key: 'priority',
                  label: 'اولویت',
                  type: 'Choice',
                  options: ['عادی', 'فوری']),
              WorkflowFormFieldDefinition(
                  key: 'attachment', label: 'پیوست', type: 'Attachment'),
              WorkflowFormFieldDefinition(
                  key: 'confirmed',
                  label: 'اطلاعات را تأیید می‌کنم',
                  type: 'Checkbox',
                  required: true),
            ]
          : const [],
      values: draft is Map ? Map<String, dynamic>.from(draft) : const {},
      activities: history is List
          ? history.whereType<Map>().map((raw) {
              final item = Map<String, dynamic>.from(raw);
              return WorkflowTaskActivity(
                actor: item['actor']?.toString() ?? 'کاربر محلی',
                action: item['action']?.toString() ?? '',
                comment: item['comment']?.toString() ?? '',
                createdOn:
                    DateTime.tryParse(item['created_on']?.toString() ?? ''),
              );
            }).toList(growable: false)
          : const [],
      allowReject: current == 'urgent',
      allowReturn: current == 'urgent' || current == 'normal',
      commentRequired: current == 'urgent',
      activityType: current == 'normal' ? 'Review' : '',
      previousData: previousData,
    );
  }

  @override
  Future<void> saveDraft(String task, Map<String, dynamic> values) async {
    if (!task.startsWith('WFT-OFFLINE-') && !task.startsWith('WFT-DEMO-')) {
      await _remote.saveDraft(task, values);
      return;
    }
    if (!_offline) {
      try {
        await _remote.saveDraft(task, values);
        return;
      } catch (error) {
        if (!_networkFailure(error)) rethrow;
        _offline = true;
      }
    }
    final saved = await _read();
    saved['draft'] = values;
    await _write(saved);
  }

  @override
  Future<void> saveDraftWithSupplementary(
    String task,
    Map<String, dynamic> values, {
    required Map<String, dynamic> supplementaryValues,
  }) async {
    // The supplementary form is a server-side validation; it is never faked
    // locally, so an offline preview must not pretend it was saved.
    final remote = _remote;
    if (!_offline && remote is WorkflowTaskSupplementaryRepository) {
      await (remote as WorkflowTaskSupplementaryRepository)
          .saveDraftWithSupplementary(task, values,
              supplementaryValues: supplementaryValues);
      return;
    }
    throw _supplementaryOffline();
  }

  @override
  Future<void> completeTaskWithSupplementary({
    required String task,
    required String action,
    String? comment,
    Map<String, dynamic> response = const {},
    required Map<String, dynamic> supplementaryValues,
  }) async {
    final remote = _remote;
    if (!_offline && remote is WorkflowTaskSupplementaryRepository) {
      await (remote as WorkflowTaskSupplementaryRepository)
          .completeTaskWithSupplementary(
        task: task,
        action: action,
        comment: comment,
        response: response,
        supplementaryValues: supplementaryValues,
      );
      return;
    }
    throw _supplementaryOffline();
  }

  /// The supplementary form is validated on the server, so an offline preview
  /// cannot record it; the reason is an [ApiException] so the Persian text
  /// survives `failureDetail` (a plain `StateError` would be genericised).
  ApiException _supplementaryOffline() => const ApiException(
        kind: ApiFailureKind.validation,
        message: 'ثبت فرم تکمیلی نیازمند ارتباط واقعی با سرور است.',
      );

  @override
  Future<String> uploadAttachment({
    required String task,
    required String filename,
    required List<int> bytes,
  }) async {
    if (!task.startsWith('WFT-OFFLINE-') && !task.startsWith('WFT-DEMO-')) {
      return _remote.uploadAttachment(task: task, filename: filename, bytes: bytes);
    }
    if (!_offline) {
      try {
        return await _remote.uploadAttachment(
            task: task, filename: filename, bytes: bytes);
      } catch (error) {
        if (!_networkFailure(error)) rethrow;
        _offline = true;
      }
    }
    if (bytes.length > 10 * 1024 * 1024) {
      throw StateError('حجم فایل نباید بیشتر از ۱۰ مگابایت باشد.');
    }
    final saved = await _read();
    final attachments = saved['attachments'] is Map
        ? Map<String, dynamic>.from(saved['attachments'] as Map)
        : <String, dynamic>{};
    final root = await getApplicationSupportDirectory();
    final directory =
        Directory('${root.path}${Platform.pathSeparator}workflow_attachments');
    await directory.create(recursive: true);
    final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final file = File(
        '${directory.path}${Platform.pathSeparator}${DateTime.now().microsecondsSinceEpoch}_$safeName');
    await file.writeAsBytes(bytes, flush: true);
    attachments[filename] = file.path;
    saved['attachments'] = attachments;
    await _write(saved);
    return 'local://${file.path}';
  }

  @override
  Future<void> completeTask({
    required String task,
    required String action,
    String? comment,
    Map<String, dynamic> response = const {},
  }) async {
    if (!task.startsWith('WFT-OFFLINE-') && !task.startsWith('WFT-DEMO-')) {
      await _remote.completeTask(task: task, action: action, comment: comment, response: response);
      return;
    }
    if (task.startsWith('WFT-DEMO-')) {
      // Demo tasks are samples: acting on one only hides it on this device.
      _offline = true;
      final preferences = await SharedPreferences.getInstance();
      final done =
          preferences.getStringList(_demoDoneKey)?.toSet() ?? <String>{};
      done.add(task);
      await preferences.setStringList(_demoDoneKey, done.toList());
      return;
    }
    if (!_offline) {
      try {
        await _remote.completeTask(
          task: task,
          action: action,
          comment: comment,
          response: response,
        );
        return;
      } catch (error) {
        if (!_networkFailure(error)) rethrow;
        _offline = true;
      }
    }
    final saved = await _read();
    if (response.isNotEmpty) saved['draft'] = response;
    final history = saved['history'] is List
        ? List<dynamic>.from(saved['history'] as List)
        : <dynamic>[];
    history.add({
      'actor': 'کاربر محلی',
      'action': action,
      'comment': comment ?? '',
      'created_on': DateTime.now().toIso8601String(),
    });
    final current = saved['current_task']?.toString() ?? 'initial';
    if ((current == 'initial' || current == 'correction') &&
        action == 'Complete') {
      final urgent = response['priority'] == 'فوری';
      saved['current_task'] = urgent ? 'urgent' : 'normal';
      saved['status'] = 'Open';
      history.add({
        'actor': 'موتور گردش‌کار محلی',
        'action': urgent ? 'Condition True' : 'Condition False',
        'comment': urgent
            ? 'اولویت فوری است؛ ارجاع به تأیید فوری مدیر.'
            : 'اولویت فوری نیست؛ ارجاع به بررسی عادی.',
        'created_on': DateTime.now().toIso8601String(),
      });
    } else if (action == 'Return') {
      if (comment?.trim().isEmpty ?? true) {
        throw StateError('علت بازگشت برای اصلاح الزامی است.');
      }
      saved['current_task'] = 'correction';
      saved['status'] = 'Open';
    } else {
      saved['status'] = action == 'Reject' ? 'Rejected' : 'Completed';
    }
    saved['history'] = history;
    await _write(saved);
  }
}
