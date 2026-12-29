import 'dart:convert';

import 'package:asoud_erp/features/calendar/calendar_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storage = FlutterSecureStorage();
  late CalendarRepository repository;
  late String key;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    repository = CalendarRepository(null, 'office');
    key = await repository.notificationScope();
  });

  test('legacy cache expires without deleting pending mutations during secure migration', () async {
    final old = DateTime.now().toUtc().subtract(const Duration(days: 8)).toIso8601String();
    const pending = {'id': 'local', 'title': 'draft', 'mutation_id': 'same-retry'};
    SharedPreferences.setMockInitialValues({key: jsonEncode({
      'pending': [pending],
      'ranges': {'2026-01-01:2026-01-31': {'fetched_at': old, 'items': []}},
      'scheduled_reminders': {'remote': {'received_at': old}},
    })});
    expect(await repository.pendingItems(), [pending]);
    expect((await SharedPreferences.getInstance()).containsKey(key), isFalse);
    final stored = jsonDecode((await storage.read(key: key))!) as Map;
    expect(stored['pending'], [pending]);
    expect(stored['ranges'], isEmpty);
    expect(stored['scheduled_reminders'], isEmpty);
  });

  test('conflict edit uses current server version and a new mutation receipt', () async {
    await storage.write(key: key, value: jsonEncode({
      'pending': [{'id': 'local', 'title': 'local title', 'mutation_id': 'old', 'version': 'v1'}],
      'attempts': {'local': {'sync_status': 'conflict'}},
    }));
    await repository.resolveConflict('local', {'item': {'id': 'local', 'version': 'v2'}},
      edited: {'id': 'local', 'title': 'reviewed title'});
    final pending = (await repository.pendingItems()).single;
    expect(pending['version'], 'v2');
    expect(pending['title'], 'reviewed title');
    expect(pending['mutation_id'], matches(RegExp(r'^[a-f0-9]{24}$')));
    expect(pending['mutation_id'], isNot('old'));
    expect(pending.containsKey('sync_status'), isFalse);
  });

  test('conflict replacement updates device preferences atomically', () async {
    await storage.write(key: key, value: jsonEncode({
      'pending': [{'id': 'local', 'mutation_id': 'old', 'version': 'v1'}],
      'attempts': {'local': {'sync_status': 'conflict'}},
      'device_preferences': {'local': {'notification_enabled': false, 'reminder_minutes': 0}},
    }));
    await repository.resolveConflict('local', {'item': {'id': 'local', 'version': 'v2'}},
      expectedMutation: 'old', edited: {'notification_enabled': true, 'reminder_minutes': 30});
    final state = jsonDecode((await storage.read(key: key))!) as Map;
    expect(state['device_preferences']['local'], {'notification_enabled': true, 'reminder_minutes': 30});
    expect(state['pending'].single['version'], 'v2');
  });

  test('accepting server preserves independent device settings', () async {
    await storage.write(key: key, value: jsonEncode({
      'pending': [{'id': 'local', 'mutation_id': 'old'}],
      'attempts': {'local': {'sync_status': 'conflict'}},
      'device_preferences': {'local': {'notification_enabled': true, 'reminder_minutes': 15}},
    }));
    await repository.resolveConflict('local', {'item': {'id': 'local', 'version': 'v2'}});
    final state = jsonDecode((await storage.read(key: key))!) as Map;
    expect(state['device_preferences']['local']['reminder_minutes'], 15);
    expect(state['pending'], isEmpty);
  });

  test('an uncertain send cannot be replaced by conflict resolution', () async {
    final state = {
      'pending': [{'id': 'local', 'mutation_id': 'must-retry-same'}],
      'attempts': {'local': {'sync_status': 'uncertain'}},
    };
    await storage.write(key: key, value: jsonEncode(state));
    await expectLater(repository.resolveConflict('local', {'deleted': true}), throwsStateError);
    final pending = (await repository.pendingItems()).single;
    expect(pending['mutation_id'], 'must-retry-same');
    expect(pending['sync_status'], 'uncertain');
  });

  test('a comparison cannot discard a newer local mutation', () async {
    await storage.write(key: key, value: jsonEncode({
      'pending': [{'id': 'local', 'mutation_id': 'newer'}],
      'attempts': {'local': {'sync_status': 'conflict'}},
    }));
    await expectLater(repository.resolveConflict('local', {'deleted': true},
      expectedMutation: 'older'), throwsStateError);
    expect((await repository.pendingItems()).single['mutation_id'], 'newer');
  });
}
