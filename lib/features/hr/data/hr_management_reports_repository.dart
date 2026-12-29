import '../../../core/network/api_exception.dart';
import '../../../core/network/frappe_client.dart';

typedef ManagementRow = Map<String, dynamic>;

class HrManagementReportsRepository {
  HrManagementReportsRepository(this.client, this.company);
  final FrappeApiClient client;
  final String company;

  Future<ManagementRow> load({String? report, String? from, String? to,
      String groupBy = 'department', int start = 0}) async {
    final api = client;
    final scope = api is FrappeClient ? api.queueContext : null;
    void verify() {
      if (!api.isAuthenticated ||
          (api is FrappeClient && (api.queueContext != scope ||
              (api.queueOffice != null && api.queueOffice != company)))) {
        throw const ApiException(kind: ApiFailureKind.forbidden,
            message: 'نشست یا دفتر انتخاب‌شده تغییر کرده است.');
      }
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
