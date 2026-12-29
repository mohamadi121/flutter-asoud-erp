import '../../../core/network/api_exception.dart';
import '../../../core/network/frappe_client.dart';

typedef ManagementRow = Map<String, dynamic>;

class HrManagementReportsRepository {
  HrManagementReportsRepository(this.client, this.company)
      : _scope = _capture(client);
  final FrappeApiClient client;
  final String company;
  final ({int session, int office})? _scope;

  static ({int session, int office})? _capture(FrappeApiClient client) =>
      client is FrappeClient ? client.queueContext : null;

  bool get isCurrent {
    final api = client;
    return api.isAuthenticated && (api is! FrappeClient ||
        (api.queueContext == _scope && !api.isRepresentingPersonnel &&
            api.queueOffice == company));
  }

  Future<ManagementRow> load({String? report, String? from, String? to,
      String groupBy = 'department', int start = 0}) async {
    final api = client;
    void verify() {
      if (!isCurrent) throw FrappeClient.queueContextChanged;
    }
    verify();
    final data = await api.callAsoudMethod(
      'asoud_erp.api.v1.hr_operations.get_management_reports',
      data: {'company': company, if (report != null) 'report': report,
        if (from != null) 'from_date': from, if (to != null) 'to_date': to,
        'group_by': groupBy, 'start': start, 'length': 20},
    );
    verify();
    if (data is! Map) throw const ApiException.protocol();
    return Map<String, dynamic>.from(data);
  }
}
