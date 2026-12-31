import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';

import '../config/app_config.dart';
import '../offline/offline_mutation_store.dart';
import '../offline/private_upload_policy.dart';
import '../offline/local_database_store.dart';
import '../offline/session_record_store.dart';
import '../offline/queued_offline_exception.dart';
import '../utils/failure_message.dart';
import 'api_exception.dart';
import 'session_vault.dart';
import '../offline/offline_failure.dart';
import '../../features/calendar/calendar_device_notifications.dart';

Uint8List decodeFileContent(Object? encoded, {int limit = 10 * 1024 * 1024}) {
  if (encoded is! String || encoded.isEmpty ||
      encoded.length > ((limit + 2) ~/ 3) * 4) {
    throw const ApiException.protocol();
  }
  try {
    final bytes = base64Decode(encoded);
    if (bytes.isEmpty || bytes.length > limit) throw const ApiException.protocol();
    return bytes;
  } on FormatException {
    throw const ApiException.protocol();
  }
}

class FrappeSession {
  const FrappeSession({required this.userId, required this.fullName});

  final String userId;
  final String fullName;
}

/// Server method that revokes the current session (`session.logout`).
const sessionLogoutMethod = 'asoud_erp.api.v1.session.logout';

const _sessionBootstrapPaths = {
  '/api/method/asoud_erp.api.v1.session.login_state',
  '/api/method/asoud_erp.api.v1.auth.current_user',
};
const secretariatCreateMethod = 'asoud_erp.api.v1.secretariats.create_secretariat';
const _onlinePersonnelMethods = {
  'asoud_erp.api.v1.correspondence.save_correspondence',
  'asoud_erp.api.v1.correspondence.mark_correspondence_read',
  'asoud_erp.api.v1.correspondence.archive_correspondence',
  'asoud_erp.api.v1.personnel_file.update_announcement',
  'asoud_erp.api.v1.personnel_file.mark_announcement_read',
  'asoud_erp.api.v1.workflow_runtime.mark_all_workflow_notifications_read',
  'asoud_erp.api.v1.hr_onboarding.register_personnel',
  'asoud_erp.api.v1.hr_onboarding.manage_personnel_account',
  'asoud_erp.api.v1.hr_onboarding.issue_temporary_password',
  'asoud_erp.api.v1.party.review_person_identity',
  'asoud_erp.api.v1.employment_contracts.save_contract_draft',
  'asoud_erp.api.v1.employment_contracts.finalize_contract',
  'asoud_erp.api.v1.employment_contracts.save_contract_template',
  'asoud_erp.api.v1.employment_contracts.publish_contract_template',
  'asoud_erp.api.v1.personnel_file.save_contract',
  'asoud_erp.api.v1.personnel_file.save_insurance',
};

// Only transports created by representPersonnel may use isolated storage.
// Keep this metadata on the client instance without calling implementation
// members on other FrappeApiClient implementations.
final _representationStores = Expando<SessionRecordStore>();

bool isPersonnelRepresentation(FrappeApiClient? client) =>
    client != null && _representationStores[client] != null;

LocalRecordStore localStoreFor(FrappeApiClient client) =>
    _representationStores[client] ?? LocalDatabaseStore.instance;

class FrappeUserContext {
  const FrappeUserContext({
    required this.userId,
    required this.fullName,
    required this.roles,
    this.permissions = const [],
    this.employeeId,
    this.employeeName,
    this.company,
  });

  factory FrappeUserContext.fromJson(Map<String, dynamic> json) {
    final employee = json['employee'];
    final employeeMap = employee is Map
        ? Map<String, dynamic>.from(employee)
        : const <String, dynamic>{};
    return FrappeUserContext(
      userId: json['user_id'] as String,
      fullName: json['full_name'] as String,
      roles: List<String>.unmodifiable(
        (json['roles'] as List).map((role) => role.toString()),
      ),
      permissions: (json['permissions'] as List? ?? []).map((p) => '$p').toList(),
      employeeId: employeeMap['name'] as String?,
      employeeName: employeeMap['employee_name'] as String?,
      company: employeeMap['company'] as String?,
    );
  }

  final String userId;
  final String fullName;
  final List<String> roles;
  final List<String> permissions;
  final String? employeeId;
  final String? employeeName;
  final String? company;

  bool hasRole(String role) => roles.contains(role);

  Map<String, dynamic> toJson() => {
        'user_id': userId,
        'full_name': fullName,
        'roles': roles,
        'permissions': permissions,
        'employee': {
          'name': employeeId,
          'employee_name': employeeName,
          'company': company
        },
      };
}

abstract interface class FrappeApiClient {
  bool get isAuthenticated;
  Stream<bool> get authenticationChanges;

  Future<FrappeSession> login({
    required String username,
    required String password,
  });

  Future<void> logout();

  Future<FrappeUserContext> getCurrentUser();

  Future<List<Map<String, dynamic>>> getResourceList(
    String doctype, {
    Map<String, dynamic>? queryParameters,
  });

  Future<dynamic> callAsoudMethod(
    String method, {
    Map<String, dynamic>? data,
  });

  Future<Map<String, dynamic>> callMethod(
    String method, {
    Map<String, dynamic>? data,
  });

  Future<Map<String, dynamic>> createResource(
    String doctype,
    Map<String, dynamic> data,
  );

  Future<dynamic> replayOfflineMutation({
    required String mutationId,
    required String operation,
    required String target,
    required Map<String, dynamic> data,
  });

  Future<Map<String, dynamic>> updateResource(
    String doctype,
    String name,
    Map<String, dynamic> data,
  );
}

/// A file the server answers as raw bytes, such as a generated PDF.
abstract interface class FrappeBinaryDownload {
  Future<Uint8List> downloadBytes(String method, Map<String, dynamic> query);
}

class FrappeClient implements FrappeApiClient, FrappeBinaryDownload {
  factory FrappeClient({
    String baseUrl = AppConfig.erpNextBaseUrl,
    String apiKey = AppConfig.erpNextApiKey,
    String apiSecret = AppConfig.erpNextApiSecret,
    Dio? dio,
    CookieJar? cookieJar,
    SessionVault? sessionVault,
    ServerAddressStore? serverAddressStore,
  }) {
    final normalizedBaseUrl = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final client = dio ??
        Dio(
          BaseOptions(
            baseUrl: normalizedBaseUrl,
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 20),
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
          ),
        );

    if (client.options.baseUrl.isEmpty) {
      client.options.baseUrl = normalizedBaseUrl;
    }
    client.options.connectTimeout ??= const Duration(seconds: 15);
    client.options.receiveTimeout ??= const Duration(seconds: 20);
    client.options.headers.putIfAbsent('Accept', () => 'application/json');
    client.options.headers
        .putIfAbsent('Content-Type', () => 'application/json');
    if (apiKey.trim().isNotEmpty && apiSecret.trim().isNotEmpty) {
      client.options.headers['Authorization'] =
          'token ${apiKey.trim()}:${apiSecret.trim()}';
    }

