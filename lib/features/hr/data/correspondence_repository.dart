import '../../../core/network/api_exception.dart';
import '../../../core/network/asoud_api_response.dart';
import '../../../core/network/frappe_client.dart';

/// Uses the existing HR correspondence document; writes are confirmed online.
class CorrespondenceRepository {
  CorrespondenceRepository(this.client, this.company)
      : _scope = client is FrappeClient ? client.queueContext : null;
  final Object? _scope;
  final FrappeApiClient client;
  final String company;
  Stream<bool> get accessChanges => client is FrappeClient
      ? (client as FrappeClient).accessChanges
      : client.authenticationChanges;

  Future<Map<String, dynamic>> call(String method,
      [Map<String, dynamic> data = const {}]) async {
    if (!client.isAuthenticated) {
      throw const ApiException(
          kind: ApiFailureKind.unauthenticated,
          message: 'ابتدا وارد حساب شوید.');
    }
    final api = client;
    if (api is FrappeClient && api.queueContext != _scope) {
      throw FrappeClient.queueContextChanged;
    }
    final response = await api.callMethod(
        'asoud_erp.api.v1.correspondence.$method',
        data: {'company': company, ...data});
    if (!api.isAuthenticated ||
        (api is FrappeClient && api.queueContext != _scope)) {
      throw FrappeClient.queueContextChanged;
    }
    final result =
        AsoudApiResponse<dynamic>.fromFrappe(response, (value) => value).data;
    if (result is! Map || result['company'] != company) {
      throw const ApiException.protocol();
    }
    if (method.startsWith('list_') && result['items'] is! List) {
      throw const ApiException.protocol();
    }
    if (method == 'list_correspondence' && result['total'] is! int) {
      throw const ApiException.protocol();
    }
    if (method == 'get_correspondence' &&
        (result['id'] is! String ||
            result['revision'] is! String ||
            result['recipients'] is! List)) {
      throw const ApiException.protocol();
    }
    return Map<String, dynamic>.from(result);
  }
}
