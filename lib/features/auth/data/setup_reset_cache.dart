import 'dart:convert';

import '../../../core/offline/local_database_store.dart';
import '../../../core/offline/local_record.dart';
import '../../../core/offline/session_preferences.dart';
import '../../calendar/calendar_device_notifications.dart';

String _calendarPrefix(String actor, String server) =>
    'asoud_calendar_v1:${Uri.encodeComponent(server)}:${Uri.encodeComponent(actor)}:';

Future<int> pendingCalendarResetWrites({required String actor, required String server}) async {
  const preferences = SessionPreferences(null, sensitive: true);
  var pending = 0;
  for (final key in await SessionPreferences.sensitiveKeys(_calendarPrefix(actor, server))) {
    final state = jsonDecode(await preferences.read(key) ?? '{}') as Map;
    pending += (state['pending'] as List? ?? []).length;
  }
  return pending;
}

bool isPendingResetRecord(LocalRecord row, {required String actor, required String server}) {
  if (row.status == LocalSyncStatus.synced) return false;
  if (row.entityType == 'personnel_outbox') {
    return row.payload['owner'] == actor && row.payload['server'] == server;
  }
  final officePrefix = 'office-v2:${Uri.encodeComponent(jsonEncode([server, actor]))}:';
  if (row.id.startsWith(officePrefix)) return true;

  List<dynamic>? key(String prefix) {
    if (!row.id.startsWith(prefix)) return null;
    try {
      final raw = row.id.substring(prefix.length).split(':').first;
      final value = jsonDecode(Uri.decodeComponent(raw));
      return value is List ? value : null;
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  final organization = key('org-v2:');
  if (organization != null) {
    if (row.entityType == 'organization_draft_archive') return false;
    return organization.length == 3 && organization[0] == server && organization[1] == actor;
  }
  return false;
}

/// Never clears credentials, other users/sites, or an unrelated office draft.
bool belongsToReset(LocalRecord row, {required String actor, required String server,
    required Set<String> companies}) {
  List<dynamic>? key(String prefix) {
    if (!row.id.startsWith(prefix)) return null;
    try {
      final raw = row.id.substring(prefix.length).split(':').first;
      final value = jsonDecode(Uri.decodeComponent(raw));
      return value is List ? value : null;
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  final organization = key('org-v2:');
  if (organization != null) {
    return organization.length == 3 && organization[0] == server && organization[1] == actor &&
        companies.contains(organization[2]);
  }
  final office = key('office-v2:');
  if (office != null) {
    return office.length == 2 && office[0] == server && office[1] == actor &&
        companies.contains(row.payload['company']);
  }
  final roles = key('role-drafts-v1:');
  // Legacy drafts have no reliable company scope; preserve them for explicit review.
  if (roles != null) return false;
  final personnel = key('personnel-cache:');
  if (personnel != null) {
    return personnel.length >= 3 && personnel[0] == actor && personnel[1] == server &&
        companies.contains(personnel[2]);
  }
  return false;
}

Future<void> clearResetCaches({required LocalRecordStore store, required String actor,
    required String server, required Set<String> companies}) async {
  if (actor.isEmpty || server.isEmpty) throw ArgumentError('A verified reset scope is required');
  const preferences = SessionPreferences(null, sensitive: true);
  final prefix = _calendarPrefix(actor, server);
  final keys = (await SessionPreferences.sensitiveKeys(prefix)).where((key) => key.startsWith(prefix) &&
      companies.contains(Uri.decodeComponent(key.substring(prefix.length)))).toList();
  for (final key in keys) {
    final state = jsonDecode(await preferences.read(key) ?? '{}') as Map;
    if ((state['pending'] as List? ?? []).isNotEmpty) {
      throw StateError('تغییرات ارسال‌نشده تقویم محفوظ است؛ ابتدا آن‌ها را تعیین تکلیف کنید.');
    }
  }
  for (final row in await store.list()) {
    if (belongsToReset(row, actor: actor, server: server, companies: companies)) {
      await store.delete(row.id);
    }
  }
  for (final key in keys) {
    await preferences.remove(key);
  }
  if (keys.isNotEmpty) await CalendarDeviceNotifications.instance.clearScopes(keys.toSet());
}
