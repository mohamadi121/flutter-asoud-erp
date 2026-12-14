import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:math';

import '../../core/config/app_config.dart';
import '../../core/network/frappe_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/offline/session_preferences.dart';
import 'form_runtime/schema_migration.dart';
import 'execution_contract.dart';

typedef FormMap = Map<String, dynamic>;
abstract interface class FormAttachmentPolicy {
  bool get allowUploads;
  bool get appendUploads;
  String fileLabel(Object? value);
}
FormMap formMap(Object? value) =>
    Map<String, dynamic>.from(value as Map? ?? {});
List<FormMap> formMaps(Object? value) =>
    (value as List? ?? []).map(formMap).toList();
FormMap copyForm(FormMap value) => formMap(jsonDecode(jsonEncode(value)));
String newFormId() {
  final rng = Random.secure();
  const letters = 'abcdefghijklmnopqrstuvwxyz';
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final first = letters[rng.nextInt(letters.length)];
  final rest =
      List.generate(15, (_) => chars[rng.nextInt(chars.length)]).join();
  return '$first$rest';
}

class FormRepository {
  FormRepository(this.client, this.company);
  final FrappeApiClient client;
  final String company;
  SessionPreferences get _preferences => SessionPreferences(client);
  String? _scope;
  static Future<void>? _writes;
  Future<void> _persist(Future<void> Function() work) {
    final previous = _writes;
    final next = previous == null ? Future<void>.sync(work) : previous.then((_) => work());
    final settled = next.then<void>((_) {}, onError: (Object _) {});
    _writes = settled;
    settled.then((_) {
      if (identical(_writes, settled)) _writes = null;
    });
    return next;
  }

  Future<String> scope() async {
    final user = client.isAuthenticated
        ? (await client.getCurrentUser()).userId
        : '__local__';
    final server = client is FrappeClient
        ? (client as FrappeClient).serverIdentity
        : AppConfig.erpNextBaseUrl;
    final key =
        'asoud_forms_v1:${Uri.encodeComponent(server)}:${Uri.encodeComponent(user)}:${Uri.encodeComponent(company)}';
    if (_scope != null && _scope != key) {
      throw StateError('حساب یا سرور تغییر کرده است؛ صفحه را دوباره باز کنید.');
    }
    _scope = key;
    return key;
  }

  Future<dynamic> call(String method, [FormMap data = const {}]) async =>
      (await callEnvelope(method, data))['data'];

  /// The whole `success(data, meta)` envelope, for callers that need `meta`.
  Future<FormMap> callEnvelope(String method, [FormMap data = const {}]) async {
    await scope();
    // Publication is deliberately not placed in the generic automatic retry queue.
    final response = await client.callMethod(
      'asoud_erp.api.v1.forms.$method',
      data: data,
    );
    final envelope = formMap(response['message']);
    if (envelope['ok'] != true) {
      throw const ApiException.protocol();
    }
    return envelope;
  }

  /// Rows `{name, label, extra}` of `forms.get_link_options` and `meta.reason`.
  Future<({List<FormMap> rows, String? reason})> linkOptions(
    FormMap args,
  ) async {
    final envelope = await callEnvelope('get_link_options', args);
    return (
      rows: formMaps(envelope['data']),
      reason: formMap(envelope['meta'])['reason'] as String?,
    );
  }

  Future<List<FormMap>> employeeSchedule({
    required String fromDate,
    required String toDate,
    String? employee,
    String? form,
    String? field,
  }) async {
    if (!client.isAuthenticated) return const [];
    return formMaps(await call('employee_schedule', {
      'company': company,
      'from_date': fromDate,
      'to_date': toDate,
      if (employee != null && employee.isNotEmpty) 'employee': employee,
      if (employee != null && employee.isNotEmpty && form != null && form.isNotEmpty) 'form': form,
      if (employee != null && employee.isNotEmpty && field != null && field.isNotEmpty) 'field': field,
    }));
  }

  bool unavailable(Object error) =>
      error is ApiException &&
      (error.kind == ApiFailureKind.network ||
          error.kind == ApiFailureKind.timeout ||
          (error.kind == ApiFailureKind.server &&
              const [502, 503, 504].contains(error.statusCode)));

  Future<List<FormMap>> executionKinds() async {
    if (!client.isAuthenticated) return [];
    return formMaps(await call('execution_kinds'));
  }

  Future<List<FormMap>> drafts() async {
    final key = await scope();
    final raw = await _preferences.read('$key:drafts');
    return raw == null ? [] : formMaps(jsonDecode(raw));
  }

  Future<void> keepDraft(FormMap record) => _persist(() async {
        final rows = await drafts();
        rows.removeWhere((r) =>
            r['client_id'] == record['client_id'] ||
            (record['name'] != null && r['name'] == record['name']));
        rows.insert(0, copyForm(record));
        final saved = await _preferences.write(
          '$_scope:drafts',
          jsonEncode(rows),
        );
        if (!saved) {
          throw StateError('ذخیره روی دستگاه ناموفق بود.');
        }
      });

