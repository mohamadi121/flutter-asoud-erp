import 'dart:convert';
import '../../../core/network/frappe_client.dart';
import '../../../core/network/asoud_api_response.dart';
import '../../../core/network/api_exception.dart';

class AccessManagementRepository {
  const AccessManagementRepository(this.client);
  final FrappeApiClient client;
  /// Read-only recovery of this actor/site's unscoped drafts. Never replay or delete.
  Future<List<Map<String, dynamic>>> savedDrafts() async {
    if (!client.isAuthenticated) return [];
    final owner = (await client.getCurrentUser()).userId;
    final server = client is FrappeClient ? (client as FrappeClient).serverIdentity : 'test';
    final key = 'role-drafts-v1:${Uri.encodeComponent(jsonEncode([server, owner]))}';
    final row = await localStoreFor(client).get(key);
    if (!client.isAuthenticated || (await client.getCurrentUser()).userId != owner) return [];
    return (row?.payload['drafts'] as List? ?? []).whereType<Map>()
        .map((v) => Map<String, dynamic>.from(v)).toList();
  }

  Future<dynamic> call(String method, Map<String, dynamic> args) async {
    // Permission changes must be accepted online, never queued as a stale grant.
    if (!client.isAuthenticated) {
      throw const ApiException(
          kind: ApiFailureKind.unauthenticated,
          message: 'برای مدیریت دسترسی وارد حساب شوید.');
    }
    final transport = client;
    final context = transport is FrappeClient ? transport.queueContext : null;
    final response = await client
        .callMethod('asoud_erp.api.v1.access_profiles.$method', data: args);
    if (!client.isAuthenticated || (transport is FrappeClient && context != transport.queueContext)) {
      throw FrappeClient.queueContextChanged;
    }
    final body = response['message'];
    if (body is! Map) throw const ApiException.protocol();
    return AsoudApiResponse<dynamic>.parse(
        Map<String, dynamic>.from(body), (v) => v).data;
  }
}
