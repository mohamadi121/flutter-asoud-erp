import 'dart:async';
import 'dart:convert';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/asoud_api_response.dart';
import '../../../core/network/frappe_client.dart';
import '../../../core/offline/local_database_store.dart';
import '../../../core/offline/offline_failure.dart';
import '../domain/personnel_file.dart';
import '../domain/hr_contract_models.dart';
import 'demo/hr_demo_data.dart';
import 'personnel_cache.dart';

class PersonnelFileRepository {
  PersonnelFileRepository(this.client,
      {LocalRecordStore? store, HrDemoData? demoData, this.scopedCompany})
      : store = store ?? localStoreFor(client),
        demoData = demoData ?? HrDemoData.at(DateTime.now());

  final FrappeApiClient client;
  final LocalRecordStore store;
  final HrDemoData demoData;
  final String? scopedCompany;

  /// Sample files are only served while nobody is signed in. A real session
  /// always reads the server, never the preview.
  bool get _preview => AppConfig.offlineDemoMode && !client.isAuthenticated;

  String get _server => client is FrappeClient
      ? (client as FrappeClient).serverIdentity
      : 'test-client';

  Future<dynamic> _remote(String method, Map<String, dynamic> data) => client
      .callAsoudMethod('asoud_erp.api.v1.personnel_file.$method', data: data)
      .timeout(const Duration(seconds: 20));

  Future<Map<String, dynamic>> initialSalaryOptions(String company, String employee) async {
    final transport = client;
    final scope = transport is FrappeClient ? transport.queueContext : null;
    final result = await client.callAsoudMethod('asoud_erp.api.v1.payroll.payroll_options',
        data: {'company': company, 'initial_employee': employee, 'resume_draft': 1}).timeout(const Duration(seconds: 20));
    if (transport is FrappeClient && transport.queueContext != scope) throw FrappeClient.queueContextChanged;
    if (result is! Map) throw const ApiException.protocol();
    return Map<String, dynamic>.from(result);
  }

  Future<void> saveInitialSalaryDraft({
    required String employee, required String structure, required String date, required String base,
    String? variable, String? draft, String? revision,
    List<Map<String, dynamic>>? components, String? structureRevision, String? currency,
  }) async {
    final current = client;
    final scope = current is FrappeClient ? current.queueContext : null;
    if (!current.isAuthenticated) throw StateError('نشست کاربر در دسترس نیست.');
    // A native payroll draft always needs a live acknowledgement; never queue.
    final response = await current.callMethod('asoud_erp.api.v1.payroll.create_salary_structure_assignment',
        data: {'employee': employee, 'salary_structure': structure, 'from_date': date,
          'base': base, 'initial_only': 1, 'submit': 0,
          if (variable != null) 'variable': variable,
          if (draft != null) 'draft': draft,
          if (revision != null) 'revision': revision,
          if (components != null) 'components': components,
          if (structureRevision != null) 'structure_revision': structureRevision,
          if (currency != null) 'currency': currency,
        }).timeout(const Duration(seconds: 20));
    if (current is FrappeClient && current.queueContext != scope) {
      throw FrappeClient.queueContextChanged;
    }
    final message = response['message'];
    if (message is! Map) throw const ApiException.protocol();
    final result = AsoudApiResponse<dynamic>.parse(
        Map<String, dynamic>.from(message), (value) => value).data;
    if (result is! Map || result['docstatus'] != 0 || result['employee'] != employee) {
      throw const ApiException.protocol();
    }
  }

