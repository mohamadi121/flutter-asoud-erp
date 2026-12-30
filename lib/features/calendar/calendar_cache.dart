/// Ranges prove coverage per source; failed reads never prove an empty day.
typedef CalendarCacheRow = Map<String, dynamic>;

bool calendarOverlaps(CalendarCacheRow row, String from, String to) =>
    '${row['date']}'.compareTo(to) <= 0 &&
    '${row['end_date'] ?? row['date']}'.compareTo(from) >= 0;

List<CalendarCacheRow> _rows(Object? value) => (value as List? ?? [])
    .map((row) => Map<String, dynamic>.from(row as Map)).toList();

String calendarSource(CalendarCacheRow row) =>
    '${row['source_type'] ?? row['kind']}';

Map<String, dynamic> _statuses(CalendarCacheRow response) {
  final statuses = Map<String, dynamic>.from(response['source_status'] as Map? ?? {});
  // Older servers omit statuses for personal/display rows. Their enclosing
  // request is atomic, so a successful legacy response covers those sources.
  if (response['partial'] == true) return statuses;
  for (final source in ['Reminder', 'PersonalDay', 'Organization', 'Official']) {
    statuses.putIfAbsent(source, () => 'ok');
  }
  if ((response['source_status'] as Map? ?? {}).isEmpty) {
    statuses['*'] = (response['source_warnings'] as List? ?? []).isEmpty ? 'ok' : 'error';
  }
  return statuses;
}

String _status(Map<String, dynamic> statuses, String source) =>
    '${statuses[source] ?? statuses['*'] ?? 'unknown'}';

Map<String, dynamic> reconcileCalendarRanges(Map<String, dynamic> ranges,
    String from, String to, CalendarCacheRow response) {
  final status = _statuses(response);
  final now = DateTime.now().toUtc().toIso8601String();
  final fresh = _rows(response['items'])
      .where((row) => _status(status, calendarSource(row)) != 'denied')
      .map((row) => <String, dynamic>{...row, 'received_at': now}).toList();
  final byId = {for (final row in fresh) '${row['id']}': row};
  final retained = <String, CalendarCacheRow>{};
  final result = <String, dynamic>{};
  for (final entry in ranges.entries) {
    final previous = Map<String, dynamic>.from(entry.value as Map);
    final previousStatus = _statuses(previous);
    final previousFetched = Map<String, dynamic>.from(previous['source_fetched_at'] as Map? ?? {});
    for (final source in status.keys.where((key) => status[key] == 'denied')) {
      previousStatus[source] = 'denied';
      previousFetched.remove(source);
    }
    final rows = <CalendarCacheRow>[];
    for (final row in _rows(previous['items'])) {
      final source = calendarSource(row);
      if (_status(status, source) == 'denied') continue;
      final incoming = byId['${row['id']}'];
      if (incoming != null) {
        rows.add(incoming);
      } else if (response['partial'] == true && !status.containsKey(source)) {
        rows.add(row);
        if (calendarOverlaps(row, from, to)) retained['${row['id']}'] = row;
      } else if (calendarOverlaps(row, from, to)) {
        if (_status(status, source) != 'ok') {
          final stale = {...row, 'stale': true};
          rows.add(stale);
          retained['${row['id']}'] = stale;
        }
      } else {
        rows.add(row);
      }
    }
    result[entry.key] = {...previous, 'source_status': previousStatus,
      'source_fetched_at': previousFetched, 'items': rows};
  }
  final previous = Map<String, dynamic>.from(result['$from:$to'] as Map? ?? {});
  final validAt = Map<String, dynamic>.from(previous['source_fetched_at'] as Map? ?? {});
  if (previous.isNotEmpty && response['partial'] != true) {
    for (final source in _statuses(previous).keys) {
      status.putIfAbsent(source, () => _status(status, source));
    }
  }
  for (final source in status.keys) {
    if (status[source] == 'ok') validAt[source] = now;
    if (status[source] != 'ok') validAt.remove(source);
  }
  result.remove('$from:$to');
  result['$from:$to'] = {
    ...previous, ...response, 'partial': response['partial'] == true,
    'source_status': {...(previous.isEmpty ? <String, dynamic>{} : _statuses(previous)), ...status}, 'source_fetched_at': validAt,
    'items': [...retained.values, ...fresh], 'fetched_at': now,
  };
  while (result.length > 24) { result.remove(result.keys.first); }
  return result;
}

Map<String, dynamic> readCalendarRanges(
    Map<String, dynamic> ranges, String from, String to) {
  final rows = <String, CalendarCacheRow>{};
  final byDay = <String, Map<String, String>>{};
  final sources = <String>{};
  final warnings = <String>{};
  final fetched = <String, dynamic>{};
  final fetchedByDay = <String, Map<String, String>>{};
  Map<String, dynamic> metadata = {};
  for (final entry in ranges.entries) {
    final value = Map<String, dynamic>.from(entry.value as Map);
    final status = _statuses(value);
    final bounds = entry.key.split(':');
    if (bounds.length != 2 || bounds[0].compareTo(to) > 0 || bounds[1].compareTo(from) < 0) continue;
    metadata = {...metadata, ...value};
    sources.addAll(status.keys);
    warnings.addAll((value['source_warnings'] as List? ?? []).map((value) => '$value'));
    final timestamps = Map<String, dynamic>.from(value['source_fetched_at'] as Map? ?? {});
    for (final row in _rows(value['items'])) {
      if (calendarOverlaps(row, from, to)) rows['${row['id']}'] = row;
    }
    final first = DateTime.parse('${bounds[0]}T00:00:00Z');
    final last = DateTime.parse('${bounds[1]}T00:00:00Z');
    for (var day = first; !day.isAfter(last); day = day.add(const Duration(days: 1))) {
      final key = day.toIso8601String().substring(0, 10);
      fetchedByDay[key] = {
        ...?fetchedByDay[key],
        for (final source in status.keys) if (timestamps[source] is String) source: timestamps[source] as String,
      };
      byDay[key] = {
        for (final source in {...?byDay[key]?.keys, ...status.keys})
          source: status.containsKey(source) || status.containsKey('*')
              ? _status(status, source)
              : value['partial'] == true
                  ? (byDay[key]?[source] ?? 'unknown')
                  : 'unknown',
      };
    }
  }
  final aggregate = <String, String>{};
  for (final source in sources) {
    var result = 'ok';
    for (var day = DateTime.parse('${from}T00:00:00Z');
        !day.isAfter(DateTime.parse('${to}T00:00:00Z'));
        day = day.add(const Duration(days: 1))) {
      final status = byDay[day.toIso8601String().substring(0, 10)];
      final state = status?[source] ?? status?['*'] ?? 'unknown';
      if (state != 'ok') result = state;
      final timestamp = fetchedByDay[day.toIso8601String().substring(0, 10)]?[source];
      if (timestamp != null && (fetched[source] == null || timestamp.compareTo(fetched[source] as String) < 0)) {
        fetched[source] = timestamp;
      }
    }
    aggregate[source] = result;
    if (result != 'ok') fetched.remove(source);
  }
  rows.removeWhere((_, row) => aggregate[calendarSource(row)] == 'denied');
  return {...metadata, 'items': rows.values.toList(), 'source_status': aggregate,
    'source_warnings': aggregate.values.any((value) => !['ok', 'unavailable', 'denied'].contains(value)) ? warnings.toList() : <String>[], 'source_fetched_at': fetched,
    'coverage_complete': aggregate.isNotEmpty && aggregate.values.every((value) => value == 'ok')};
}
