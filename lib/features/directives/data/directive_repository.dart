import 'dart:typed_data';
import 'dart:convert';

import '../../../core/network/frappe_client.dart';
import '../../../core/network/api_exception.dart';
import 'directive_receipt_journal.dart';
import '../domain/directive_models.dart';

/// Only server-authorized choices/actions may be returned by implementations.
/// Action vocabulary used by the UI: save_draft, issue, report, transfer, close;
/// report-level: approve, request_changes. The wire adapter must map the actual
/// backend vocabulary without manufacturing permissions.
abstract interface class DirectiveRepository {
  Future<DirectiveOptions> options(String company);
  Future<DirectiveDetail> getDirective(String company, String id);
  Future<DirectivePage<DirectiveReport>> reports(String company, String id,
      {String? cursor, String? author});
  Future<DirectivePage<DirectiveHistory>> history(String company, String id,
      {String? cursor});
  Future<String> saveDraft(String company, DirectiveDraft draft,
      {required String requestKey});
  Future<String> issue(String company, DirectiveDraft draft,
      {required String requestKey, void Function(String)? onDraftSaved});
  Future<void> report(String company, String id,
      {required DateTime doneDate,
      bool progress = false,
      int? percentage,
      String obstacles = '',
      String nextSteps = '',
      required String body,
      required List<DirectiveAttachment> attachments,
      required String requestKey});
  Future<void> review(String company, String id, String reportId,
      {required bool approve,
      required String reason,
      required String requestKey});
  Future<void> transfer(String company, String id,
      {required String recipientId,
      required String reason,
      required String requestKey,
      String? executorId});
  Future<void> close(String company, String id, {required String requestKey});
  Future<void> start(String company, String id, {required String requestKey});
  Future<DirectiveAttachment> uploadAttachment(String company,
      {String? directiveId,
      required String filename,
      required Uint8List bytes,
      required String requestKey});
  Future<DirectiveDownloadedFile> downloadAttachment(
      String company, String attachmentId);
}

abstract interface class DirectiveStagedAttachmentRepository {
  Future<void> discardStagedAttachment(String company, String directiveId,
      String attachmentId, {required String requestKey});
}

abstract interface class DirectiveLifecycleRepository {
  Future<void> lifecycle(String company, String id, String action,
      {required String requestKey});
}

abstract interface class DirectivePeopleRepository {
  Future<DirectivePage<DirectivePerson>> people(String company,
      {String query = '', String? cursor, String? directive});
}

/// Real API transport, with no demo fallback and no double-unwrapping of the
/// standard success envelope (FrappeApiClient already does that).
/// Maps the dedicated directives API contract.
class DirectiveApiTransport {
  const DirectiveApiTransport(this.client);
  final FrappeApiClient client;
  static const _methods = {
    'options',
    'receipt_status',
    'cancel_directive',
    'extend_directive',
    'list_recovery_directives',
    'list_recovery_managers',
    'recover_directive',
    'list_directive_people',
    'list_directives',
    'get_directive',
    'save_draft',
    'issue',
    'report',
    'start',
    'review',
    'transfer',
    'close',
    'upload_attachment',
    'reports',
    'history',
    'mark_directive_read',
    'archive_directive',
    'discard_directive_draft',
    'discard_staged_attachment',
    'download_attachment'
  };
  Future<dynamic> call(String action, Map<String, dynamic> payload) async {
    if (!_methods.contains(action)) throw ArgumentError.value(action, 'action');
    final concrete = client is FrappeClient ? client as FrappeClient : null;
    final stamp = concrete?.queueContext;
    final result = await client.callAsoudMethod('asoud_erp.api.v1.directives.$action',
        data: payload);
    if (!client.isAuthenticated || concrete?.queueContext != stamp) {
      throw FrappeClient.queueContextChanged;
    }
    return result;
  }
}

Map<String, dynamic> directiveMap(dynamic value) =>
    Map<String, dynamic>.from(value as Map);
List<Map<String, dynamic>> directiveRows(dynamic value) =>
    (value as List? ?? []).map(directiveMap).toList();

class ApiDirectiveRepository implements DirectiveRepository, DirectiveLifecycleRepository, DirectiveStagedAttachmentRepository, DirectivePeopleRepository {
  ApiDirectiveRepository(this.client, {this.recoveryPeople = false})
      : _context = client is FrappeClient ? client.queueContext : null;
  final FrappeApiClient client;
  final Object? _context;
  final bool recoveryPeople;
  final Map<String, int> _versions = {};
  Future<String> resolveCompany(String company) async {
    if (!client.isAuthenticated) {
      throw StateError('برای دستورات سازمانی به سرور وارد شوید.');
    }
    if (company.isNotEmpty) return company;
    final value = (await client.getCurrentUser()).company;
    if (value == null || value.isEmpty) {
      throw StateError('سازمان فعال مشخص نیست.');
    }
    return value;
  }

