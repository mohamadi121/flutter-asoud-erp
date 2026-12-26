import 'dart:convert';
import 'dart:math';

import '../../../core/network/api_exception.dart';

/// One logical mutation retains its ID until a definitive server answer.
/// Payload keys are recursively ordered, so map insertion order is irrelevant.
class WorkflowMutationAttempts {
  final _pending = <String, String>{};
  final _running = <String, Future<Object?>>{};

  static Object? _canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
      return {for (final key in keys) key: _canonical(value[key])};
    }
    if (value is List) return value.map(_canonical).toList();
    return value;
  }

  static bool outcomeUnknown(Object error) => error is! ApiException || const {
    ApiFailureKind.timeout, ApiFailureKind.network, ApiFailureKind.server,
    ApiFailureKind.protocol, ApiFailureKind.cancelled, ApiFailureKind.responseTooLarge,
  }.contains(error.kind);

  Future<T> run<T>(String operation, Map<String, dynamic> payload,
      Future<T> Function(Map<String, dynamic>) send) async {
    // Freeze mutable form values before the network await.
    final frozen = Map<String, dynamic>.from(_canonical(payload) as Map);
    final key = jsonEncode([operation, frozen]);
    final running = _running[key];
    if (running != null) return await running as T;
    final random = Random.secure();
    final id = _pending.putIfAbsent(key, () =>
      'wf-${List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}');
    final future = _send(key, {...frozen, 'request_id': id}, send);
    _running[key] = future;
    try {
      return await future;
    } finally {
      _running.remove(key);
    }
  }

  Future<T> _send<T>(String key, Map<String, dynamic> payload,
      Future<T> Function(Map<String, dynamic>) send) async {
    try {
      final result = await send(payload);
      _pending.remove(key);
      return result;
    } catch (error) {
      if (!outcomeUnknown(error)) _pending.remove(key);
      rethrow;
    }
  }
}
