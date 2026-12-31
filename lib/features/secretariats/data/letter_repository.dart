import '../../../core/network/api_exception.dart';
import '../../../core/network/asoud_api_response.dart';
import '../../../core/network/frappe_client.dart';

class LetterRepository {
  LetterRepository(this.client, this.company)
      : _scope = client is FrappeClient ? client.queueContext : null;
  final FrappeApiClient client;
  final String company;
  final Object? _scope;
  Stream<bool> get accessChanges => client is FrappeClient
      ? (client as FrappeClient).accessChanges
      : client.authenticationChanges;

  Future<Map<String, dynamic>> call(String method,
      [Map<String, dynamic> data = const {}]) async {
    final api = client;
    if (!api.isAuthenticated ||
        (api is FrappeClient && api.queueContext != _scope)) {
      throw FrappeClient.queueContextChanged;
    }
    final raw = await api.callMethod(
        'asoud_erp.api.v1.secretariat_correspondence.$method',
        data: {'company': company, ...data});
    if (!api.isAuthenticated ||
        (api is FrappeClient && api.queueContext != _scope)) {
      throw FrappeClient.queueContextChanged;
    }
    final result =
        AsoudApiResponse<dynamic>.fromFrappe(raw, (value) => value).data;
    if (result is! Map || result['company'] != company) {
      throw const ApiException.protocol();
    }
    return Map<String, dynamic>.from(result);
  }
}

List<Map<String, dynamic>> letterRows(dynamic rows) => (rows as List? ?? [])
    .map((r) => Map<String, dynamic>.from(r as Map))
    .toList();

String letterLabel(Object? value) =>
    const {
      'Draft': 'پیش‌نویس',
      'Review': 'در گردش تأیید',
      'Approved': 'تأییدشده',
      'Registered': 'ثبت قطعی',
      'Voided': 'باطل‌شده',
      'Archived': 'بایگانی',
      'Discarded': 'پیش‌نویس کنارگذاشته‌شده',
      'Incoming': 'وارده',
      'Outgoing': 'صادره',
      'Pending': 'در انتظار ارسال',
      'Sent': 'ارسال‌شده',
      'Received': 'دریافت‌شده',
      'Failed': 'عدم تحویل',
    }[value] ??
    '${value ?? '—'}';

String letterDeliveryLabel(Object? value, Object? direction) =>
    value == 'Pending' && direction == 'Incoming' ? 'در انتظار دریافت' : letterLabel(value);