  Future<dynamic> _read(String method, Map<String, dynamic> data,
      {Map<String, dynamic>? cacheData}) async {
    var sessionChanged = false;
    final server = _server;
    final frappe = client is FrappeClient ? client as FrappeClient : null;
    final selectedOffice = frappe?.queueOffice;
    final office = scopedCompany ?? selectedOffice;
    final canCache = frappe == null || (selectedOffice != null && selectedOffice == office);
    final generation = frappe?.queueContext;
    final session = client.authenticationChanges.listen((_) {
      sessionChanged = true;
    });
    void checkSession() {
      if (sessionChanged || !client.isAuthenticated || server != _server ||
          generation != frappe?.queueContext) {
        throw StateError('نشست کاربر تغییر کرده است.');
      }
    }

    try {
      final user = await client.getCurrentUser();
      checkSession();
      final scope = jsonEncode([server, user.userId, office, method, cacheData ?? data]);
      final id = 'personnel-file:${Uri.encodeComponent(scope)}';
      dynamic result;
      try {
        result = await _remote(method, data);
      } catch (error) {
        if (error is ApiException && (error.statusCode == 403 || error.statusCode == 401 ||
            error.kind == ApiFailureKind.forbidden || error.isUnauthorized)) {
          await store.delete(id);
          rethrow;
        }
        if (error is! TimeoutException && !isRetryableOfflineFailure(error)) {
          rethrow;
        }
        checkSession();
        if (!canCache || (frappe != null && frappe.offlineSessionUserId != user.userId)) {
          rethrow;
        }
        final cached = await store.get(id);
        checkSession();
        if (cached == null) rethrow;
      final value = personnelCacheValue(cached.payload['value']);
        if ((method == 'get_personnel_file' || method == 'get_my_personnel_file') &&
            value is Map && value['detail'] is Map) {
          return {...value, 'detail': {...value['detail'] as Map, 'offline': true}};
        }
        return value;
      }
      checkSession();
      if (scopedCompany != null && method == 'get_personnel_file') {
        final header = result is Map ? result['header'] : null;
        final company = result is Map && result.containsKey('company_id')
            ? result['company_id']
            : header is Map ? header['company'] : null;
        if (company != scopedCompany) throw const ApiException.protocol();
      }
      if (canCache) {
        await store.save(
          id: id,
          entityType: 'personnel_file_cache',
          payload: {'value': personnelCacheValue(result)});
      }
      checkSession();
      return result;
    } finally {
      await session.cancel();
    }
  }

  /// [personnelId] is a legacy profile route or a native Employee id.
  Future<PersonnelFile> file(String personnelId) async {
    if (_preview && demoData.isSeeded(personnelId)) {
      return PersonnelFile.fromJson(demoData.file(personnelId));
    }
    return PersonnelFile.fromJson(Map<String, dynamic>.from(
        await _read('get_personnel_file', {'name': personnelId}) as Map));
  }

  ({int office, int session})? get sessionScope {
    final current = client;
    return current is FrappeClient ? current.queueContext : null;
  }

  Future<PersonnelBackground> _background(String method, String section,
      Map<String, dynamic> data) async {
    final scope = sessionScope;
    if (!client.isAuthenticated) {
      throw const ApiException(kind: ApiFailureKind.unauthenticated,
          message: 'برای دسترسی به سوابق، وارد حساب سازمانی شوید.');
    }
    final body = await client.callMethod('asoud_erp.api.v1.personnel_file.$method',
        data: {...data, 'section': section}).timeout(const Duration(seconds: 20));
    if (sessionScope != scope || !client.isAuthenticated) {
      throw FrappeClient.queueContextChanged;
    }
    return AsoudApiResponse<PersonnelBackground>.fromFrappe(body, (value) {
      if (value is! Map) throw const ApiException.protocol();
      final result = PersonnelBackground.fromJson(Map<String, dynamic>.from(value));
      if (result.section != section || result.companyId.isEmpty ||
          (scopedCompany != null && result.companyId != scopedCompany) ||
          result.rows.any((row) => row.id.isEmpty)) {
        throw const ApiException.protocol();
      }
      return result;
    }).data;
  }

  Future<PersonnelBackground> background(String personnelId, String section) =>
      _background('get_background', section, {'name': personnelId});

  Future<PersonnelBackground> saveBackground(String personnelId, String section, {
    required Map<String, dynamic> change, required String revision, required String requestId,
  }) => _background('save_background', section, {
        'name': personnelId, 'change': change, 'revision': revision, 'request_id': requestId,
      });

  Future<PersonnelFile> myFile() async {
    if (_preview) {
      return PersonnelFile.fromJson(
          demoData.file(hrDemoSelfEmployeeCode, selfView: true));
    }
    return PersonnelFile.fromJson(Map<String, dynamic>.from(
        await _read('get_my_personnel_file', const {}) as Map));
  }

  Future<EmployeeHome> myHome() async {
    if (_preview) return EmployeeHome.fromJson(demoData.home());
    return EmployeeHome.fromJson(
        Map<String, dynamic>.from(await _read('get_my_home', {}) as Map));
  }

  Map<String, dynamic>? _dailyCache;
  Object? _dailyScope;
  String? _dailyCompany;
  int _dailyRequest = 0;

  void clearDailyWork() {
    _dailyRequest++;
    _dailyCache = null;
    _dailyScope = null;
  }

