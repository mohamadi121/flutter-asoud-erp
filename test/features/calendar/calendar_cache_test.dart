import 'package:asoud_erp/features/calendar/calendar_cache.dart';
import 'package:asoud_erp/core/utils/persian_time_zone.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final event = <String, dynamic>{'id': 'meeting', 'source_type': 'Event',
    'kind': 'Meeting', 'date': '2026-12-01', 'end_date': '2026-12-20'};

  test('a cached month covers a week and preserves a refreshed multi-day event', () {
    final ranges = reconcileCalendarRanges({}, '2026-12-01', '2026-12-31', {'items': [event]});
    final refreshed = reconcileCalendarRanges(ranges, '2026-12-10', '2026-12-16',
      {'items': [{...event, 'title': 'Updated'}]});
    final week = readCalendarRanges(refreshed, '2026-12-02', '2026-12-08');
    expect(week['coverage_complete'], isTrue);
    expect((week['items'] as List).single['title'], 'Updated');
  });

  test('an authoritative deletion removes an overlapping record from every range', () {
    final ranges = reconcileCalendarRanges({}, '2026-12-01', '2026-12-31', {'items': [event]});
    final refreshed = reconcileCalendarRanges(ranges, '2026-12-10', '2026-12-16', {'items': []});
    expect(readCalendarRanges(refreshed, '2026-12-01', '2026-12-31')['items'], isEmpty);
  });

  test('adapter errors retain stale records; denial removes them', () {
    final ranges = reconcileCalendarRanges({}, '2026-12-01', '2026-12-31', {'items': [event]});
    final partial = reconcileCalendarRanges(ranges, '2026-12-10', '2026-12-16',
      {'items': [], 'source_status': {'Event': 'error'}});
    final rows = readCalendarRanges(partial, '2026-12-10', '2026-12-16')['items'] as List;
    expect(rows.single['stale'], isTrue);
    final denied = reconcileCalendarRanges(partial, '2026-12-10', '2026-12-16',
      {'items': [], 'source_status': {'Event': 'denied'}});
    expect(readCalendarRanges(denied, '2026-12-01', '2026-12-31')['items'], isEmpty);
  });

  test('a missing range is distinguishable from an authoritative empty range', () {
    expect(readCalendarRanges({}, '2026-12-01', '2026-12-07')['coverage_complete'], isFalse);
    final ranges = reconcileCalendarRanges({}, '2026-12-01', '2026-12-07', {'items': []});
    expect(readCalendarRanges(ranges, '2026-12-01', '2026-12-07')['coverage_complete'], isTrue);
  });

  test('today follows the site zone across midnight and rejects unknown zones', () {
    final instant = DateTime.utc(2026, 12, 31, 22);
    expect(dateInTimeZone('Asia/Tehran', at: instant), DateTime(2027, 1, 1));
    expect(dateInTimeZone('America/New_York', at: instant), DateTime(2026, 12, 31));
    expect(dateInTimeZone(null, at: instant), isNull);
  });
}