  Future<void> discardDraft(String id) => _persist(() async {
        final rows = await drafts();
        rows.removeWhere((r) => r['client_id'] == id);
        await _preferences.write(
          '$_scope:drafts',
          jsonEncode(rows),
        );
      });

  Future<FormMap?> entryDraft(String name) async {
    final key = await scope();
    final raw = await _preferences.read('$key:entry:$name');
    return raw == null ? null : formMap(jsonDecode(raw));
  }

  Future<void> saveEntryDraft(String name, FormMap data) => _persist(() async {
        final key = await scope();
        if (!await _preferences.write('$key:entry:$name', jsonEncode(data))) {
          throw StateError('ذخیره پیش‌نویس ثبت ناموفق بود.');
        }
      });

  Future<void> discardEntryDraft(String name) => _persist(() async {
        final key = await scope();
        await _preferences.remove('$key:entry:$name');
      });

  Future<FormMap> save(FormMap record) async {
    final prepared = {
      ...record,
      'schema': migrateFormSchema(formMap(record['schema'])),
    };
    await keepDraft(prepared);
    if (!client.isAuthenticated) {
      return {...prepared, 'local': true};
    }
    try {
      final form = formMap(prepared['schema']);
      final catalog = form['execution'] == null ? <FormMap>[] : await executionKinds();
      final problems = executionProblems(form, catalog);
      if (problems.isNotEmpty) {
        throw ApiException(kind: ApiFailureKind.validation,
            message: problems.join('\n'), statusCode: 417);
      }
      final result = formMap(
        await call('save_form', {
          'company': company,
          'schema': jsonEncode(prepared['schema']),
          'name': prepared['name'],
          'client_id': prepared['client_id'],
          'expected_version': prepared['draft_version'] ?? 0,
        }),
      );
      await discardDraft('${prepared['client_id']}');
      return {...result, 'client_id': prepared['client_id']};
    } catch (error) {
      if (!unavailable(error)) {
        rethrow;
      }
      return {...prepared, 'local': true};
    }
  }

  Future<List<FormMap>> list(String kind, {bool manage = true}) async {
    final key = await scope();
    final cacheKey = '$key:$kind:$manage';
    List<FormMap> rows;
    try {
      rows = formMaps(
        await call('list_forms', {
          'company': company,
          'kind': kind,
          'manage': manage ? 1 : 0,
        }),
      );
      if (manage) {
        await _preferences.write(cacheKey, jsonEncode(rows));
      }
    } catch (error) {
      if (!manage || (!unavailable(error) && client.isAuthenticated)) {
        rethrow;
      }
      rows = formMaps(jsonDecode(await _preferences.read(cacheKey) ?? '[]'))
          .map((r) => {...r, 'cached': true})
          .toList();
    }
    if (manage) {
      final local = (await drafts())
          .where((r) => formMap(r['schema'])['kind'] == kind)
          .toList();
      rows = rows
          .where(
            (r) =>
                !local.any((l) => l['name'] != null && l['name'] == r['name']),
          )
          .toList();
      rows.insertAll(0, local.map((r) => {...r, 'local': true}));
    }
    return rows.map(migrateFormRecord).toList();
  }

  Future<({bool allowed, List<FormMap> rows})> registrationList(String kind) async {
    final envelope = await callEnvelope('list_forms', {'company': company, 'kind': kind, 'manage': 0});
    Never invalid(String reason, String message) {
      developer.log('list_forms: $reason', name: 'asoud.forms', level: 900);
      throw ApiException(kind: ApiFailureKind.protocol, code: 'INVALID_RESPONSE', message: message);
    }

    final meta = envelope['meta'];
    if (meta is! Map || meta['api_version'] != 'v1') {
      invalid('unexpected_catalog_api_version',
          'پاسخ سرور با صفحهٔ فرم‌های قابل ثبت سازگار نیست. از مدیر سامانه بخواهید افزونهٔ آسود را بررسی کند.');
    }
    if (!meta.containsKey('registration_allowed')) {
      invalid('missing_registration_capability',
          'سرور وضعیت اجازهٔ ثبت فرم‌ها را اعلام نمی‌کند. از مدیر سامانه بخواهید افزونهٔ آسود را به‌روزرسانی کند.');
    }
    final permission = meta['registration_allowed'];
    final allowed = permission == true || permission == 1;
    final rows = envelope['data'];
    if ((permission is! bool && permission != 0 && permission != 1) ||
        rows is! List || rows.any((row) => row is! Map) || (!allowed && rows.isNotEmpty)) {
      invalid('malformed_catalog',
          'پاسخ سرور برای فرم‌های قابل ثبت ناقص است. دوباره تلاش کنید.');
    }
    return (allowed: allowed, rows: formMaps(rows).map(migrateFormRecord).toList());
  }
}