  Future<EmployeeHome> myDailyWork(String company) async {
    final scope = sessionScope;
    if (_dailyScope != scope || _dailyCompany != company) clearDailyWork();
    _dailyScope = scope;
    _dailyCompany = company;
    final request = ++_dailyRequest;
    var changed = false;
    final subscription = client.authenticationChanges.listen((_) => changed = true);
    void check() {
      if (changed || !client.isAuthenticated || sessionScope != scope || request != _dailyRequest) {
        throw FrappeClient.queueContextChanged;
      }
    }
    try {
      final result = await _remote('get_my_home', {'company': company});
      check();
      final data = Map<String, dynamic>.from(result as Map);
      if (data['company'] != company) throw const ApiException.protocol();
      final errors = Set<String>.from(data['section_errors'] as List? ?? const []);
      final denied = Set<String>.from(data['section_denied'] as List? ?? const []);
      final links = data['daily_links'] as Map? ?? const {};
      final stale = <String>[];
      const sections = {'attendance': 'attendance_today', 'attendance_reviews': 'attendance_reviews',
        'report': 'work_report_today', 'requests': 'pending_requests', 'notifications': 'notifications', 'photo': 'photo_record'};
      for (final entry in sections.entries) {
        final permission = switch (entry.key) {
          'attendance_reviews' => 'attendance', 'photo' => 'profile',
          'notifications' => null, _ => entry.key,
        };
        final allowed = !denied.contains(entry.key) && !errors.contains('permissions') &&
            (permission == null || links[permission] == true);
        if (!allowed) {
          data[entry.value] = null;
        } else if (errors.contains(entry.key) && _dailyCache?[entry.value] != null) {
          data[entry.value] = _dailyCache![entry.value];
          stale.add(entry.key);
        }
      }
      data['stale_sections'] = stale;
      _dailyCache = data;
      return EmployeeHome.fromJson(data);
    } catch (error) {
      check();
      final cached = _dailyCache;
      if (cached != null && (error is TimeoutException || isRetryableOfflineFailure(error))) {
        return EmployeeHome.fromJson({...cached, 'stale_sections': ['all'], 'daily_links': const {}});
      }
      _dailyCache = null;
      rethrow;
    } finally {
      await subscription.cancel();
    }
  }

