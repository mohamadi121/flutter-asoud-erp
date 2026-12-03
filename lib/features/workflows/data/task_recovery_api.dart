import '../../../core/network/frappe_client.dart';

/// Online-only calls. Deliberately uses callMethod, not the mutation queue.
class TaskRecoveryApi {
  const TaskRecoveryApi(this.client, this.company);

  final FrappeApiClient client;
  final String company;

  Future<Map<String, dynamic>> call(
    String method, [
    Map<String, dynamic> data = const {},
  ]) async {
    _checkContext();
    final response = await client.callMethod(
      'asoud_erp.api.v1.workflow_runtime.$method',
      data: {...data, 'company': company},
    );
    _checkContext();
    final message = response['message'];
    if (message is! Map || message['ok'] != true || message['data'] is! Map) {
      throw StateError('دریافت اطلاعات انجام نشد.');
    }
    return Map<String, dynamic>.from(message['data'] as Map);
  }

  void _checkContext() {
    final session = client;
    final entered = session is FrappeClient ? session.lastEnteredOffice : null;
    if (!session.isAuthenticated || company.isEmpty ||
        (entered != null && entered != company)) {
      throw StateError('نشست دفتر معتبر نیست.');
    }
  }
}