  Future<Map<String, dynamic>> _call(String method, String company,
          [Map<String, dynamic> data = const {}]) async {
    final concrete = client is FrappeClient ? client as FrappeClient : null;
    if (!client.isAuthenticated || concrete?.queueContext != _context ||
        (!const {'get_directive', 'reports', 'history', 'download_attachment'}.contains(method) &&
            company.isNotEmpty && concrete != null && concrete.queueOffice != null &&
            concrete.queueOffice != company)) {
      throw FrappeClient.queueContextChanged;
    }
    final resolved = ['options', 'list_directives', 'list_directive_people', 'save_draft'].contains(method)
        ? await resolveCompany(company) : company;
    if (concrete?.queueContext != _context) throw FrappeClient.queueContextChanged;
    final key = method == 'receipt_status' ? null : data['request_key'] as String?;
    final scope = concrete?.officeCacheScope(company: resolved);
    // Persist before sending. If the private journal is unavailable, fail
    // safely rather than risk starting an untrackable mutation.
    if (key != null && concrete != null) {
      if (scope == null || concrete.isRepresentingPersonnel) {
        throw FrappeClient.queueContextChanged;
      }
      await _journal.record(scope, key, method);
      if (concrete.queueContext != _context) throw FrappeClient.queueContextChanged;
    }
    try {
      final result = directiveMap(await DirectiveApiTransport(client).call(method, {
        'company': resolved, ...data,
      }));
      if (key != null && !(method == 'recover_directive' && result['completed'] == true) &&
          (result['id'] is! String || (result['id'] as String).isEmpty ||
          (method == 'save_draft' && result['version'] is! num))) {
        throw const ApiException.protocol();
      }
      if (key != null && scope != null) {
        // If deletion fails, the entry is harmless: the server can reconcile it.
        try { await _journal.forget(scope, key); } catch (_) {}
      }
      return result;
    } catch (error) {
      if (key != null && scope != null && error is ApiException &&
          error.code != 'REPLAY_RESULT_UNAVAILABLE' &&
          const {ApiFailureKind.validation, ApiFailureKind.forbidden,
            ApiFailureKind.invalidCredentials, ApiFailureKind.unauthenticated,
            ApiFailureKind.conflict}.contains(error.kind)) {
        // Retain even definite errors if a receipt already exists: a prior
        // attempt may have completed before access or payload changed.
        try {
          final receipt = await receiptStatus(resolved, key);
          if (receipt['state'] == 'unknown') await _journal.forget(scope, key);
        } catch (_) {}
      }
      rethrow;
    }
  }

  static const _journal = DirectiveReceiptJournal();
  String? _receiptScope(String company) {
    final concrete = client is FrappeClient ? client as FrappeClient : null;
    if (concrete == null || concrete.queueContext != _context ||
        concrete.isRepresentingPersonnel) {
      return null;
    }
    return concrete.officeCacheScope(company: company);
  }

  Future<Map<String, String>> pendingReceipts(String company) async {
    final scope = _receiptScope(company);
    if (scope == null) return {};
    final result = await _journal.pending(scope);
    if (_receiptScope(company) != scope) throw FrappeClient.queueContextChanged;
    return result;
  }

  Future<Map<String, dynamic>> receiptStatus(String company, String key) =>
      _call('receipt_status', company, {'request_key': key});

  Future<void> forgetReceipt(String company, String key) async {
    final scope = _receiptScope(company);
    if (scope == null) throw FrappeClient.queueContextChanged;
    await _journal.forget(scope, key);
  }

  DirectivePerson _person(dynamic raw) {
    final r = directiveMap(raw);
    return DirectivePerson(
        id: r['id'] as String,
        name: r['name'] as String? ?? '',
        department: r['department'] as String? ?? '',
        position: r['position'] as String? ?? '');
  }

  DirectiveAttachment _file(dynamic raw) {
    final r = directiveMap(raw);
    return DirectiveAttachment(
        id: r['id'] as String,
        filename: r['filename'] as String,
        size: (r['size'] as num? ?? 0).toInt(),
        contentType: r['content_type'] as String? ?? '',
        staged: r['staged'] == true);
  }

