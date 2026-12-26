import '../workflow_mutation_attempts.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/frappe_client.dart';

/// Uses the existing online runtime RPC; starting is never queued offline.
class WorkflowStartExecutionRepository {
  WorkflowStartExecutionRepository(this.client);
  final _attempts = WorkflowMutationAttempts();
  final FrappeApiClient client;

  Future<String> start(
      {required String definition,
      required String subject,
      required String reason,
      String? referenceDoctype,
      String? referenceName,
      bool restart = false}) async {
    return _attempts.run('start', {
          'definition': definition,
          'subject': subject,
          'reason': reason,
          if (referenceDoctype != null) 'reference_doctype': referenceDoctype,
          if (referenceName != null) 'reference_name': referenceName,
          if (restart) 'restart': 1
        }, (payload) async {
    // The existing endpoint checks the receipt under the definition lock before
    // creating anything; an uncertain retry is an atomic lookup-or-start.
    final response = await client.callMethod(
        'asoud_erp.api.v1.workflow_runtime.start_workflow_instance', data: payload);
    final message = response['message'];
    final data =
        message is Map && message['ok'] == true ? message['data'] : null;
    if (data is! Map ||
        data['name'] is! String ||
        (data['name'] as String).isEmpty) {
      throw const ApiException.protocol();
    }
    return data['name'] as String;
    });
  }
}