  Future<List<Announcement>> announcements() async {
    if (_preview) {
      return (demoData.announcements() as List)
          .map((row) =>
              Announcement.fromJson(Map<String, dynamic>.from(row as Map)))
          .toList();
    }
    return (await _read('list_announcements', {if (scopedCompany != null) 'company': scopedCompany}) as List)
        .map((row) =>
            Announcement.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  Future<List<Announcement>> announcementPage(int start) async {
    if (start == 0) return announcements();
    final rows = await _read('list_announcements', {
      if (scopedCompany != null) 'company': scopedCompany, 'start': start,
    });
    if (rows is! List) throw const ApiException.protocol();
    return rows.map((row) => Announcement.fromJson(Map<String, dynamic>.from(row as Map))).toList();
  }

  /// The server defaults to the current Jalali month and returns one page.
  Future<AttendancePage> attendance(String profileId,
      {String? fromDate, String? toDate, int start = 0, String? query, String dayFilter = 'all'}) async {
    if (_preview) return AttendancePage.fromJson(const {'state': 'unavailable'});
    final scope = sessionScope;
    final value = await _remote('get_attendance', {
      'name': profileId,
      if (dayFilter != 'all') 'day_filter': dayFilter,
      if (fromDate != null) 'from_date': fromDate,
      if (toDate != null) 'to_date': toDate,
      if (start > 0) 'start': start,
      if (query != null && query.isNotEmpty) 'query': query,
    });
    if (sessionScope != scope || !client.isAuthenticated) throw FrappeClient.queueContextChanged;
    if (value is! Map) throw const ApiException.protocol();
    final page = AttendancePage.fromJson(Map<String, dynamic>.from(value));
    if (scopedCompany != null && page.company.isNotEmpty && page.company != scopedCompany) {
      throw const ApiException.protocol();
    }
    return page;
  }

  Future<Map<String, dynamic>> attendanceDirectory(String company, {
    required String fromDate, required String toDate, int start = 0,
    String query = '', String? department, bool reviewOnly = false,
  }) async {
    if (_preview) {
      throw const ApiException(kind: ApiFailureKind.unauthenticated,
        message: 'برای مشاهدهٔ کارکرد واقعی وارد حساب سازمانی شوید.');
    }
    final scope = sessionScope;
    final result = await _remote('get_attendance', {
      'company': company, 'from_date': fromDate, 'to_date': toDate,
      'start': start, 'page_length': 30, 'query': query,
      'include_summary': start == 0 ? 1 : 0,
      if (department != null) 'department': department,
      'review_only': reviewOnly ? 1 : 0,
    });
    if (sessionScope != scope || !client.isAuthenticated) throw FrappeClient.queueContextChanged;
    if (result is! Map || result['company'] != company || result['rows'] is! List) {
      throw const ApiException.protocol();
    }
    return Map<String, dynamic>.from(result);
  }

  Future<void> createManualCheckins(String profileId,
      {required Map<String, dynamic> values, required String requestId}) async {
    final scope = sessionScope;
    if (!client.isAuthenticated) throw FrappeClient.queueContextChanged;
    final body = await client.callMethod('asoud_erp.api.v1.personnel_file.create_manual_checkins',
        data: {'name': profileId, 'values': values, 'request_id': requestId})
        .timeout(const Duration(seconds: 20));
    if (sessionScope != scope || !client.isAuthenticated) throw FrappeClient.queueContextChanged;
    AsoudApiResponse<bool>.fromFrappe(body, (value) {
      if (value is! Map || value['saved'] != true) throw const ApiException.protocol();
      return true;
    });
  }

  Future<({String filename, String contentBase64})> contractFile(
      String contract) async {
    final sample = _preview ? demoData.contractFile(contract) : null;
    if (sample != null) return sample;
    final result = Map<String, dynamic>.from(
        await _remote('get_contract_file', {'contract': contract}) as Map);
    return (
      filename: result['filename']?.toString() ?? '',
      contentBase64: result['content_base64']?.toString() ?? '',
    );
  }

  Future<List<ContractSummary>> saveContract({
    required String profileId,
    required String startDate,
    required String terms,
    String? endDate,
    String? contract,
    bool isSigned = false,
    String? fileBase64,
    String? filename,
    String? externalNumber,
    String? signedOn,
    String? signatureMethod,
    String? externalRevision,
    String? overlapConfirmation,
    bool submit = false,
  }) async {
    final result = await _remote('save_contract', {
        'name': profileId,
        'start_date': startDate,
        'terms': terms,
        if (endDate != null) 'end_date': endDate,
        if (contract != null) 'contract': contract,
        'is_signed': isSigned ? 1 : 0,
        if (fileBase64 != null) 'file': fileBase64,
        if (filename != null) 'filename': filename,
        if (externalNumber != null) 'external_number': externalNumber,
        if (signedOn != null) 'signed_on': signedOn,
        if (signatureMethod != null) 'signature_method': signatureMethod,
        if (externalRevision != null) 'external_revision': externalRevision,
        if (overlapConfirmation != null) 'overlap_confirmation': overlapConfirmation,
        'submit': submit ? 1 : 0,
    });
    if (result is Map) {
      final warning = ContractOverlapWarning.fromResponse(result);
      if (warning != null) throw warning;
    }
    if (result is! List) throw const ApiException.protocol();
    return result.map((row) =>
        ContractSummary.fromJson(Map<String, dynamic>.from(row as Map))).toList();
  }

  Future<void> addPromotion({
    required String profileId,
    required String promotionDate,
    String? designation,
    String? department,
    String? branch,
    String? remarks,
    String? positionCode,
    String? managerMode,
    String? manager,
    String? employmentType,
  }) async {
    final payload = <String, dynamic>{
      'name': profileId,
      'promotion_date': promotionDate,
      if (designation != null) 'designation': designation,
      if (department != null) 'department': department,
      if (branch != null) 'branch': branch,
      if (remarks != null) 'remarks': remarks,
      if (positionCode != null) 'position_code': positionCode,
      if (managerMode != null) 'manager_mode': managerMode,
      if (manager != null) 'manager': manager,
      if (employmentType != null) 'employment_type': employmentType,
    };
    if (positionCode != null || managerMode != null || employmentType != null) {
      final current = client;
      final scope = current is FrappeClient ? current.queueContext : null;
      final body = await client.callMethod('asoud_erp.api.v1.personnel_file.add_promotion', data: payload);
      if (current is FrappeClient && current.queueContext != scope) {
        throw FrappeClient.queueContextChanged;
      }
      final response = body['message'];
      if (response is! Map) throw const ApiException.protocol();
      AsoudApiResponse<dynamic>.parse(Map<String, dynamic>.from(response), (value) => value);
    } else {
      await _remote('add_promotion', payload);
    }
  }

  Future<void> createAnnouncement({
    required String title,
    required String content,
    String? expireOn,
  }) async {
    await _remote('create_announcement', {
      'title': title,
      'content': content,
      if (expireOn != null) 'expire_on': expireOn,
      if (scopedCompany != null) 'company': scopedCompany,
    });
  }
}