  DirectiveFilePolicy? _policy(dynamic raw) {
    if (raw == null) return null;
    final r = directiveMap(raw);
    return DirectiveFilePolicy(
        maxBytes: (r['max_bytes'] as num).toInt(),
        maxCount: (r['max_count'] as num?)?.toInt(),
        extensions: List<String>.from(r['extensions'] as List));
  }

  Set<String> _actions(dynamic value) => Set<String>.from(value as List? ?? []);
  @override
  Future<DirectiveOptions> options(String company) async {
    final r = await _call('options', company, {'include_people': false});
    return DirectiveOptions(
        people: directiveRows(r['people']).map(_person).toList(),
        priorities: directiveRows(r['priorities'])
            .map((p) =>
                DirectiveChoice(p['value'] as String, p['label'] as String))
            .toList(),
        allowedActions: _actions(r['allowed_actions']),
        today: DateTime.parse(r['today'] as String),
        filePolicy: _policy(r['file_policy']));
  }

  Future<Map<String, dynamic>> listPage(String? company,
      {bool allOffices = false, String? cursor, String query = '', String? view,
        String? box, String? directiveState, String sortOrder = 'newest', Map<String, String> filters = const {}}) async {
    if (!client.isAuthenticated) throw StateError('برای دریافت کارتابل وارد شوید.');
    return directiveMap(await DirectiveApiTransport(client).call('list_directives', {
      if (!allOffices) 'company': await resolveCompany(company ?? ''),
      'all_offices': allOffices ? 1 : 0,
      'summary': 1,
      if (cursor?.startsWith('after:') == true) 'cursor': cursor
      else 'start': cursor ?? '0',
      'query': query, 'view': view, 'box': box, 'sort_order': sortOrder, 'filters': filters,
      if (directiveState != null && directiveState.isNotEmpty) 'directive_state': directiveState,
    }));
  }

  Future<List<Map<String, dynamic>>> list(String company) async {
    final result = <Map<String, dynamic>>[];
    String? cursor;
    do {
      final r =
          await _call('list_directives', company, {'start': cursor ?? '0'});
      result.addAll(directiveRows(r['items']));
      cursor = r['next_cursor'] as String?;
    } while (cursor != null);
    return result;
  }

  @override
  Future<DirectiveDetail> getDirective(String company, String id) async {
    final r = await _call('get_directive', company, {'directive': id, 'paged_choices': true});
    _versions[id] = (r['version'] as num? ?? 0).toInt();
    return DirectiveDetail(
        id: id,
        company: r['company'] as String,
        number: r['number'] as String,
        subject: r['subject'] as String,
        body: r['body'] as String,
        priority: r['priority'] as String,
        priorityLabel: directiveLabel(r['priority'] as String),
        status: directiveLabel(r['status'] as String),
        isDraft: r['is_draft'] == true,
        confidential: r['confidential'] == true,
        discarded: r['discarded'] == true,
        issuerAvailable: r['issuer_available'] != false,
        progress: (r['progress'] as num?)?.toDouble(),
        lastActionAt: DateTime.tryParse(r['last_action_at'] as String? ?? '')?.toLocal(),
        issuer: _person(r['issuer']),
        originalIssuer: r['original_issuer'] == null ? null : _person(r['original_issuer']),
        currentUserId: r['current_user_id'] as String,
        today: DateTime.parse(r['today'] as String),
        issueDate: DateTime.tryParse(r['issue_date'] as String? ?? ''),
        dueDate: DateTime.tryParse(r['due_date'] as String? ?? ''),
        reminderAt: DateTime.tryParse(r['reminder_at'] as String? ?? '')?.toLocal(),
        allowedActions: _actions(r['allowed_actions']),
        executors: directiveRows(r['executors'])
            .map((e) => DirectiveExecutor(
                person: _person(e['person']),
                status: directiveLabel(e['status'] as String),
                isPrimary: e['is_primary'] == true,
                progress: (e['progress'] as num?)?.toInt(),
                readAt: DateTime.tryParse(e['read_at'] as String? ?? '')?.toLocal(),
                startedAt: DateTime.tryParse(e['started_at'] as String? ?? '')?.toLocal(),
                lastReportAt: DateTime.tryParse(e['last_report_at'] as String? ?? '')?.toLocal(),
                reviewNote: e['review_note'] as String? ?? '',
                overdue: e['overdue'] == true))
            .toList(),
        attachments: directiveRows(r['attachments']).map(_file).toList(),
        stagedAttachments: directiveRows(r['staged_attachments']).map(_file).toList(),
        allowTransfer: r['allow_transfer'] == true,
        allReportsApproved: r['all_reports_approved'] == true,
        transferChoices:
            directiveRows(r['transfer_choices']).map(_person).toList(),
        filePolicy: _policy(r['file_policy']));
  }

