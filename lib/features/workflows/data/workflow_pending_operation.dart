import 'dart:convert';
import 'dart:math';

import '../../../core/network/api_exception.dart';

/// Keeps one uncertain command intact until its original result is recovered.
/// A successful command is cleared, allowing an intentional repeat with a new id.
class WorkflowPendingOperation {
  Map<String, dynamic>? _pending;
  bool _running = false;

  static dynamic _canonical(dynamic value) {
    if (value is Map) {
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
      return {for (final key in keys) key: _canonical(value[key])};
    }
    if (value is List) return value.map(_canonical).toList();
    return value;
  }

  static bool _uncertain(Object error) => error is! ApiException || {
    ApiFailureKind.network, ApiFailureKind.timeout, ApiFailureKind.server,
    ApiFailureKind.protocol, ApiFailureKind.cancelled,
    ApiFailureKind.responseTooLarge,
  }.contains(error.kind);

  Future<T> run<T>(Map<String, dynamic> payload,
      Future<T> Function(Map<String, dynamic>) send) async {
    if (_running) throw StateError('ثبت عملیات قبلی هنوز در حال انجام است.');
    _running = true;
    final canonical = jsonEncode(_canonical(payload));
    final previous = _pending;
    final changed = previous != null &&
        jsonEncode(_canonical({...previous}..remove('request_id'))) != canonical;
    final request = previous ?? {
      ...Map<String, dynamic>.from(jsonDecode(canonical) as Map),
      'request_id': 'workflow-${List.generate(24, (_) => Random.secure().nextInt(16).toRadixString(16)).join()}',
    };
    _pending = request;
    try {
      final result = await send(request);
      _pending = null;
      if (changed) {
        throw const ApiException(kind: ApiFailureKind.conflict,
          message: 'نتیجهٔ عملیات قبلی بازیابی شد؛ عملیات جدید ثبت نشد. ابتدا وضعیت را تازه کنید.');
      }
      return result;
    } catch (error) {
      if (!_uncertain(error)) _pending = null;
      rethrow;
    } finally {
      _running = false;
    }
  }
}
