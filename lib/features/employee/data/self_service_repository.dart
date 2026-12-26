import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/frappe_client.dart';
import '../../../core/offline/offline_failure.dart';
import '../../../core/utils/identity_request_id.dart';
import 'demo/employee_demo_data.dart';

/// Whether the check-in reached the server or is waiting in the offline queue.
enum CheckinResult { accepted, queued, pendingReview }

/// Attendance self-service (`asoud_erp.api.v1.hr_self_service`) for the
/// session user. Check-ins go through the client's offline mutation queue.
///
/// In the offline preview (no session) the demo history of «شرکت نمونه
/// آسود» is served and check-ins are kept on this device only.
class SelfServiceRepository {
  SelfServiceRepository(this.client, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;
  final FrappeApiClient client;
  final DateTime Function() _clock;
  Map<String, dynamic>? workSummary;
  DateTime? attendanceToday;

  static const _module = 'asoud_erp.api.v1.hr_self_service';
  static const _previewLogKey = 'asoud_preview_checkins_v1';

  bool get isLocal => AppConfig.offlineDemoMode && !client.isAuthenticated;

  Future<CheckinResult> checkin(String logType, {DateTime? occurredAt, String? requestId}) async {
    final occurred = occurredAt ?? _clock();
    if (isLocal) {
      // Offline preview: kept on this device only, never queued for a server.
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getStringList(_previewLogKey) ?? const [];
      await preferences.setStringList(_previewLogKey, [
        '${occurred.toIso8601String()}|$logType',
        ...raw,
      ]);
      return CheckinResult.accepted;
    }
    try {
      final transport = client;
      final scope = transport is FrappeClient ? transport.currentCheckinScope : null;
      final response = await transport.callAsoudMethod('$_module.create_checkin',
          data: {
            'log_type': logType,
            'occurred_at': occurred.toUtc().toIso8601String(),
            'request_id': requestId ?? newIdentityRequestId(),
            if (scope != null) 'company': scope.company,
            if (scope != null) 'employee_id': scope.employee,
          });
      return response is Map && response['status'] == 'pending_review'
          ? CheckinResult.pendingReview : CheckinResult.accepted;
    } catch (error) {
      // The write is staged in the offline queue and replays automatically.
      if (isQueuedOffline(error)) return CheckinResult.queued;
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> checkinReviews() async {
    if (isLocal) return const [];
    try {
      return _rows(await client.callAsoudMethod('$_module.list_my_checkin_reviews'));
    } on ApiException catch (error) {
      if (error.statusCode == 417) return const [];
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> checkins(
      {String? fromDate, String? toDate}) async {
    if (isLocal) {
      final preferences = await SharedPreferences.getInstance();
      final own = preferences.getStringList(_previewLogKey) ?? const [];
      return [
        for (final entry in own)
          {
            'time': entry.split('|').first,
            'log_type': entry.split('|').last,
            'is_sample': true,
          },
        ...demoCheckins(),
      ];
    }
    return _rows(
        await client.callAsoudMethod('$_module.list_my_checkins', data: {
      if (fromDate != null) 'from_date': fromDate,
      if (toDate != null) 'to_date': toDate,
    }));
  }

  Future<List<Map<String, dynamic>>> attendance(
      String fromDate, String toDate) async {
    workSummary = const {};
    attendanceToday = null;
    if (isLocal) return demoAttendance(fromDate, toDate);
    final transport = client;
    final scope = transport is FrappeClient ? transport.queueContext : null;
    final result = await client.callAsoudMethod('$_module.list_my_attendance',
        data: {'from_date': fromDate, 'to_date': toDate, 'report': 1});
    if (transport is FrappeClient && transport.queueContext != scope) throw FrappeClient.queueContextChanged;
    if (result is Map) {
      attendanceToday = DateTime.tryParse('${result['today'] ?? ''}');
      workSummary = Map<String, dynamic>.from(result['work_summary'] as Map? ?? const {});
      return _rows(result['rows']).map((row) => {...row, 'attendance_date': row['date']}).toList();
    }
    return _rows(result);
  }

  List<Map<String, dynamic>> _rows(dynamic value) =>
      (value as List? ?? const [])
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
}