  @override
  Future<DirectivePage<DirectiveReport>> reports(String company, String id,
      {String? cursor, String? author}) async {
    final r = await _call('reports', company, {
      'directive': id,
      'start': cursor ?? '0',
      if (author != null) 'author': author
    });
    return DirectivePage(
        items: directiveRows(r['items'])
            .map((p) => DirectiveReport(
                id: p['id'] as String,
                author: _person(p['author']),
                body: p['body'] as String,
                percentage: (p['percentage'] as num?)?.toInt(),
                obstacles: p['obstacles'] as String? ?? '',
                nextSteps: p['next_steps'] as String? ?? '',
                reportType: p['report_type'] as String? ?? 'final',
                doneDate: DateTime.parse(p['done_date'] as String),
                createdAt: p['created_at'] as String,
                reviewedAt: p['reviewed_at'] as String?,
                reviewer: p['reviewer'] == null ? null : _person(p['reviewer']),
                status: directiveLabel(p['status'] as String),
                allowedActions: _actions(p['allowed_actions']),
                attachments:
                    directiveRows(p['attachments']).map(_file).toList(),
                version: (p['version'] as num).toInt(),
                reviewNote: p['review_note'] as String? ?? ''))
            .toList(),
        nextCursor: r['next_cursor'] as String?);
  }

  @override
  Future<DirectivePage<DirectiveHistory>> history(String company, String id,
      {String? cursor}) async {
    final r = await _call(
        'history', company, {'directive': id, 'start': cursor ?? '0'});
    return DirectivePage(
        items: directiveRows(r['items'])
            .map((p) => DirectiveHistory(
                action: p['action'] as String,
                actor: p['actor'] as String,
                createdAt: p['created_at'] as String,
                description: p['description'] as String,
                reference: p['reference'] as String))
            .toList(),
        nextCursor: r['next_cursor'] as String?);
  }

  String _date(DateTime date) => date.toIso8601String().split('T').first;
  @override
  Future<String> saveDraft(String company, DirectiveDraft draft,
      {required String requestKey}) async {
    final r = await _call('save_draft', company, {
      'request_key': requestKey,
      'payload': {
        'id': draft.id,
        'version': _versions[draft.id] ?? 0,
        'subject': draft.subject,
        'body': draft.body,
        'priority': draft.priority,
        'due_date': draft.dueDate == null ? null : _date(draft.dueDate!),
        'reminder_at': draft.reminderAt?.toUtc().toIso8601String(),
        'executor_ids': draft.executorIds,
        'primary_id': draft.primaryId,
        'allow_transfer': draft.allowTransfer,
        'confidential': draft.confidential,
        'attachment_ids': draft.attachments.map((f) => f.id).toList()
      }
    });
    final id = r['id'] as String;
    _versions[id] = (r['version'] as num).toInt();
    return id;
  }

  Future<void> manage(String company, String id, String action, String reason,
      {DateTime? dueDate, required String requestKey}) async {
    if (!const {'cancel', 'extend'}.contains(action)) throw ArgumentError.value(action);
    await _call('${action}_directive', company, {
      'directive': id, 'version': _versions[id], 'reason': reason,
      if (action == 'extend') 'due_date': _date(dueDate!),
      'request_key': requestKey,
    });
  }

  Future<Map<String, dynamic>> recoverable(String company, {String? cursor}) =>
      _call('list_recovery_directives', company, {'start': cursor ?? '0'});

  Future<void> recover(String company, String id, String substitute, int version,
      String reason, {required String requestKey}) async {
    await _call('recover_directive', company, {
      'directive': id, 'substitute': substitute, 'version': version,
      'reason': reason, 'request_key': requestKey,
    });
  }