    final memoryCookies = cookieJar ?? CookieJar();
    client.interceptors.add(CookieManager(memoryCookies));
    // Bound every download, so a malicious or broken server cannot exhaust the
    // app's memory with an unbounded body.
    client.httpClientAdapter = _BoundedHttpAdapter(client.httpClientAdapter);
    return FrappeClient._(
      client,
      memoryCookies,
      Uri.parse(normalizedBaseUrl),
      sessionVault,
      serverAddressStore,
    );
  }

  FrappeClient._(
      this._dio, this._cookies, this._baseUri, this._vault, this._serverStore);

  final Dio _dio;
  final CookieJar _cookies;
  Uri _baseUri;
  final SessionVault? _vault;
  final ServerAddressStore? _serverStore;
  FrappeUserContext? _knownUser;
  String? _lastEnteredOffice;
  String? get lastEnteredOffice => isAuthenticated ? _lastEnteredOffice : null;
  bool get isRepresentingPersonnel => isPersonnelRepresentation(this);
  DateTime? representationExpiration;

  Future<({FrappeClient client, String personnelName})> representPersonnel({
    required String company,
    required String employee,
    required String reason,
  }) async {
    if (isRepresentingPersonnel ||
        !isAuthenticated ||
        _baseUri.scheme != 'https') {
      throw const ApiException(
          kind: ApiFailureKind.forbidden,
          message: 'نمایندگی پرسنل فقط در نشست امن مدیر اصلی در دسترس است.');
    }
    final value = _unwrapAsoudResponse(await callMethod(
        'asoud_erp.api.v1.session.start_personnel_representation',
        data: {'company': company, 'employee': employee, 'reason': reason}));
    if (value is! Map ||
        value['credential'] is! String ||
        value['expires_in'] is! int ||
        value['employee_name'] is! String) {
      throw const ApiException.protocol();
    }
    final isolated =
        FrappeClient(baseUrl: serverIdentity, apiKey: '', apiSecret: '');
    _representationStores[isolated] = SessionRecordStore();
    isolated.representationExpiration =
        DateTime.now().add(Duration(seconds: value['expires_in'] as int));
    isolated._dio.options.headers['Authorization'] =
        'Asoud-Delegated ${value['credential']}';
    isolated._dio.options.followRedirects = false;
    isolated._setAuthenticated(true);
    try {
      final user = await isolated.getCurrentUser();
      if (user.employeeId != employee || user.company != company) {
        throw const ApiException.protocol();
      }
      isolated._lastEnteredOffice = company;
    } catch (_) {
      try {
        await isolated.logout();
      } catch (_) {}
      await isolated.close();
      rethrow;
    }
    return (client: isolated, personnelName: value['employee_name'] as String);
  }

  /// Local storage identity only; never use this as authorization.
  String? get localStorageUserId => isAuthenticated ? _knownUser?.userId : null;
  String? get offlineSessionUserId =>
      _offlineUntil?.isAfter(DateTime.now()) == true ? localStorageUserId : null;

  /// Namespace for private feature caches. A remembered office alone is
  /// insufficient to read or write a signed-in company's cache.
  String? officeCacheScope({String? company}) {
    final owner = localStorageUserId;
    final office = queueOffice;
    if (owner == null || office == null || (company != null && company != office)) {
      return null;
    }
    return Uri.encodeComponent(jsonEncode([serverIdentity, owner, office]));
  }

  bool canResumeSecretariatOffline(String office) =>
      !isRepresentingPersonnel && offlineSessionUserId != null &&
      office.isNotEmpty && _lastEnteredOffice == office &&
      (_knownUser?.roles.any((role) => role == 'Administrator' || role == 'System Manager') ?? false);
  DateTime? _offlineUntil;
  int _sessionGeneration = 0;
  int _officeGeneration = 0;
  Stream<void> get fileScopeChanges => accessChanges.map<void>((_) {});
  String? _queueOffice;
  // A remembered office is a navigation hint, not confirmation of the
  // server's current office after restarting or using another device.
  String? get queueOffice => _queueOffice;

  ({String company, String employee})? get currentCheckinScope {
    final company = queueOffice;
    final user = _knownUser;
    final employee = user?.employeeId;
    if (company == null || company != user?.company || employee == null || employee.isEmpty) return null;
    return (company: company, employee: employee);
  }
  ({int session, int office}) get queueContext =>
      (session: _sessionGeneration, office: _officeGeneration);

  static const queueContextChanged = ApiException(
    kind: ApiFailureKind.cancelled,
    code: 'QUEUE_CONTEXT_CHANGED',
    message:
        'دفتر یا حساب تغییر کرده است؛ اطلاعات را دوباره از سرور دریافت کنید.',
  );
  Future<void> _vaultWrites = Future<void>.value();
  String get serverIdentity => _baseUri.toString();

  /// The largest normal JSON response the client will buffer. A larger body is
  /// aborted mid-download and surfaced as an oversized-response failure instead
  /// of being read into memory.
  static const maxJsonResponseBytes = 10 * 1024 * 1024;

  /// The higher cap a known-large download (a PDF or Excel export) can pass to
  /// [`_requestJson`] explicitly, so it keeps working above the JSON limit.
  static const maxDownloadResponseBytes = 100 * 1024 * 1024;

  Future<String?> getRememberedServer() async => _serverStore?.read();

  static String normalizeBaseUrl(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Server URL is empty');
    }
    final withScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(trimmed)
        ? trimmed
        : 'http://$trimmed';
    final uri = Uri.parse(withScheme);
    if (!uri.hasScheme ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw const FormatException('Server URL must be http or https');
    }
    final normalized = withScheme.endsWith('/')
        ? withScheme.substring(0, withScheme.length - 1)
        : withScheme;
    return normalized;
  }

  Future<void> useServer(String baseUrl) async {
    if (isRepresentingPersonnel) throw const ApiException.protocol();
    final normalized = normalizeBaseUrl(baseUrl);
    if (normalized == _baseUri.toString()) {
      await _serverStore?.write(normalized);
      return;
    }
    _sessionGeneration++;
    _accessController.add(false);
    _knownUser = null;
    _offlineUntil = null;
    _queueOffice = null;
    _lastEnteredOffice = null;
    await _cookies.deleteAll();
    _dio.options.baseUrl = normalized;
    _baseUri = Uri.parse(normalized);
    await _serverStore?.write(normalized);
  }

  Future<void> _writeVault(Future<void> Function() action) {
    final next =
        _vaultWrites.then((_) => action(), onError: (Object _) => action());
    _vaultWrites = next;
    return next;
  }

  static const offlineSessionLifetime = Duration(hours: 24);

  Future<bool> restoreSession() async {
    final rememberedServer = await _serverStore?.read();
    if (rememberedServer != null && rememberedServer.trim().isNotEmpty) {
      try {
        final normalized = normalizeBaseUrl(rememberedServer);
        _dio.options.baseUrl = normalized;
        _baseUri = Uri.parse(normalized);
      } on FormatException {
        // Keep the configured default and fail closed for any bad vault data.
      }
    }
    final generation = _sessionGeneration;
    final encoded = await _vault?.read(_baseUri.toString());
    if (generation != _sessionGeneration) return false;
    if (encoded == null) return false;
    try {
      final data = jsonDecode(encoded) as Map<String, dynamic>;
      final expires = DateTime.parse(data['offline_until'] as String);
      final user = FrappeUserContext.fromJson(
          Map<String, dynamic>.from(data['user'] as Map));
      final cookie = Cookie.fromSetCookieValue(data['cookie'] as String);
      if (!DateTime.now().isBefore(expires) ||
          user.userId == 'Guest' ||
          cookie.name != 'sid' ||
          cookie.value.isEmpty ||
          cookie.value.toLowerCase() == 'guest') {
        await _clearSession();
        return false;
      }
      await _cookies.saveFromResponse(_baseUri, [cookie]);
      if (!await _hasValidSessionCookie()) {
        await _clearSession();
        return false;
      }
      if (generation != _sessionGeneration) return false;
      _knownUser = user;
      _offlineUntil = expires;
      final office = data['last_entered_office'];
      _lastEnteredOffice =
          office is String && office.isNotEmpty ? office : null;
      _setAuthenticated(true);
      return true;
    } on FormatException {
      await _clearSession();
      return false;
    } on TypeError {
      await _clearSession();
      return false;
    }
  }

  Future<void> rememberEnteredOffice(String office) async {
    if (isRepresentingPersonnel || !isAuthenticated || office.trim().isEmpty) {
      return;
    }
    final selected = office.trim();
    if (queueOffice != selected) {
      unawaited(CalendarDeviceNotifications.instance.clear().catchError((Object _) {}));
      _officeGeneration++;
      _queueOffice = selected;
      _accessController.add(isAuthenticated);
    }
    final scope = queueContext;
    final user = _knownUser ?? await getCurrentUser();
    final expires = _offlineUntil;
    if (scope != queueContext ||
        !isAuthenticated ||
        _knownUser?.userId != user.userId ||
        expires == null) {
      return;
    }
    _lastEnteredOffice = selected;
    await _remember(user, existingDeadline: expires);
  }

  Future<void> _remember(FrappeUserContext user,
      {DateTime? existingDeadline}) async {
    final generation = _sessionGeneration;
    var until = existingDeadline ?? DateTime.now().add(offlineSessionLifetime);
    final cookies = await _cookies.loadForRequest(_baseUri);
    if (generation != _sessionGeneration || !isAuthenticated) return;
    final sessions = cookies.where((c) => c.name == 'sid');
    if (sessions.isEmpty) return;
    final cookie = sessions.first;
    if (cookie.expires != null && cookie.expires!.isBefore(until)) {
      until = cookie.expires!;
    }
    _knownUser = user;
    _offlineUntil = until;
    if (_vault == null) return;
    final encoded = jsonEncode({
      'user': user.toJson(),
      'cookie': cookie.toString(),
      'offline_until': until.toIso8601String(),
      if (_lastEnteredOffice != null) 'last_entered_office': _lastEnteredOffice,
    });
    await _writeVault(() async {
      if (generation == _sessionGeneration && isAuthenticated) {
        await _vault.write(_baseUri.toString(), encoded);
      }
    });
  }

  final _authenticationController = StreamController<bool>.broadcast();
  final _accessController = StreamController<bool>.broadcast();
  Stream<bool> get accessChanges => _accessController.stream;

  bool _isAuthenticated = false;

  @override
  bool get isAuthenticated => _isAuthenticated;

  @override
  Stream<bool> get authenticationChanges => _authenticationController.stream;

  @override
  Future<FrappeSession> login({
    required String username,
    required String password,
  }) async {
    if (isRepresentingPersonnel) throw const ApiException.protocol();
    await _clearSession(notify: false);

    try {
      final loginBody = await _requestJson(
        'POST',
        '/api/method/login',
        data: {'usr': username.trim(), 'pwd': password},
        isLoginRequest: true,
      );
      final fullName = _requiredString(loginBody, 'full_name');

      final userBody = await _requestJson(
        'GET',
        '/api/method/frappe.auth.get_logged_user',
      );
      final userId = _requiredString(userBody, 'message');

      if (!await _hasValidSessionCookie()) {
        throw const ApiException.protocol();
      }

      _setAuthenticated(true);
      return FrappeSession(userId: userId, fullName: fullName);
    } catch (_) {
      await _clearSession(notify: false);
      rethrow;
    }
  }

  @override
  Future<void> logout() async {
    _sessionGeneration++;
    _accessController.add(false);
    try {
      // `session.logout` revokes the server session row and audits it; it
      // answers `{ok, data: {revoked}}`. Anything but `revoked: true` is
      // reported so the user is told the server did not confirm it.
      final body =
          await _requestJson('POST', '/api/method/$sessionLogoutMethod');
      final message = body['message'];
      final data = message is Map ? message['data'] : null;
      if (data is Map && data['revoked'] == false) {
        throw const ApiException(
            kind: ApiFailureKind.server,
            message: 'باطل شدن نشست روی سرور تأیید نشد.');
      }
    } on ApiException catch (error) {
      if (!error.isUnauthorized) rethrow;
    } finally {
      await _clearSession();
    }
  }

  @override
  Future<FrappeUserContext> getCurrentUser() async {
    final generation = _sessionGeneration;
    dynamic data;
    try {
      data = await callAsoudMethod('asoud_erp.api.v1.auth.current_user');
    } catch (error) {
      if (isRetryableOfflineFailure(error) &&
          generation == _sessionGeneration &&
          isAuthenticated &&
          _knownUser != null &&
          _offlineUntil != null &&
          DateTime.now().isBefore(_offlineUntil!)) {
        return _knownUser!;
      }
      rethrow;
    }
    if (generation != _sessionGeneration) {
      throw const ApiException(
          kind: ApiFailureKind.unauthenticated, message: 'نشست تغییر کرده است');
    }
    if (data is! Map) throw const ApiException.protocol();
    late FrappeUserContext user;
    try {
      user = FrappeUserContext.fromJson(Map<String, dynamic>.from(data));
    } on Object {
      throw const ApiException.protocol();
    }
    if (_knownUser != null && _knownUser!.userId != user.userId) {
      await _clearSession();
      throw const ApiException(
          kind: ApiFailureKind.unauthenticated, message: 'نشست تغییر کرده است');
    }
    if (isAuthenticated) await _remember(user);
    if (generation != _sessionGeneration) {
      throw const ApiException(
          kind: ApiFailureKind.unauthenticated, message: 'نشست تغییر کرده است');
    }
    return user;
  }

  @override
  Future<List<Map<String, dynamic>>> getResourceList(
    String doctype, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final body = await _requestJson(
      'GET',
      '/api/resource/${Uri.encodeComponent(doctype)}',
      queryParameters: queryParameters,
    );
    final data = body['data'];
    if (data is! List) throw const ApiException.protocol();

    return data.map((item) {
      if (item is! Map) throw const ApiException.protocol();
      return Map<String, dynamic>.from(item);
    }).toList(growable: false);
  }

  @override
  Future<Map<String, dynamic>> callMethod(
    String method, {
    Map<String, dynamic>? data,
  }) async {
    final office = method == 'asoud_erp.api.v1.session.select_office'
        ? _beginOfficeSelection(data)
        : null;
    final scope = queueContext;
    final result = await _requestJson('POST', '/api/method/$method', data: data,
        maxResponseBytes: method == 'asoud_erp.api.v1.secretariat_correspondence.download_attachment'
            ? 14 * 1024 * 1024
            : maxJsonResponseBytes);
    if (office != null) {
      if (scope != queueContext) throw queueContextChanged;
      final selected = _unwrapAsoudResponse(result);
      if (selected is! Map || selected['selected_office'] != office) {
        throw const ApiException.protocol();
      }
      _finishOfficeSelection(office);
    } else if (method == 'asoud_erp.api.v1.session.login_state') {
      if (scope != queueContext) throw queueContextChanged;
      final selected = _unwrapAsoudResponse(result);
      if (selected is Map) {
        final value = selected['selected_office'];
        final current =
            value is String && value.trim().isNotEmpty ? value.trim() : null;
        if (_queueOffice != current) {
          unawaited(CalendarDeviceNotifications.instance.clear().catchError((Object _) {}));
          _officeGeneration++;
              _queueOffice = current;
          _accessController.add(isAuthenticated);
        }
      }
    }
    if (office == null && method != 'asoud_erp.api.v1.session.login_state' &&
        scope != queueContext) {
      throw queueContextChanged;
    }
    return result;
  }

  String? _beginOfficeSelection(Map<String, dynamic>? data) {
    final value = data?['company'];
    if (value is! String || value.trim().isEmpty) return null;
    unawaited(CalendarDeviceNotifications.instance.clear().catchError((Object _) {}));
    _officeGeneration++;
    _accessController.add(isAuthenticated);
    return value.trim();
  }

  void _finishOfficeSelection(String office) {
    // Invalidate both requests that preceded selection and requests started
    // while the network was still confirming it.
    _queueOffice = office;
    _officeGeneration++;
    _accessController.add(isAuthenticated);
  }

  @override
  Future<Map<String, dynamic>> createResource(
    String doctype,
    Map<String, dynamic> data,
  ) async =>
      _queuedMutation(
        operation: 'create_resource',
        target: doctype,
        data: data,
        request: (mutationId, payload) => _sendResourceMutation(
          '/api/resource/${Uri.encodeComponent(doctype)}',
          method: 'POST',
          mutationId: mutationId,
          payload: payload,
        ),
      );

  @override
  Future<Map<String, dynamic>> updateResource(
    String doctype,
    String name,
    Map<String, dynamic> data,
  ) async =>
      _queuedMutation(
        operation: 'update_resource',
        target: '$doctype/$name',
        data: data,
        request: (mutationId, payload) => _sendResourceMutation(
          '/api/resource/${Uri.encodeComponent(doctype)}/${Uri.encodeComponent(name)}',
          method: 'PUT',
          mutationId: mutationId,
          payload: payload,
        ),
      );

  @override
  Future<dynamic> callAsoudMethod(
    String method, {
    Map<String, dynamic>? data,
  }) async {
    final office =
        method == _selectDefaultOffice ? _beginOfficeSelection(data) : null;
    final scope = queueContext;
    // Workbooks, correspondence and bank numbers must stay out of the
    // shared persisted mutation queue.
    if (_isReadOnlyAsoudMethod(method) || isAccessOnlineOnly(method) ||
        method.startsWith('asoud_erp.api.v1.calendar.') ||
        method == 'asoud_erp.api.v1.forms.upload_file' ||
        method == 'asoud_erp.api.v1.forms.remove_temporary_attachment' ||
        method == 'asoud_erp.api.v1.forms.restore_temporary_attachment' ||
        method == 'asoud_erp.api.v1.workflow_runtime.upload_workflow_attachment' ||
        method == 'asoud_erp.api.v1.directives.upload_attachment' ||
        (method == 'asoud_erp.api.v1.workflow_request.update_request' &&
            (data?['attachments'] != null || data?['restore_attachments'] != null ||
             data?['remove_attachments'] != null)) ||
        method == 'asoud_erp.api.v1.workflow_runtime.complete_workflow_task' ||
        method == 'asoud_erp.api.v1.workflow_runtime.start_workflow_instance' ||
        method == 'asoud_erp.api.v1.workflow_templates.create_from_template' ||
        (method == 'asoud_erp.api.v1.workflow.create_workflow_draft' &&
            data?['request_id'] != null) ||
        method.startsWith('asoud_erp.api.v1.workflow_operations.') ||
        method.startsWith('asoud_erp.api.v1.workflow_versions.') ||
        _onlinePersonnelMethods.contains(method) ||
        (method == employeeCheckinMethod && currentCheckinScope == null) ||
        (method == 'asoud_erp.api.v1.party.save_party' &&
            const {'manual_person_code', 'iban', 'account_number', 'card_number'}
                .any((field) => data?[field] != null)) ||
        method.startsWith('asoud_erp.api.v1.form_excel.') ||
        method.startsWith('asoud_erp.api.v1.hr_operations.') ||
        method == 'asoud_erp.api.v1.hr.review_report' ||
        method == 'asoud_erp.api.v1.hr_self_service.review_checkin' ||
        method == 'asoud_erp.api.v1.hr.create_communication' ||
        method == 'asoud_erp.api.v1.personnel_bank.save_bank_details') {
      final attachment = method == 'asoud_erp.api.v1.workflow_request.get_attachment';
      final body = await _requestJson('POST', '/api/method/$method', data: data,
          maxResponseBytes: attachment && data?['thumbnail'] == 1
              ? 768 * 1024
              : attachment || method == 'asoud_erp.api.v1.directives.download_attachment' ||
                    method == 'asoud_erp.api.v1.workflow_request.get_certificate'
                  ? 14 * 1024 * 1024
                  : maxJsonResponseBytes);
      if (scope != queueContext) throw queueContextChanged;
      return _unwrapAsoudResponse(body);
    }
    final result = await _queuedMutation<dynamic>(
      operation: 'asoud_method',
      target: method,
      data: data ?? const {},
      request: (mutationId, payload) =>
          _sendAsoudMutation(mutationId, method, payload),
    );
    if (scope != queueContext) throw queueContextChanged;
    if (office != null) _finishOfficeSelection(office);
    return result;
  }

  /// Online-only form upload over the same authenticated transport. Progress
  /// measures HTTP request bytes, not a claim that the server stored the file.
  Future<Map<String, dynamic>> uploadFormAttachment(Map<String, dynamic> data, {
    required CancelToken cancelToken, required ProgressCallback onSendProgress,
  }) async {
    final scope = queueContext;
    final result = await _requestJson('POST', '/api/method/asoud_erp.api.v1.forms.upload_file',
        data: data, cancelToken: cancelToken, onSendProgress: onSendProgress);
    if (scope != queueContext) throw queueContextChanged;
    return result;
  }

  /// The largest generated file [downloadBytes] accepts.
  static const maxFileDownloadBytes = 20 * 1024 * 1024;

  /// Only from the signed-in server: [method] is a method name, never a URL,
  /// and a redirect is refused. Nothing is cached or queued.
  @override
  Future<Uint8List> downloadBytes(
      String method, Map<String, dynamic> query) async {
    if (!isAuthenticated) {
      throw const ApiException(
          kind: ApiFailureKind.unauthenticated,
          message: 'برای دریافت فایل وارد حساب شوید.');
    }
    if (!RegExp(r'^[A-Za-z0-9_]+(\.[A-Za-z0-9_]+)+$').hasMatch(method)) {
      throw const ApiException.protocol();
    }
    final session = queueContext;
    try {
      final response = await _dio.get<List<int>>(
        '/api/method/$method',
        queryParameters: query,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: false,
          extra: {_maxResponseBytesKey: maxFileDownloadBytes},
        ),
      );
      if (session != queueContext) throw queueContextChanged;
      final bytes = response.data;
      if (response.statusCode != 200 || bytes == null || bytes.isEmpty) {
        throw const ApiException.protocol();
      }
      return Uint8List.fromList(bytes);
    } on DioException catch (error) {
      final exception = _safeException(error, isLoginRequest: false);
      if (session != queueContext) throw queueContextChanged;
      if (exception.kind == ApiFailureKind.unauthenticated) {
        await _clearSession();
      }
      throw exception;
    }
  }

  @override
  Future<dynamic> replayOfflineMutation({
    required String mutationId,
    required String operation,
    required String target,
    required Map<String, dynamic> data,
  }) async {
    if (isRepresentingPersonnel) throw const ApiException.protocol();
    final office = operation == 'asoud_method' && target == _selectDefaultOffice
        ? _beginOfficeSelection(data)
        : null;
    final scope = queueContext;
    final response = await _replayMutation(mutationId, operation, target, data);
    if (scope != queueContext) throw queueContextChanged;
    if (office != null) _finishOfficeSelection(office);
    return response;
  }

  Future<dynamic> _replayMutation(String mutationId, String operation,
      String target, Map<String, dynamic> data) async {
    if (operation == 'asoud_method' && target.startsWith('asoud_erp.api.v1.calendar.')) {
      throw const ApiException(kind: ApiFailureKind.validation,
        message: 'تغییر تقویم از صف عمومی ارسال نشد؛ آن را در تقویم بازبینی و ارسال کنید.');
    }
    if (operation == 'asoud_method' && isAccessOnlineOnly(target)) {
      throw const ApiException(kind: ApiFailureKind.validation,
        message: 'عملیات قدیمی دسترسی ارسال نشد؛ تغییرات را در مدیریت کاربران یا کارتابل دسترسی بازبینی کنید.');
    }
    if (operation == 'asoud_method') {
      if (target == employeeCheckinMethod) {
        return _sendAsoudMutation(mutationId, target, {...data, 'offline_replay': true});
      }
      return _sendAsoudMutation(mutationId, target, data);
    }
    if (operation == 'create_resource') {
      return _sendResourceMutation(
        '/api/resource/${Uri.encodeComponent(target)}',
        method: 'POST',
        mutationId: mutationId,
        payload: data,
      );
    }
    if (operation == 'update_resource') {
      final separator = target.indexOf('/');
      if (separator <= 0 || separator == target.length - 1) {
        throw const ApiException.protocol();
      }
      final doctype = target.substring(0, separator);
      final name = target.substring(separator + 1);
      return _sendResourceMutation(
        '/api/resource/${Uri.encodeComponent(doctype)}/${Uri.encodeComponent(name)}',
        method: 'PUT',
        mutationId: mutationId,
        payload: data,
      );
    }
    throw const ApiException(
      kind: ApiFailureKind.validation,
      message: 'نوع عملیات آفلاین پشتیبانی نمی‌شود.',
    );
  }

  static const _selectDefaultOffice =
      'asoud_erp.api.v1.setup.set_default_office';

  static bool isAccessOnlineOnly(String method) => const {
    'asoud_erp.api.v1.directives.mark_directive_read',
    'asoud_erp.api.v1.directives.archive_directive',
    'asoud_erp.api.v1.directives.discard_directive_draft',
  }.contains(method) || method == 'asoud_erp.api.v1.auth.sync_employee_access' || const [
    'asoud_erp.api.v1.access_profiles.',
    'asoud_erp.api.v1.role_management.',
    'asoud_erp.api.v1.role_access.',
    'asoud_erp.api.v1.user_access.',
  ].any(method.startsWith);
  static const employeeCheckinMethod =
      'asoud_erp.api.v1.hr_self_service.create_checkin';

  /// The Secretariat create endpoint already authenticates the current office
  /// and implements its own idempotency, including previously completed writes.
  Future<dynamic> queueSecretariatCreate(Map<String, dynamic> payload) {
    final company = payload['company'];
    if (company is! String || company.isEmpty || localStorageUserId == null ||
        isRepresentingPersonnel || (queueOffice != null && queueOffice != company)) {
      throw queueContextChanged;
    }
    return _queuedMutation(
      operation: 'asoud_method',
      target: secretariatCreateMethod,
      data: payload,
      boundOffice: company,
      request: (id, values) => _sendAsoudMutation(id, secretariatCreateMethod, values),
    );
  }

  Future<Map<String, dynamic>> _sendResourceMutation(
    String path, {
    required String method,
    required String mutationId,
    required Map<String, dynamic> payload,
  }) async {
    final body = await _requestJson(method, path,
        data: payload, headers: {'X-ASOUD-Idempotency-Key': mutationId});
    final result = body['data'];
    if (result is! Map ||
        result['name'] is! String ||
        (result['name'] as String).trim().isEmpty) {
      throw const ApiException.protocol();
    }
    return body;
  }

  Future<dynamic> _sendAsoudMutation(
    String id,
    String method,
    Map<String, dynamic> payload,
  ) async {
    final body = method == secretariatCreateMethod || method == employeeCheckinMethod
        ? await _requestJson('POST', '/api/method/$method', data: payload)
        : await _requestAsoudMutation(mutationId: id, target: method, data: payload);
    final data = _unwrapAsoudResponse(body);
    final valid = switch (method) {
      _selectDefaultOffice =>
        data is Map && data['company'] == payload['company'],
      secretariatCreateMethod => data is Map &&
          data['company'] == payload['company'] &&
          data['id'] is String && (data['id'] as String).trim().isNotEmpty &&
          data['code'] is String && (data['code'] as String).trim().isNotEmpty,
      'asoud_erp.api.v1.workflow.create_workflow_draft' => data is Map &&
          data['name'] is String &&
          (data['name'] as String).trim().isNotEmpty,
      'asoud_erp.api.v1.workflow_runtime.mark_workflow_notification_read' =>
        data is Map &&
            data['read'] == true &&
            (!data.containsKey('name') ||
                data['name'] == payload['notification']),
      'asoud_erp.api.v1.workflow_runtime.save_workflow_task_draft' =>
        data is Map &&
            data['saved'] == true &&
            data['task'] is String &&
            data['task'] == payload['task'],
      _ => true,
    };
    if (!valid) throw const ApiException.protocol();
    return data;
  }

  dynamic _unwrapAsoudResponse(Map<String, dynamic> body) {
    final message = body['message'];
    if (message is! Map) throw const ApiException.protocol();

    final envelope = Map<String, dynamic>.from(message);
    final meta = envelope['meta'];
    if (meta is! Map ||
        meta['api_version'] != 'v1' ||
        envelope['ok'] is! bool) {
      throw const ApiException.protocol();
    }
    if (envelope['ok'] == true) {
      if (!envelope.containsKey('data')) throw const ApiException.protocol();
      return envelope['data'];
    }
    final code = _errorCode(envelope);
    if (code == null || code.trim().isEmpty) {
      throw const ApiException.protocol();
    }
    if (code == _requestInProgress) {
      // The first send of this key is still running (typically after a client
      // timeout). The same key replays later, so it is retried with backoff
      // instead of being parked as a validation failure.
      throw ApiException(
        kind: ApiFailureKind.server,
        code: code,
        message: _errorMessage(envelope) ??
            'این درخواست هنوز در حال پردازش در سرور است.',
      );
    }
    final (kind, text) = switch (code) {
      'REPLAY_RESULT_UNAVAILABLE' => (
          ApiFailureKind.protocol,
          'نتیجه عملیات قابل بازیابی نیست. برای بررسی وضعیت، اطلاعات را مجدداً از سرور دریافت کنید.'
        ),
      'INVALID_RESPONSE' => (
          ApiFailureKind.protocol,
          'پاسخ سرور معتبر نیست؛ اطلاعات عملیات را دوباره از سرور بررسی کنید.'
        ),
      'FORBIDDEN' || 'PERMISSION_DENIED' || 'ACCESS_DENIED' => (
          ApiFailureKind.forbidden,
          'دسترسی لازم برای این عملیات وجود ندارد.'
        ),
      _ => (
          ApiFailureKind.validation,
          persianOrFallback(_errorMessage(envelope),
              'عملیات در سرور تکمیل نشد. اطلاعات واردشده را بررسی کنید.')
        ),
    };
    throw ApiException(kind: kind, code: code, message: text);
  }

  /// Error code of the backend's `failure()` envelope
  /// (`{ok: false, error: {code, message}}`), when it has one.
  static const _requestInProgress = 'REQUEST_IN_PROGRESS';

  static String? _errorCode(Map<String, dynamic> envelope) {
    final error = envelope['error'];
    final code = error is Map ? error['code'] : null;
    return code is String ? code : null;
  }

  static String? _errorMessage(Map<String, dynamic> envelope) {
    final error = envelope['error'];
    final message = error is Map ? error['message'] : null;
    return message is String && message.trim().isNotEmpty ? message : null;
  }

  Future<Map<String, dynamic>> _requestAsoudMutation({
    required String mutationId,
    required String target,
    required Map<String, dynamic> data,
  }) =>
      _requestJson(
        'POST',
        '/api/method/asoud_erp.api.v1.sync.execute_mutation',
        data: {
          'request_key': mutationId,
          'target_method': target,
          'payload': jsonEncode(data),
        },
        headers: {'X-ASOUD-Idempotency-Key': mutationId},
      );

  static bool isReadOnlyMethod(String method) {
    if (method == 'asoud_erp.api.v1.party.export_party_page') return true;
    if (method == 'asoud_erp.api.v1.first_office_setup.status') return true;
    if (method == 'asoud_erp.api.v1.hr_onboarding.search_verified_personnel') return true;
    if (method == 'asoud_erp.api.v1.employment_contracts.prepare_contract') {
      return true;
    }
    // Read-only graph check; must never be queued as an offline write.
    if (method == 'asoud_erp.api.v1.workflow.validate_workflow') return true;
    // Side-effect-free simulation; must fail offline, never be queued.
    if (method == 'asoud_erp.api.v1.workflow.simulate_workflow') return true;
    if (method == 'asoud_erp.api.v1.hr.review_report') return false;
    final action = method.split('.').last;
    if (action == 'execution_kinds' ||
        action == 'options' ||
        action == 'catalog' ||
        action == 'organization_tree' ||
        action == 'permission_preview' ||
        action == 'directory' ||
        action == 'editor' ||
        action == 'stock_balance' ||
        action == 'components' ||
        action == 'run_financial_report' ||
        action == 'tree' ||
        // Directive reads whose names do not start with a read verb.
        action == 'reports' ||
        action == 'history' ||
        action == 'download_attachment' ||
        action.startsWith('print_') ||
        action.endsWith('_options') ||
        action.endsWith('_fields') ||
        action.endsWith('_tree') ||
        action.endsWith('_report') ||
        action.endsWith('_summary') ||
        action.endsWith('_preview')) {
      return true;
    }
    return const <String>[
      'current_',
      'get_',
      'list_',
      'preview_',
      'trial_balance',
      'general_ledger',
      'purchase_request_options',
    ].any(action.startsWith);
  }

  bool _isReadOnlyAsoudMethod(String method) => isReadOnlyMethod(method);

  Future<T> _queuedMutation<T>({
    required String operation,
    required String target,
    required Map<String, dynamic> data,
    String? boundOffice,
    required Future<T> Function(String mutationId, Map<String, dynamic> payload)
        request,
  }) async {
    final scope = queueContext;
    final payload =
        Map<String, dynamic>.from(jsonDecode(jsonEncode(data)) as Map);
    if (isRepresentingPersonnel || privateUploadOperation(target, payload)) {
      final random = Random.secure();
      final response = await request(
          List.generate(24,
                  (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
              .join(),
          payload);
      if (scope != queueContext) throw queueContextChanged;
      return response;
    }
    final queue = OfflineMutationStore.instance;
    final id = queue.reserveSend();
    try {
      await queue.stage(
        id: id,
        operation: operation,
        target: target,
        payload: payload,
        owner: isAuthenticated ? _knownUser?.userId : null,
        server: serverIdentity,
        office: boundOffice ??
            (target == _selectDefaultOffice ? null : queuedPayloadCompany(payload)) ?? queueOffice,
      );
      return await _completeStagedMutation(
          id, () => request(id, payload), scope);
    } finally {
      queue.releaseSend(id);
    }
  }

  Future<T> _completeStagedMutation<T>(String id, Future<T> Function() send,
      ({int session, int office}) scope) async {
    if (scope != queueContext) throw queueContextChanged;

    final T response;
    try {
      response = await send();
    } on ApiException catch (error) {
      if (isRetryableOfflineFailure(error)) {
        final pendingMessage =
            error.code == _requestInProgress ? error.message : null;
        await OfflineMutationStore.instance
            .markPending(id, error: pendingMessage);
        if (scope != queueContext) throw queueContextChanged;
        // The write is safe on this device; the queue sends it after the
        // connection returns, so the caller reports "saved", not "failed".
        throw QueuedOfflineException(
          localId: id,
          message: pendingMessage ?? QueuedOfflineException.queuedFeedback,
        );
      }
      await OfflineMutationStore.instance.markFailed(id, error);
      if (scope != queueContext) throw queueContextChanged;
      rethrow;
    } catch (error) {
      await OfflineMutationStore.instance.markFailed(id, error);
      rethrow;
    }
    // Keep the staged row untouched if this SQLite update itself fails.
    // Recovery can use the same key; don't report an unrecorded local success.
    await OfflineMutationStore.instance.markSynced(id);
    if (scope != queueContext) throw queueContextChanged;
    return response;
  }

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String path, {
    Map<String, dynamic>? data,
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
    bool isLoginRequest = false,
    int maxResponseBytes = maxJsonResponseBytes,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    final session = _sessionGeneration;
    try {
      final response = await _dio.request<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        cancelToken: cancelToken,
        onSendProgress: onSendProgress,
        options: Options(
          method: method,
          headers: headers,
          extra: {_maxResponseBytesKey: maxResponseBytes},
        ),
      );
      final status = response.statusCode;
      if (status == null || status < 200 || status >= 300) {
        throw DioException.badResponse(
          statusCode: status ?? 0,
          requestOptions: response.requestOptions,
          response: response,
        );
      }
      final body = response.data;
      if (body is! Map) throw const ApiException.protocol();
      return Map<String, dynamic>.from(body);
    } on DioException catch (error) {
      var exception = _safeException(error, isLoginRequest: isLoginRequest);
      // Frappe answers 403, not 401, when the session cookie no longer maps to
      // a user (a reset site). On the bootstrap calls that means signed out.
      if (exception.statusCode == 403 &&
          _sessionBootstrapPaths.contains(error.requestOptions.path)) {
        exception = const ApiException(
            kind: ApiFailureKind.unauthenticated,
            message: 'نشست شما منقضی شده است. دوباره وارد شوید.',
            statusCode: 403);
      }
      if (session != _sessionGeneration) throw queueContextChanged;
      if (exception.kind == ApiFailureKind.unauthenticated) {
        await _clearSession();
      }
      if (isRepresentingPersonnel && isRetryableOfflineFailure(exception)) {
        throw const ApiException(
            kind: ApiFailureKind.forbidden,
            message:
                'برای ادامهٔ نمایندگی اتصال به سرور لازم است. عملیات آفلاین صف نمی‌شود.');
      }
      throw exception;
    }
  }

  ApiException _safeException(
    DioException error, {
    required bool isLoginRequest,
  }) {
    if (error.error is _ResponseTooLarge) {
      return const ApiException(
        kind: ApiFailureKind.responseTooLarge,
        message: oversizedResponseFailureMessage,
      );
    }
    final statusCode = error.response?.statusCode;
    if (statusCode == 417 &&
        error.requestOptions.path.startsWith('/api/method/asoud_erp.api.v1.secretariats.') &&
        (_serverMessage(error.response?.data)?.message.toLowerCase().contains(
                'failed to get method for command') ?? false)) {
      return const ApiException(
        kind: ApiFailureKind.server,
        code: 'SECRETARIAT_API_UNAVAILABLE',
        message: 'امکانات دبیرخانه هنوز روی این سرور در دسترس نیست.',
      );
    }
    if (statusCode == 401) {
      // Backend sentences are Persian; Frappe's own «Invalid login
      // credentials» is English. A Persian reason on the login call (for
      // example an expired temporary password) is shown as sent.
      final server =
          isLoginRequest ? _serverMessage(error.response?.data) : null;
      final persian =
          server != null && RegExp(r'[\u0600-\u06FF]').hasMatch(server.message);
      return ApiException(
        kind: isLoginRequest
            ? ApiFailureKind.invalidCredentials
            : ApiFailureKind.unauthenticated,
        message: persian
            ? server.message
            : isLoginRequest
                ? 'نام کاربری یا رمز عبور نادرست است.'
                : 'نشست شما منقضی شده است. دوباره وارد شوید.',
        statusCode: statusCode,
      );
    }
    if (statusCode == 417) {
      // Business validation (`frappe.throw`): the first server message is
      // written for the user. Nothing is read from any other status. An
      // English-only sentence is replaced by the generic Persian one.
      final server = _serverMessage(error.response?.data);
      final response = error.response?.data;
      if ((response is Map && response['exc_type'] == 'TimestampMismatchError') ||
          server?.code == 'TimestampMismatchError') {
        return ApiException(
          kind: ApiFailureKind.conflict,
          message: persianOrFallback(server?.message ?? '',
              'اطلاعات تغییر کرده است. پیش از ذخیره دوباره بارگیری کنید.'),
          statusCode: statusCode,
          code: 'REVISION_CONFLICT',
        );
      }
      if (server != null) {
        return ApiException(
          kind: ApiFailureKind.validation,
          message: persianOrFallback(server.message,
              'اطلاعات ارسال‌شده معتبر نیست.'),
          statusCode: statusCode,
          code: server.code,
        );
      }
      return ApiException(
        kind: ApiFailureKind.validation,
        message: 'اطلاعات ارسال‌شده معتبر نیست.',
        statusCode: statusCode,
      );
    }
    if (statusCode == 403) {
      return ApiException(
        kind: ApiFailureKind.forbidden,
        message: 'اجازه انجام این عملیات را ندارید.',
        statusCode: statusCode,
      );
    }
    if (statusCode == 409) {
      return ApiException(
        kind: ApiFailureKind.conflict,
        message: 'این اطلاعات با داده‌های موجود تداخل دارد.',
        statusCode: statusCode,
      );
    }
    if (statusCode == 429) {
      return ApiException(
        kind: ApiFailureKind.rateLimited,
        message: 'تعداد درخواست‌ها زیاد است. کمی بعد دوباره تلاش کنید.',
        statusCode: statusCode,
      );
    }
    if (statusCode == 400 || statusCode == 422) {
      return ApiException(
        kind: ApiFailureKind.validation,
        message: 'اطلاعات ارسال‌شده معتبر نیست.',
        statusCode: statusCode,
      );
    }
    if (statusCode != null && statusCode >= 500) {
      return ApiException(
        kind: ApiFailureKind.server,
        message: 'سرور در حال حاضر قادر به پاسخ‌گویی نیست.',
        statusCode: statusCode,
      );
    }
    final request = error.requestOptions;
    final queued =
        request.path.endsWith('/asoud_erp.api.v1.sync.execute_mutation') ||
            (request.path.startsWith('/api/resource/') &&
                (request.method == 'POST' || request.method == 'PUT'));
    if (queued && statusCode != null && statusCode >= 400 && statusCode < 500) {
      return ApiException(
        kind: statusCode == 408
            ? ApiFailureKind.timeout
            : ApiFailureKind.protocol,
        message: statusCode == 408
            ? 'زمان پاسخ عملیات به پایان رسید؛ نتیجه هنوز قطعی نیست.'
            : 'عملیات در این مسیر سرور پذیرفته نشد.',
        statusCode: statusCode,
      );
    }

    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        const ApiException(
          kind: ApiFailureKind.timeout,
          message: 'زمان اتصال به سرور به پایان رسید.',
        ),
      DioExceptionType.cancel => const ApiException(
          kind: ApiFailureKind.cancelled,
          message: 'درخواست لغو شد.',
        ),
      _ => const ApiException(
          kind: ApiFailureKind.network,
          message: 'ارتباط با سرور برقرار نشد. اتصال شبکه را بررسی کنید.',
        ),
    };
  }

  /// The first entry of a Frappe `_server_messages` field (a JSON string of a
  /// list of JSON strings): its text without markup and its `title` as code.
  static ({String message, String? code})? _serverMessage(Object? body) {
    if (body is! Map) return null;
    try {
      var raw = body['_server_messages'];
      if (raw is String) raw = jsonDecode(raw);
      if (raw is! List || raw.isEmpty) return null;
      var first = raw.first;
      if (first is String) first = jsonDecode(first);
      if (first is! Map) return null;
      final message = _plainText('${first['message'] ?? ''}');
      if (message.isEmpty) return null;
      final title = '${first['title'] ?? ''}'.trim();
      return (message: message, code: title.isEmpty ? null : title);
    } on Object {
      return null;
    }
  }

  static String _plainText(String html) => html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&')
      .trim();

  Future<bool> _hasValidSessionCookie() async {
    final cookies = await _cookies.loadForRequest(_baseUri);
    return cookies.any(
      (cookie) =>
          cookie.name == 'sid' &&
          cookie.value.isNotEmpty &&
          cookie.value.toLowerCase() != 'guest',
    );
  }

  String _requiredString(Map<String, dynamic> body, String key) {
    final value = body[key];
    if (value is! String || value.trim().isEmpty) {
      throw const ApiException.protocol();
    }
    return value.trim();
  }

  void _setAuthenticated(bool value) {
    if (_isAuthenticated == value) return;
    _isAuthenticated = value;
    _authenticationController.add(value);
    _accessController.add(value);
  }

  Future<void> _clearSession({bool notify = true}) async {
    _sessionGeneration++;
    _accessController.add(false);
    _knownUser = null;
    _offlineUntil = null;
    _lastEnteredOffice = null;
    _queueOffice = null;
    if (isRepresentingPersonnel) {
      _dio.options.headers.remove('Authorization');
      _representationStores[this]!.clear();
    }
    if (notify) _setAuthenticated(false);
    if (!notify) _isAuthenticated = false;
    await _cookies.deleteAll();
    await _writeVault(() async => _vault?.delete(_baseUri.toString()));
  }

  Future<void> close() async {
    _sessionGeneration++;
    if (!_accessController.isClosed) _accessController.add(false);
    await _cookies.deleteAll();
    await _authenticationController.close();
    await _accessController.close();
    _dio.close(force: true);
  }
}

