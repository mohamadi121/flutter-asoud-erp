import '../../../core/network/api_exception.dart';
import '../../../core/network/frappe_client.dart';
import 'workflow_pending_operation.dart';

class WorkflowVersion {
  WorkflowVersion.fromJson(Map value)
      : id = value['name']?.toString() ?? '',
        title = value['workflow_title']?.toString() ?? '',
        status = value['status']?.toString() ?? '',
        root = value['version_root']?.toString() ?? '',
        designRevision = int.tryParse('${value['version_no']}') ?? 0,
        publishedVersion = int.tryParse('${value['published_version']}') ?? 0 {
    if (id.isEmpty) throw const ApiException.protocol();
  }

  final String id, title, status, root;
  final int designRevision, publishedVersion;
  bool get draft => publishedVersion == 0;
  bool get canPublish => draft && status == 'Inactive' && root.isNotEmpty && root != id;
}

class WorkflowVersionsRepository {
  const WorkflowVersionsRepository(this.client);
  final FrappeApiClient client;

  Future<({List<WorkflowVersion> items, bool canManage})> list(String definition) async {
    final value = await _call('get_versions', {'definition': definition});
    if (value is! Map || value['items'] is! List) throw const ApiException.protocol();
    return (items: [
      for (final row in value['items'] as List)
        if (row is Map) WorkflowVersion.fromJson(row) else throw const ApiException.protocol(),
    ], canManage: value['can_manage'] == true || value['can_manage'] == 1);
  }

  Future<WorkflowVersion> createDraft(String definition, String modified, {String? company}) =>
    const WorkflowPendingOperation().run({
      'definition': definition, 'source_modified': modified,
    }, (request) async => _version(await _call('create_draft', request)),
      client: client, operation: 'version-draft', company: company,
      target: definition, decode: WorkflowVersion.fromJson);

  Future<WorkflowVersion> publish(WorkflowVersion version) async {
    final value = await _call('publish_version', {
      'definition': version.id, 'version_no': version.designRevision,
    });
    return _version(value);
  }

  WorkflowVersion _version(Object? value) {
    if (value is! Map) throw const ApiException.protocol();
    return WorkflowVersion.fromJson(value);
  }

  Future<Object?> _call(String method, Map<String, dynamic> data) =>
    client.callAsoudMethod('asoud_erp.api.v1.workflow_versions.$method', data: data);
}
