import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/frappe_client.dart';

/// Stores a receipt locator and payload fingerprint, never the command data.
/// A retry is initiated by the user and queries the receipt before any write.
class WorkflowPendingOperation {
  const WorkflowPendingOperation();

  static const _storage = FlutterSecureStorage();
  static final _running = <String>{};
  static final _random = Random.secure();
  static final _transient = Expando<Map<String, String>>();

  static String newRequestId() => 'workflow-${List.generate(24,
      (_) => _random.nextInt(16).toRadixString(16)).join()}';

  static Object? _canonical(Object? value) {
    if (value is Map<String, dynamic>) {
      final keys = value.keys.toList()..sort();
      return {for (final key in keys) key: _canonical(value[key])};
    }
    if (value is List) return value.map(_canonical).toList();
    return value;
  }

  static String _digest(String value) =>
      sha256.convert(utf8.encode(value)).toString();

  static bool _uncertain(Object error) => error is! ApiException || {
    ApiFailureKind.network, ApiFailureKind.timeout, ApiFailureKind.server,
    ApiFailureKind.protocol, ApiFailureKind.cancelled,
    ApiFailureKind.responseTooLarge, ApiFailureKind.unauthenticated,
  }.contains(error.kind);

  Future<T> run<T>(
    Map<String, dynamic> payload,
    Future<T> Function(Map<String, dynamic>) send, {
    required FrappeApiClient client,
    required String operation,
    required T Function(Map<String, dynamic>) decode,
    String? target,
    String? company,
    T Function()? whenNoReceipt,
  }) async {
    final transport = client is FrappeClient ? client : null;
    final generation = transport?.queueContext;
    final selectedOffice = transport?.queueOffice;
    final office = company?.isNotEmpty == true ? company : selectedOffice;
    final scope = transport?.officeCacheScope();
    if (transport != null &&
        (scope == null || office == null || transport.isRepresentingPersonnel)) {
      throw FrappeClient.queueContextChanged;
    }
    void requireScope() {
      if (transport != null &&
          (transport.queueContext != generation ||
              transport.officeCacheScope() != scope ||
              transport.isRepresentingPersonnel)) {
        throw FrappeClient.queueContextChanged;
      }
    }

    final key = 'asoud-workflow-receipt-v1:${_digest(jsonEncode([
      transport?.serverIdentity, transport?.localStorageUserId,
      office, operation, target, if (scope == null) identityHashCode(client),
    ]))}';
    if (!_running.add(key)) {
      throw const ApiException(kind: ApiFailureKind.conflict,
        message: 'ثبت عملیات قبلی هنوز در حال انجام است.');
    }
    try {
      final transient = scope == null ? (_transient[client] ??= {}) : null;
      Future<void> clear() async {
        if (transient == null) {
          await _storage.delete(key: key);
        } else {
          transient.remove(key);
        }
      }

      final fingerprint = _digest(jsonEncode(_canonical(payload)));
      String? requestId;
      final stored = transient == null ? await _storage.read(key: key) : transient[key];
      requireScope();
      if (stored != null) {
        final pending = jsonDecode(stored);
        if (pending is! Map ||
            pending['request_id'] is! String || pending['fingerprint'] is! String) {
          throw const ApiException.protocol();
        }
        requestId = pending['request_id'] as String;
        final receipt = await client.callAsoudMethod(
          'asoud_erp.api.v1.workflow_operations.get_receipt',
          data: {'company': office, 'operation': operation,
            'request_id': requestId, if (target != null) 'target': target},
        );
        requireScope();
        if (receipt is! Map) throw const ApiException.protocol();
        final sameRequest = pending['fingerprint'] == fingerprint;
        if (receipt['state'] == 'completed' && receipt['result'] is Map) {
          if (!sameRequest && whenNoReceipt == null) {
            await clear();
            requireScope();
            throw const ApiException(kind: ApiFailureKind.conflict,
              message: 'عملیات قبلی ثبت شده است. وضعیت را تازه کنید و سپس دوباره اقدام کنید.');
          }
          final result = decode(Map<String, dynamic>.from(receipt['result'] as Map));
          await clear();
          requireScope();
          return result;
        }
        if (receipt['state'] != 'unknown') throw const ApiException.protocol();
        if (whenNoReceipt != null) return whenNoReceipt();
        if (!sameRequest) {
          throw const ApiException(kind: ApiFailureKind.conflict,
            message: 'نتیجهٔ ثبت قبلی هنوز مشخص نیست. برای بازیابی، همان اطلاعات قبلی را دوباره ثبت کنید.');
        }
      }
      if (whenNoReceipt != null) return whenNoReceipt();

      requestId ??= newRequestId();
      if (stored == null) {
        final value = jsonEncode({
          'request_id': requestId, 'fingerprint': fingerprint,
        });
        if (transient == null) {
          await _storage.write(key: key, value: value);
        } else {
          transient[key] = value;
        }
      }
      requireScope();
      try {
        final result = await send({...payload, 'request_id': requestId});
        requireScope();
        await clear();
        requireScope();
        return result;
      } catch (error) {
        if (!_uncertain(error)) {
          await clear();
        }
        rethrow;
      }
    } finally {
      _running.remove(key);
    }
  }
}
