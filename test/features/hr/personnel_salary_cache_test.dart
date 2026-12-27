import 'package:asoud_erp/features/hr/data/personnel_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('offline history retains employment but removes salary details and nested amounts', () {
    final cached = personnelCacheMap({
      'history': [{'kind': 'salary', 'details': 'حقوق · 120000'}, {'kind': 'employment', 'details': 'شروع همکاری'}],
      'salary': {'base': 120000},
      'nested': {'amount': 10, 'previous_amount': 5, 'title': 'سابقه'},
      'fixed_history': [{'changes': [['base', 10, 20]]}],
    });
    expect(cached['history'], [{'kind': 'employment', 'details': 'شروع همکاری'}]);
    expect(cached.containsKey('salary'), isFalse);
    expect(cached.containsKey('fixed_history'), isFalse);
    expect(cached['nested'], {'title': 'سابقه'});
  });
}
