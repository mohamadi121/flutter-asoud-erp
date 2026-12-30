import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The journal stores request metadata only. It never stores drafts, reports,
/// attachments, credentials, or data that could be replayed as a mutation.
class DirectiveReceiptJournal {
  const DirectiveReceiptJournal();
  static const _storage = FlutterSecureStorage();
  String _prefix(String scope) => 'asoud-directive-receipt-v1:$scope:';

  Future<void> record(String scope, String key, String action) =>
      _storage.write(key: '${_prefix(scope)}$key', value: action);

  Future<void> forget(String scope, String key) =>
      _storage.delete(key: '${_prefix(scope)}$key');

  Future<Map<String, String>> pending(String scope) async {
    final prefix = _prefix(scope);
    final all = await _storage.readAll();
    return {
      for (final entry in all.entries)
        if (entry.key.startsWith(prefix))
          entry.key.substring(prefix.length): entry.value,
    };
  }
}