/// The per-request byte cap carried in `RequestOptions.extra`; the bounded
/// adapter reads it and falls back to the JSON limit when it is absent.
const _maxResponseBytesKey = 'asoud_max_response_bytes';

/// Thrown from the bounded response stream when the body exceeds its cap, so
/// Dio aborts the download before the whole body is buffered.
class _ResponseTooLarge implements Exception {
  const _ResponseTooLarge();
}

/// Wraps the Dio HTTP adapter and caps each response body to the limit its
/// request asked for, turning an oversized response into an [ApiException].
class _BoundedHttpAdapter implements HttpClientAdapter {
  _BoundedHttpAdapter(this._inner);

  final HttpClientAdapter _inner;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = await _inner.fetch(options, requestStream, cancelFuture);
    final limit = options.extra[_maxResponseBytesKey];
    final maxBytes = limit is int ? limit : FrappeClient.maxJsonResponseBytes;
    return ResponseBody(
      _bounded(body.stream, maxBytes),
      body.statusCode,
      statusMessage: body.statusMessage,
      headers: body.headers,
      isRedirect: body.isRedirect,
      redirects: body.redirects,
    );
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}

Stream<Uint8List> _bounded(Stream<Uint8List> source, int maxBytes) async* {
  var total = 0;
  await for (final chunk in source) {
    total += chunk.length;
    if (total > maxBytes) throw const _ResponseTooLarge();
    yield chunk;
  }
}