  final Map<String, ({String id, int version})> _issuedDrafts = {};
  @override
  Future<DirectivePage<DirectivePerson>> people(String company,
      {String query = '', String? cursor, String? directive}) async {
    final result = await _call(recoveryPeople ? 'list_recovery_managers' : 'list_directive_people', company, {
      'query': query, 'start': cursor ?? '0',
      if (directive != null) 'directive': directive,
    });
    return DirectivePage(items: directiveRows(result['items']).map(_person).toList(),
        nextCursor: result['next_cursor'] as String?);
  }
  @override
  Future<void> lifecycle(String company, String id, String action,
      {required String requestKey}) async {
    final method = switch (action) {
      'mark_read' => 'mark_directive_read',
      'archive' => 'archive_directive',
      'discard_draft' => 'discard_directive_draft',
      _ => throw ArgumentError.value(action, 'action'),
    };
    await _call(method, company, {
      'directive': id,
      'request_key': requestKey,
      if (action != 'mark_read') 'version': _versions[id],
    });
  }
  @override
  Future<String> issue(String company, DirectiveDraft draft,
      {required String requestKey, void Function(String)? onDraftSaved}) async {
    var saved = _issuedDrafts[requestKey];
    if (saved == null) {
      final id = await saveDraft(company, draft,
          requestKey: '${requestKey}_draft');
      saved = (id: id, version: _versions[id]!);
      _issuedDrafts[requestKey] = saved;
    }
    onDraftSaved?.call(saved.id);
    final r = await _call('issue', company, {
      'directive': saved.id,
      'version': saved.version,
      'request_key': requestKey
    });
    return r['id'] as String;
  }

  @override
  Future<void> report(String company, String id,
      {required DateTime doneDate,
      bool progress = false,
      int? percentage,
      String obstacles = '',
      String nextSteps = '',
      required String body,
      required List<DirectiveAttachment> attachments,
      required String requestKey}) async {
    await _call('report', company, {
      'directive': id,
      'request_key': requestKey,
      'payload': {
        'done_date': _date(doneDate),
        'report_type': progress ? 'progress' : 'final',
        'percentage': percentage,
        'obstacles': obstacles,
        'next_steps': nextSteps,
        'body': body,
        'attachment_ids': attachments.map((f) => f.id).toList()
      }
    });
  }

  @override
  Future<void> review(String company, String id, String reportId,
      {required bool approve,
      required String reason,
      required String requestKey}) async {
    await _call('review', company, {
      'directive': id,
      'report_id': reportId,
      'approve': approve,
      'reason': reason,
      'request_key': requestKey
    });
  }

  @override
  Future<void> transfer(String company, String id,
      {required String recipientId,
      required String reason,
      required String requestKey,
      String? executorId}) async {
    await _call('transfer', company, {
      'directive': id,
      'recipient_id': recipientId,
      'executor_id': executorId,
      'reason': reason,
      'request_key': requestKey
    });
  }

  @override
  Future<void> close(String company, String id,
      {required String requestKey}) async {
    await _call('close', company, {'directive': id, 'request_key': requestKey});
  }

  @override
  Future<void> start(String company, String id,
      {required String requestKey}) async {
    await _call('start', company, {'directive': id, 'request_key': requestKey});
  }

  @override
  Future<DirectiveAttachment> uploadAttachment(String company,
      {String? directiveId,
      required String filename,
      required Uint8List bytes,
      required String requestKey}) async {
    if (directiveId == null) throw StateError('ابتدا پیش‌نویس را ذخیره کنید.');
    return _file(await _call('upload_attachment', company, {
      'directive': directiveId,
      'filename': filename,
      'content_base64': base64Encode(bytes),
      'request_key': requestKey
    }));
  }

  @override
  Future<void> discardStagedAttachment(String company, String directiveId,
      String attachmentId, {required String requestKey}) async {
    await _call('discard_staged_attachment', company, {
      'directive': directiveId,
      'attachment': attachmentId,
      'request_key': requestKey,
    });
  }

  @override
  Future<DirectiveDownloadedFile> downloadAttachment(
      String company, String attachmentId) async {
    final r = await _call(
        'download_attachment', company, {'attachment': attachmentId});
    return DirectiveDownloadedFile(
        r['filename'] as String, base64Decode(r['content_base64'] as String));
  }
}

String directiveLabel(String value) =>
    const {
      'Draft': 'پیش‌نویس',
      'Sent': 'ابلاغ‌شده',
      'Issued': 'ابلاغ‌شده',
      'Progress': 'گزارش پیشرفت',
      'Closed': 'مختومه',
      'Archived': 'بایگانی‌شده',
      'Cancelled': 'لغوشده',
      'Pending': 'در انتظار انجام',
      'Awaiting Review': 'منتظر بررسی',
      'Returned': 'نیازمند اصلاح',
      'Approved': 'تأییدشده',
      'Transferred': 'منتقل‌شده',
      'In Progress': 'در حال انجام',
      'Medium': 'عادی',
      'High': 'مهم',
      'Urgent': 'فوری'
    }[value] ??
    value;
