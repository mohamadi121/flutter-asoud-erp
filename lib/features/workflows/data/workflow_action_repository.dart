import 'workflow_pending_operation.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/frappe_client.dart';
import '../../form_builder/form_repository.dart';

/// Uses the existing runtime only, without offline-queued completion success.
class WorkflowActionRepository extends FormRepository
    implements FormAttachmentPolicy, RecoverableFormAttachments {
  WorkflowActionRepository(super.client, super.company, this.task,
      {required this.uploads, this.onUploadChanged, this.taskCompany, this.currentValues})
      : _originScope = client is FrappeClient ? client.queueContext : null;
  final String task;
  final Object? _originScope;
  final _pending = WorkflowPendingOperation();
  final bool uploads;
  final String? taskCompany;
  final void Function(bool)? onUploadChanged;
  final FormMap Function()? currentValues;
  int _uploadsInFlight = 0;
  final Map<String, String> labels = {};
  @override
  Future<FormMap> callEnvelope(String method, [FormMap data = const {}]) =>
      super.callEnvelope(method,
          method == 'get_link_options' ? {...data, 'task': task} : data);
  @override
  bool get allowUploads => uploads;
  @override
  bool get appendUploads => true;
  @override
  String fileLabel(Object? value) {
    if (value == null || value == '') return 'فایل انتخاب نشده';
    final names = value is List ? value : [value];
    return names.map((name) => labels['$name'] ?? 'پیوست ذخیره‌شده').join('، ');
  }

  Future<FormMap> runtime(String method, FormMap data) async {
    final api = client;
    final scope = api is FrappeClient ? api.queueContext : null;
    if (!api.isAuthenticated || scope != _originScope) throw FrappeClient.queueContextChanged;
    final raw = await client.callMethod(
        'asoud_erp.api.v1.workflow_runtime.$method',
        data: {'task': task, ...data});
    if (!api.isAuthenticated || (api is FrappeClient && api.queueContext != scope)) {
      throw FrappeClient.queueContextChanged;
    }
    final envelope = raw['message'];
    if (envelope is! Map ||
        envelope['ok'] != true ||
        envelope['data'] is! Map) {
      throw const ApiException.protocol();
    }
    return formMap(envelope['data']);
  }

  bool _selected(String name, Object? value) {
    if (value is Map) return value.values.any((item) => _selected(name, item));
    if (value is List) return value.any((item) => _selected(name, item));
    return value == name;
  }

  @override
  Future<List<FormMap>> pendingAttachments() async {
    if (!uploads) return [];
    final result = await runtime('upload_workflow_attachment', {'pending': 1});
    final rows = formMaps(result['pending_attachments']);
    for (final row in rows) {
      labels['${row['name']}'] = '${row['label'] ?? 'پیوست'}';
    }
    return rows.where((row) => !_selected('${row['name']}', currentValues?.call())).toList();
  }

  @override
  Future<void> discardPendingAttachment(String name) async {
    if (!uploads || _selected(name, currentValues?.call())) {
      throw StateError('ابتدا فایل را از فیلدهای فرم بردارید.');
    }
    final result = await runtime('upload_workflow_attachment', {'discard_file': name});
    if (result['removed'] != true || result['name'] != name) throw const ApiException.protocol();
    labels.remove(name);
  }

  Future<void> perform(String action, FormMap values) async {
    await _complete({'action': action, 'response': values});
  }

  Future<void> _complete(FormMap values) async {
    await _pending.run(values, _sendAction, client: client,
      operation: 'task', company: taskCompany, target: task,
      decode: (result) => _checkAction(result, values['action']));
  }

  Future<FormMap> _sendAction(FormMap data) async {
    final result = await runtime('complete_workflow_task', data);
    return _checkAction(result, data['action']);
  }

  FormMap _checkAction(FormMap result, Object? action) {
    if (result['task'] != task ||
        (action == 'Claim' && result['claimed'] != true) ||
        (action == 'Reassign' && result['reassigned'] != true) ||
        ({'Follow Up', 'Blocked'}.contains(action) &&
            result['saved'] != true)) {
      throw const ApiException.protocol();
    }
    return result;
  }

  Future<void> draft(FormMap values) async {
    final result =
        await runtime('save_workflow_task_draft', {'response': values});
    if (result['task'] != task || result['saved'] != true) {
      throw const ApiException.protocol();
    }
  }

  Future<FormMap> candidates(String query, int start) => runtime(
      'get_workflow_task', {'candidate_query': query, 'candidate_start': start});

  Future<void> reassign(String user, {String? reason}) async {
    await _complete({'action': 'Reassign', 'assignee': user, if (reason != null) 'comment': reason});
  }

  @override
  Future<dynamic> call(String method, [FormMap data = const {}]) async {
    if (method != 'upload_file') return super.call(method, data);
    if (!uploads) {
      throw StateError('افزودن پیوست جدید برای این اقدام مجاز نیست.');
    }
    final api = client;
    final scope = api is FrappeClient ? api.queueContext : null;
    _uploadsInFlight++;
    onUploadChanged?.call(true);
    try {
      final result = await runtime('upload_workflow_attachment',
          {'filename': data['filename'], 'content_base64': data['content']});
      if (!api.isAuthenticated || (api is FrappeClient && api.queueContext != scope)) {
        throw FrappeClient.queueContextChanged;
      }
      if (result['name'] is! String || (result['name'] as String).isEmpty) throw const ApiException.protocol();
      labels['${result['name']}'] = '${result['file_name'] ?? 'پیوست'}';
      return {'name': result['name'], 'label': result['file_name']};
    } finally {
      _uploadsInFlight--;
      onUploadChanged?.call(_uploadsInFlight > 0);
    }
  }
}
