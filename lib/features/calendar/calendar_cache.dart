/// Cache reconciliation is record-based; ranges only describe proven coverage.
typedef CalendarCacheRow = Map<String, dynamic>;

bool calendarOverlaps(CalendarCacheRow row, String from, String to) =>
    '${row['date']}'.compareTo(to) <= 0 &&
    '${row['end_date'] ?? row['date']}'.compareTo(from) >= 0;

List<CalendarCacheRow> _rows(Object? value) => (value as List? ?? [])
    .map((row) => Map<String, dynamic>.from(row as Map)).toList();

String calendarSource(CalendarCacheRow row) =>
    '${row['source_type'] ?? row['kind']}';

Map<String, dynamic> reconcileCalendarRanges(Map<String, dynamic> ranges,
    String from, String to, CalendarCacheRow response) {
  final fresh = _rows(response['items']);
  final status = Map<String, dynamic>.from(response['source_status'] as Map? ?? {});
  final legacyPartial = status.isEmpty &&
      (response['source_warnings'] as List? ?? []).isNotEmpty;
  final byId = {for (final row in fresh) '${row['id']}': row};
  final retained = <String, CalendarCacheRow>{};
  final result = <String, dynamic>{};
  for (final entry in ranges.entries) {
    final previous = Map<String, dynamic>.from(entry.value as Map);
    final rows = <CalendarCacheRow>[];
    for (final row in _rows(previous['items'])) {
      final source = calendarSource(row);
      // Revoked access must also remove rows outside the current viewport.
      if (status[source] == 'denied') continue;
      final incoming = byId['${row['id']}'];
      if (incoming != null) {
        rows.add(incoming);
      } else if (calendarOverlaps(row, from, to)) {
        if (status[source] == 'error' || legacyPartial) {
          final stale = {...row, 'stale': true};
          rows.add(stale);
          retained['${row['id']}'] = stale;
        }
      } else {
        rows.add(row);
      }
    }
    result[entry.key] = {...previous, 'items': rows};
  }
  result.remove('$from:$to');
  result['$from:$to'] = {
    ...response,
    'items': [...retained.values, ...fresh],
    'fetched_at': DateTime.now().toUtc().toIso8601String(),
  };
  while (result.length > 24) {
    result.remove(result.keys.first);
  }
  return result;
}

Map<String, dynamic> readCalendarRanges(
    Map<String, dynamic> ranges, String from, String to) {
  final rows = <String, CalendarCacheRow>{};
  final covered = <String>{};
  Map<String, dynamic> metadata = {};
  for (final entry in ranges.entries) {
    final bounds = entry.key.split(':');
    if (bounds.length != 2 || bounds[0].compareTo(to) > 0 || bounds[1].compareTo(from) < 0) continue;
    final value = Map<String, dynamic>.from(entry.value as Map);
    metadata = value;
    for (final row in _rows(value['items'])) {
      if (calendarOverlaps(row, from, to)) rows['${row['id']}'] = row;
    }
    final first = DateTime.parse('${bounds[0]}T00:00:00Z');
    final last = DateTime.parse('${bounds[1]}T00:00:00Z');
    for (var day = first; !day.isAfter(last); day = day.add(const Duration(days: 1))) {
      covered.add(day.toIso8601String().substring(0, 10));
    }
  }
  var complete = true;
  for (var day = DateTime.parse('${from}T00:00:00Z');
      !day.isAfter(DateTime.parse('${to}T00:00:00Z'));
      day = day.add(const Duration(days: 1))) {
    if (!covered.contains(day.toIso8601String().substring(0, 10))) complete = false;
  }
  return {...metadata, 'items': rows.values.toList(), 'coverage_complete': complete};
}
