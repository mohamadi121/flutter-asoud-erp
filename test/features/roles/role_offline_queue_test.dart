import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/features/roles/data/access_management_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client extends Fake implements FrappeApiClient {
  bool authenticated = true;
  int rawWrites = 0, queuedWrites = 0;
  @override
  bool get isAuthenticated => authenticated;
  @override
  Future<Map<String, dynamic>> callMethod(String method, {Map<String, dynamic>? data}) async {
    rawWrites++;
    throw const ApiException(kind: ApiFailureKind.network, message: 'offline');
  }
  @override
  Future<dynamic> callAsoudMethod(String method, {Map<String, dynamic>? data}) async {
    queuedWrites++;
    throw StateError('Access mutations must never enter the queue');
  }
}
void main() {
  test('offline profile changes fail without staging or granting anything', () async {
    final client = _Client();
    final repo = AccessManagementRepository(client);
    await expectLater(repo.call('save_profile', {'company': 'A', 'grants': {}}), throwsA(isA<ApiException>()));
    expect(client.rawWrites, 1);
    expect(client.queuedWrites, 0);
  });
  test('signed out access management never sends a request', () async {
    final client = _Client()..authenticated = false;
    await expectLater(AccessManagementRepository(client).call('save_account_access', {}),
      throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiFailureKind.unauthenticated)));
    expect(client.rawWrites, 0);
    expect(client.queuedWrites, 0);
  });
  for (final target in ['role_management.save_role', 'role_management.apply_templates',
      'role_access.assign_role', 'user_access.update_user', 'auth.sync_employee_access', 'access_profiles.save_account_access']) {
    test('legacy queued $target is rejected before transport', () async {
      var calls = 0;
      final dio = Dio()..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        calls++;
        handler.reject(DioException(requestOptions: options));
      }));
      final client = FrappeClient(baseUrl: 'https://erp.example.test', dio: dio);
      addTearDown(client.close);
      await expectLater(client.replayOfflineMutation(mutationId: 'old', operation: 'asoud_method',
        target: 'asoud_erp.api.v1.$target', data: {'company': 'A'}),
        throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiFailureKind.validation)));
      expect(calls, 0);
    });
  }
}
