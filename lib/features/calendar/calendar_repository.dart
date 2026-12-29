import 'dart:convert';
import 'dart:math';

import '../../core/config/app_config.dart';
import 'calendar_device_notifications.dart';
import 'calendar_cache.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/frappe_client.dart';
import '../../core/offline/session_preferences.dart';

typedef CalendarRow = Map<String, dynamic>;
CalendarRow calendarMap(Object? value) =>
    Map<String, dynamic>.from(value as Map? ?? {});
List<CalendarRow> calendarRows(Object? value) =>
    (value as List? ?? []).map(calendarMap).toList();
String calendarDate(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
String calendarId() => List.generate(
      24,
      (_) => Random.secure().nextInt(16).toRadixString(16),
    ).join();

/// Private cache and outbox: never replay across users, sites or companies.
class CalendarRepository {
  CalendarRepository(this.client, this.company);
  final FrappeApiClient? client;
  final String company;
  String? _identity;
  ({int session, int office})? _context;
  static Future<void>? _writes;
  SessionPreferences get _preferences => SessionPreferences(client, sensitive: true);

  Future<String> _scope() async {
    final api = client;
    if (api is FrappeClient) {
      final current = api.queueContext;
      if ((_context != null && _context != current) ||
          (api.isAuthenticated && !api.isRepresentingPersonnel &&
              api.queueOffice != company)) {
        throw FrappeClient.queueContextChanged;
      }
      _context ??= current;
    }
    final user = api != null && api.isAuthenticated
        ? (api is FrappeClient ? api.localStorageUserId : null) ??
            (await api.getCurrentUser()).userId
        : '__local__';
    final site =
        api is FrappeClient ? api.serverIdentity : AppConfig.erpNextBaseUrl;
    final key =
        'asoud_calendar_v1:${Uri.encodeComponent(site)}:${Uri.encodeComponent(user)}:${Uri.encodeComponent(company)}';
    if (_identity != null && key != _identity) {
      throw StateError('حساب تغییر کرده است؛ تقویم را دوباره باز کنید.');
    }
    _identity = key;
    return key;
  }

  bool get onlineSession => client?.isAuthenticated == true;
  bool _offline(Object e) =>
      e is ApiException &&
      (e.kind == ApiFailureKind.network ||
          e.kind == ApiFailureKind.timeout ||
          (e.kind == ApiFailureKind.server &&
              [502, 503, 504].contains(e.statusCode)));

  Future<CalendarRow> _call(String method, CalendarRow data, {String module = 'calendar'}) async {
    await _scope();
    late final Map<String, dynamic> response;
    try {
      response = await client!.callMethod(
        'asoud_erp.api.v1.$module.$method',
        data: {if (method != 'import_official') 'company': company, ...data},
      );
    } on ApiException catch (e) {
      await _scope();
      // Frappe can report missing Python modules as HTTP 417 (validation).
      // Match this endpoint specifically; never downgrade permission failures.
      if (e.kind != ApiFailureKind.forbidden &&
          e.kind != ApiFailureKind.unauthenticated &&
          e.message.contains('asoud_erp.api.v1.calendar') &&
          (e.message.contains('No module named') ||
              e.message.contains('has no attribute'))) {
        throw const ApiException(
          kind: ApiFailureKind.server,
          code: 'CALENDAR_NOT_DEPLOYED',
          message:
              'سرویس تقویم روی سرور به‌روز نشده است. یادآورهای شخصی روی دستگاه ذخیره می‌شوند؛ ارسال آن‌ها و ثبت تعطیلی سازمانی پس از به‌روزرسانی سرور ممکن است.',
        );
      }
      rethrow;
    }
    await _scope(); // Reject responses belonging to a replaced office/session.
    final envelope = calendarMap(response['message']);
    if (envelope['ok'] != true) throw const ApiException.protocol();
    return calendarMap(envelope['data']);
  }

  Future<CalendarRow> actionCounts(DateTime now) async {
    if (!onlineSession) throw StateError('برای دریافت آمار واقعی به سرور متصل شوید.');
    final result = await _call('get_calendar', {
      'start': calendarDate(now), 'end': calendarDate(now), 'summary_only': 1,
    });
    return calendarMap(result['action_counts']);
  }

  Future<CalendarRow> undatedTasks({int start = 0, String status = 'Any', String? priority}) =>
      _call('list_my_workflow_tasks', {'start': start, 'paged': 1, 'status': status,
        'filters': {'without_due': true, if (priority != null) 'priority': priority}},
        module: 'workflow_runtime');

  Future<CalendarRow> workHolidays(DateTime from, DateTime to,
      {String? holidayList, int targetStart = 0}) async {
    if (!onlineSession) throw StateError('برای مدیریت تقویم کاری به سرور متصل شوید.');
    return _call('get_work_holidays', {
      'start': calendarDate(from), 'end': calendarDate(to), 'target_start': targetStart,
      if (holidayList != null) 'holiday_list': holidayList,
    });
  }

  Future<void> saveWorkHoliday({
    required String holidayList, required String date, required String version,
    String? description, bool remove = false, String? revision,
  }) => _serial(() async {
    if (!onlineSession) throw StateError('برای تغییر تقویم کاری به سرور متصل شوید.');
    final state = await _read();
    // Invalidate before the online-only write; never serve stale working days.
    await _write({...state, 'ranges': <String, dynamic>{}});
    await _call('save_work_holiday', {
      'holiday_list': holidayList, 'date': date, 'expected_version': version,
      if (description != null) 'description': description, 'remove': remove ? 1 : 0,
      if (revision != null) 'revision': revision,
    });
  });

  Future<CalendarRow> previewWorkHoliday({required String holidayList,
      required String date, required String version, String? description,
      bool remove = false}) => _call('save_work_holiday', {
    'holiday_list': holidayList, 'date': date, 'expected_version': version,
    'description': description, 'remove': remove ? 1 : 0, 'preview': 1,
  });

  Future<String> notificationScope() => _scope();

  Future<CalendarRow> _read() async {
    final key = await _scope();
    final state = calendarMap(
      jsonDecode(
        await _preferences.read(key) ?? '{}',
      ),
    );
    // Only acknowledged server data expires; pending mutations never expire.
    final cutoff = DateTime.now().toUtc().subtract(const Duration(days: 7));
    final ranges = calendarMap(state['ranges']);
    ranges.removeWhere((_, value) {
      final fetched = DateTime.tryParse('${calendarMap(value)['fetched_at']}');
      return fetched == null || fetched.isBefore(cutoff);
    });
    for (final key in ranges.keys.toList()) {
      final range = calendarMap(ranges[key]);
      ranges[key] = {...range, 'items': calendarRows(range['items']).where((row) {
        final received = DateTime.tryParse('${row['received_at'] ?? range['fetched_at']}');
        return received != null && !received.isBefore(cutoff);
      }).toList()};
    }
    final validated = DateTime.tryParse('${state['validated_at']}');
    final scheduled = calendarMap(state['scheduled_reminders']);
    scheduled.removeWhere((_, value) {
      final received = DateTime.tryParse('${calendarMap(value)['received_at']}') ?? validated;
      return received == null || received.isBefore(cutoff);
    });
    final sanitized = {...state, 'ranges': ranges, 'scheduled_reminders': scheduled};
    if (jsonEncode(sanitized) != jsonEncode(state)) await _write(sanitized);
    return sanitized;
  }

  static Future<void> clearRemoteCache(String server, String user) async {
    const storage = SessionPreferences(null, sensitive: true);
    final prefix = 'asoud_calendar_v1:${Uri.encodeComponent(server)}:${Uri.encodeComponent(user)}:';
    for (final key in await SessionPreferences.sensitiveKeys(prefix)) {
      await storage.update(key, (saved) {
        final state = calendarMap(jsonDecode(saved ?? '{}'));
        return jsonEncode({...state, 'ranges': <String, dynamic>{},
          'scheduled_reminders': <String, dynamic>{}, 'access_denied': true});
      });
    }
  }

  Future<void> _write(CalendarRow state) async {
    final key = await _scope();
    if (!await _preferences.update(
      key,
      (_) => jsonEncode(state),
    )) {
      throw StateError('ذخیره تقویم روی دستگاه انجام نشد.');
    }
    try {
      await _scope();
    } catch (_) {
      await _preferences.update(key, (_) => jsonEncode({...state, 'ranges': <String, dynamic>{},
        'scheduled_reminders': <String, dynamic>{}, 'access_denied': true}));
      rethrow;
    }
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    // Keep only in-flight work. A completed Future retains its originating
    // zone; reusing it can strand later callers in a disposed async context.
    final previous = _writes;
    final result = previous == null
        ? Future<T>.sync(action)
        : previous.then((_) => action());
    final settled = result.then<void>((_) {}, onError: (Object _) {});
    _writes = settled;
    settled.then((_) {
      if (identical(_writes, settled)) _writes = null;
    });
    return result;
  }

  Future<CalendarRow> load(DateTime from, DateTime to,
          {bool refreshRemote = true, String? source}) =>
      _serial(() async {
        var state = await _read();
        if (state['scheduled_reminders'] == null) {
          final scheduled = <String, dynamic>{};
          for (final value in calendarMap(state['ranges']).values) {
            for (final row in calendarRows(calendarMap(value)['items'])) {
              if (row['kind'] == 'Reminder') scheduled['${row['id']}'] = row;
            }
          }
          state = {...state, 'scheduled_reminders': scheduled};
        }
        if (!_preferences.isolated) {
          await CalendarDeviceNotifications.instance.activate(await _scope());
        }
        var cached = true;
        String? warning;
        if (onlineSession && refreshRemote) {
          try {
            final result = await _call('get_calendar', {
              'start': calendarDate(from),
              'end': calendarDate(to),
              if (source != null) 'source': source,
            });
            final cache = reconcileCalendarRanges(calendarMap(state['ranges']),
                calendarDate(from), calendarDate(to), result);
            final scheduled = calendarMap(state['scheduled_reminders']);
            final statuses = calendarMap(result['source_status']);
            scheduled.removeWhere((_, value) => statuses['Reminder'] == 'denied' ||
                ((statuses['Reminder'] == 'ok' || (result['partial'] != true && statuses['Reminder'] == null)) && calendarOverlaps(
                  calendarMap(value), calendarDate(from), calendarDate(to))));
            for (final row in calendarRows(result['items'])) {
              if (row['kind'] == 'Reminder' && statuses['Reminder'] != 'denied') {
                scheduled['${row['id']}'] = {...row, 'received_at': DateTime.now().toUtc().toIso8601String()};
              }
            }
            state = {...state, 'ranges': cache, 'access_denied': false,
              'personal_denied': statuses.containsKey('Reminder') ? statuses['Reminder'] == 'denied' : state['personal_denied'],
              'validated_at': DateTime.now().toUtc().toIso8601String(),
              'scheduled_reminders': scheduled,
              if (result['timezone'] is String) 'timezone': result['timezone']};
            await _write(state);
            cached = false;
          } catch (e) {
            if (e is ApiException && (e.kind == ApiFailureKind.forbidden ||
                e.kind == ApiFailureKind.unauthenticated)) {
              if (!_preferences.isolated) await CalendarDeviceNotifications.instance.clear();
              // Preserve unsent work but stop serving formerly authorized source rows.
              await _write({...state, 'access_denied': true, 'ranges': <String, dynamic>{},
                'scheduled_reminders': <String, dynamic>{}});
            }
            if (!_offline(e) &&
                !(e is ApiException &&
                    (e.kind == ApiFailureKind.server ||
                        e.kind == ApiFailureKind.protocol))) {
              rethrow;
            }
            warning = e is ApiException && e.code == 'CALENDAR_NOT_DEPLOYED'
                ? e.message
                : 'دریافت تقویم از سرور انجام نشد؛ اطلاعات دستگاه نمایش داده می‌شود.';
          }
        }
        final data = readCalendarRanges(calendarMap(state['ranges']),
            calendarDate(from), calendarDate(to));
        data['timezone'] = state['timezone'] ?? data['timezone'];
        final rows = calendarRows(data['items']);
        final pending = calendarRows(state['pending']);
        for (final edit in pending) {
          rows.removeWhere((r) => r['id'] == edit['id']);
          if (edit['deleted'] != true &&
              '${edit['date']}'.compareTo(calendarDate(to)) <= 0 &&
              '${edit['end_date'] ?? edit['date']}'
                      .compareTo(calendarDate(from)) >=
                  0) {
            rows.add({...edit, 'pending': true,
              ...calendarMap(calendarMap(state['attempts'])['${edit['id']}'])});
          }
        }
        final preferences = calendarMap(state['device_preferences']);
        for (final row in rows) {
          row.addAll(calendarMap(preferences['${row['id']}']));
        }
        final reminders = <String, CalendarRow>{
          for (final entry in calendarMap(state['scheduled_reminders']).entries)
            entry.key: {...calendarMap(entry.value),
              ...calendarMap(preferences[entry.key])},
        };
        for (final row in pending) {
          reminders['${row['id']}'] = {...row, ...calendarMap(preferences['${row['id']}'])};
        }
        String? notificationWarning;
        try {
          if (!_preferences.isolated && state['access_denied'] != true && state['personal_denied'] != true) {
            await CalendarDeviceNotifications.instance.reconcile(await _scope(),
              reminders.values.toList(), timezone: data['timezone'] as String?);
          } else if (!_preferences.isolated) {
            await CalendarDeviceNotifications.instance.clear();
          }
        } catch (_) {
          notificationWarning = 'زمان‌بندی اعلان گوشی تأیید نشد؛ مجوز اعلان و تنظیمات گوشی را بررسی کنید.';
        }
        return {
          ...data,
          'items': rows,
          'cached': cached,
          'can_manage': !cached && data['can_manage'] == true,
          'can_import': !cached && data['can_import'] == true,
          'can_meeting': !cached && data['can_meeting'] == true,
          'can_personal': data['can_personal'] == true && state['access_denied'] != true && state['personal_denied'] != true,
          'pending_count': pending.length,
          'pending_items': pending.map((row) => {...row,
            ...calendarMap(calendarMap(state['attempts'])['${row['id']}'])}).toList(),
          'load_warning': warning ?? (data['coverage_complete'] != true
              ? 'اطلاعات کامل این بازه روی دستگاه موجود نیست؛ به سرور متصل شوید.' : null),
          'notification_warning': notificationWarning,
        };
      });

  Future<void> save(CalendarRow item) => _serial(() async {
        final state = await _read();
        if (_preferences.isolated) {
          await _call('save_personal', {'payload': jsonEncode({
            ...item, 'mutation_id': calendarId(),
          })});
          await _write({...state, 'ranges': <String, dynamic>{}});
          return;
        }
        final pending = calendarRows(state['pending']);
        final previous =
            pending.where((r) => r['id'] == item['id']).firstOrNull;
        if (previous != null && calendarMap(state['attempts']).containsKey('${item['id']}')) {
          throw StateError('این تغییر قبلاً ارسال شده است؛ ابتدا نتیجه ارسال را با تلاش مجدد مشخص کنید.');
        }
        pending.removeWhere((r) => r['id'] == item['id']);
        pending.add({
          ...item,
          'version': previous?['version'] ?? item['version'] ?? '',
          'mutation_id': calendarId(),
        });
        final preferences = calendarMap(state['device_preferences']);
        preferences['${item['id']}'] = {
          'notification_enabled': item['notification_enabled'] == true,
          'reminder_minutes': item['reminder_minutes'] ?? 0,
        };
        await _write({...state, 'pending': pending, 'device_preferences': preferences});
      });

  /// Explicit retry; business/permission/conflict failures stay visible, not hidden.
  Future<void> sync() => _sync(null);

  Future<void> retry(String id) => _sync(id);

  Future<void> _sync(String? onlyId) => _serial(() async {
        if (!onlineSession) throw StateError('برای ارسال تغییرات به حساب خود متصل شوید.');
        var state = await _read();
        final pending = calendarRows(state['pending']);
        final attempts = calendarMap(state['attempts']);
        var failures = 0;
        for (final edit in pending.toList()) {
          final id = '${edit['id']}';
          if (onlyId != null && id != onlyId) continue;
          // Persist uncertainty before sending. Never replace an unacknowledged mutation.
          attempts[id] = {'sync_status': 'uncertain',
            'sync_error': 'نتیجه ارسال هنوز تأیید نشده است؛ دوباره تلاش کنید.'};
          state = {...state, 'pending': pending, 'attempts': attempts};
          await _write(state);
          try {
            final result = await _call('save_personal', {'payload': jsonEncode(edit)});
            final ranges = calendarMap(state['ranges']);
            final item = calendarMap(result['item']);
            if (item.isNotEmpty) item['received_at'] = DateTime.now().toUtc().toIso8601String();
            for (final key in ranges.keys.toList()) {
              final range = calendarMap(ranges[key]);
              final rows = calendarRows(range['items'])..removeWhere((row) => row['id'] == id);
              final bounds = key.split(':');
              if (item.isNotEmpty && bounds.length == 2 && calendarOverlaps(item, bounds[0], bounds[1])) rows.add(item);
              ranges[key] = {...range, 'items': rows};
            }
            final scheduled = calendarMap(state['scheduled_reminders']);
            scheduled.remove(id);
            if (item['kind'] == 'Reminder') scheduled[id] = item;
            state = {...state, 'ranges': ranges, 'scheduled_reminders': scheduled};
            pending.remove(edit);
            attempts.remove(id);
          } catch (e) {
            await _scope();
            failures++;
            final failure = e is ApiException ? e : null;
            if (failure?.kind == ApiFailureKind.forbidden || failure?.kind == ApiFailureKind.unauthenticated) {
              state = {...state, 'access_denied': true, 'ranges': <String, dynamic>{},
                'scheduled_reminders': <String, dynamic>{}};
              if (!_preferences.isolated) await CalendarDeviceNotifications.instance.clear();
            }
            final uncertain = _offline(e) || failure == null ||
                failure.kind == ApiFailureKind.server || failure.kind == ApiFailureKind.protocol;
            attempts[id] = {
              'sync_status': uncertain ? 'uncertain' :
                  failure.kind == ApiFailureKind.forbidden ? 'denied' :
                  failure.kind == ApiFailureKind.conflict ||
                          '${failure.code} ${failure.message}'.contains('TimestampMismatch') ||
                          failure.message.contains('دستگاه دیگری') ? 'conflict' : 'failed',
              'sync_error': uncertain ? 'نتیجه ارسال تأیید نشده است؛ دوباره تلاش کنید.' : failure.message,
            };
            state = {...state, 'pending': pending, 'attempts': attempts};
            await _write(state);
            if (uncertain) break; // The connection is unavailable; preserve every later row.
          }
          state = {...state, 'pending': pending, 'attempts': attempts};
          await _write(state);
        }
        if (failures > 0) throw StateError('برخی تغییرات ارسال نشدند؛ جزئیات هر مورد را بررسی کنید.');
      });

  Future<void> discardFailed(String id) => _serial(() async {
        final state = await _read();
        final attempts = calendarMap(state['attempts']);
        if (!['conflict', 'denied', 'failed'].contains(calendarMap(attempts[id])['sync_status'])) {
          throw StateError('نتیجه ارسال نامشخص است؛ ابتدا با همان درخواست دوباره تلاش کنید.');
        }
        final pending = calendarRows(state['pending'])..removeWhere((row) => row['id'] == id);
        attempts.remove(id);
        await _write({...state, 'pending': pending, 'attempts': attempts});
      });

  Future<CalendarRow> serverPersonal(String id) => _call('get_personal', {'id': id});

  Future<List<CalendarRow>> pendingItems() => _serial(() async {
    final state = await _read();
    return calendarRows(state['pending']).map((row) => {...row,
      ...calendarMap(calendarMap(state['attempts'])['${row['id']}'])}).toList();
  });

  Future<void> resolveConflict(String id, CalendarRow server,
      {CalendarRow? edited, String? expectedMutation}) => _serial(() async {
    final state = await _read();
    final attempts = calendarMap(state['attempts']);
    if (calendarMap(attempts[id])['sync_status'] != 'conflict') {
      throw StateError('فقط تعارض قطعی قابل حل است؛ نتیجه ارسال را دوباره بررسی کنید.');
    }
    final pending = calendarRows(state['pending']);
    if (!pending.any((row) => row['id'] == id)) throw StateError('تغییر محلی دیگر در صف نیست.');
    if (expectedMutation != null && pending.firstWhere((row) => row['id'] == id)['mutation_id'] != expectedMutation) {
      throw StateError('تغییر محلی هنگام مقایسه عوض شده است؛ دوباره مقایسه کنید.');
    }
    final item = calendarMap(server['item']);
    if (item.isNotEmpty) item['received_at'] = DateTime.now().toUtc().toIso8601String();
    if (edited != null && (server['deleted'] == true || item['version'] == null)) {
      throw StateError('رکورد سرور حذف شده است؛ ابتدا نسخه سرور را بپذیرید و مورد جدید بسازید.');
    }
    pending.removeWhere((row) => row['id'] == id);
    if (edited != null) {
      pending.add({...edited, 'id': id, 'version': item['version'], 'mutation_id': calendarId()});
    }
    final preferences = calendarMap(state['device_preferences']);
    if (edited != null) {
      preferences[id] = {
        'notification_enabled': edited['notification_enabled'] == true,
        'reminder_minutes': edited['reminder_minutes'] ?? 0,
      };
    }
    if (server['deleted'] == true) preferences.remove(id);
    attempts.remove(id);
    final ranges = calendarMap(state['ranges']);
    for (final key in ranges.keys.toList()) {
      final range = calendarMap(ranges[key]);
      final rows = calendarRows(range['items'])..removeWhere((row) => row['id'] == id);
      final bounds = key.split(':');
      if (item.isNotEmpty && bounds.length == 2 && calendarOverlaps(item, bounds[0], bounds[1])) rows.add(item);
      ranges[key] = {...range, 'items': rows};
    }
    final scheduled = calendarMap(state['scheduled_reminders'])..remove(id);
    if (item['kind'] == 'Reminder') scheduled[id] = item;
    await _write({...state, 'pending': pending, 'attempts': attempts,
      'ranges': ranges, 'scheduled_reminders': scheduled, 'device_preferences': preferences});
  });

  Future<void> holiday(CalendarRow item) async {
    if (!onlineSession) {
      throw StateError('مدیریت تعطیلی سازمانی نیاز به اتصال و مجوز سرور دارد.');
    }
    await _call('save_holiday', {'payload': jsonEncode(item)});
  }

  Future<CalendarRow> previewHoliday(CalendarRow item) =>
      _call('save_holiday', {'payload': jsonEncode({...item, 'preview': true})});

  Future<CalendarRow> importOfficial(CalendarRow payload) =>
      _call('import_official', {'payload': jsonEncode(payload)});

  Future<CalendarRow> manageWorkCalendar(CalendarRow payload) =>
      _call('save_work_calendar', {'payload': jsonEncode(payload)});

  Future<CalendarRow> getMeeting(String name) => _call('get_meeting', {'name': name});
  Future<CalendarRow> meetingPeople(String query, {String? cursor}) =>
      _call('get_meeting_people', {'query': query, 'start': cursor ?? '0'});
  Future<CalendarRow> saveMeeting(CalendarRow payload) =>
      _call('save_meeting', {'payload': jsonEncode(payload)});

  Future<void> readAlert(String id) async {
    if (!onlineSession) throw StateError('برای تأیید اعلان به سرور متصل شوید.');
    await _call('read_alert', {'name': id});
  }
}
