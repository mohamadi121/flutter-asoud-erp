import '../../../../core/network/api_exception.dart';
import '../../../../core/network/frappe_client.dart';
import '../workflow_pending_operation.dart';

/// Uses the existing online runtime RPC; starting is never queued offline.
class WorkflowStartExecutionRepository {
  WorkflowStartExecutionRepository(this.client);
  final _pending = WorkflowPendingOperation();
  final FrappeApiClient client;

  Future<String?> checkReceipt(String definition, {String? company}) =>
    _pending.run<String?>(const {}, (_) async => null, client: client,
      operation: 'start', target: definition, company: company,
      decode: _name, whenNoReceipt: () => null);

  Future<String> start(
      {required String definition,
      required String subject,
      required String reason,
      String? company,
      String? referenceDoctype,
      String? referenceName,
      bool restart = false}) async {
    return _pending.run({
          'definition': definition,
          'subject': subject,
          'reason': reason,
          if (referenceDoctype != null) 'reference_doctype': referenceDoctype,
          if (referenceName != null) 'reference_name': referenceName,
          if (restart) 'restart': 1
        }, (request) async {
      final response = await client.callMethod(
          'asoud_erp.api.v1.workflow_runtime.start_workflow_instance', data: request);
      final message = response['message'];
      final data = message is Map && message['ok'] == true ? message['data'] : null;
      if (data is! Map) throw const ApiException.protocol();
      return _name(Map<String, dynamic>.from(data));
    }, client: client, operation: 'start', target: definition,
      company: company, decode: _name);
  }

  String _name(Map<String, dynamic> data) {
    if (data['name'] is! String || (data['name'] as String).isEmpty) {
      throw const ApiException.protocol();
    }
    return data['name'] as String;
  }
}
