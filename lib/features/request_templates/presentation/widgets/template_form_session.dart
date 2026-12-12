import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/offline/queued_offline_exception.dart';
import '../../../../core/offline/offline_failure.dart';
import '../../../form_builder/form_runtime/request_review_dialog.dart';
import '../../../workflows/data/generic_request_repository.dart';
import '../../../workflows/presentation/widgets/request_form_controller.dart';
import '../../../workflows/presentation/widgets/request_review_fields.dart';
import '../../../workflows/presentation/widgets/request_status.dart';

/// Extra form rules of a template: maps a field key to the error to show.
typedef TemplateFormRule = Map<String, String> Function(
    RequestFormController form);

/// A confirmed creation, or the result of saving an edit.
class TemplateSubmitOutcome {
  const TemplateSubmitOutcome(
      {required this.edited,
      this.request,
      this.queuedMessage});

  /// True after an edit, false after a create.
  final bool edited;

  /// The confirmed server request (or local-only demo row), null after an edit.
  final Map<String, dynamic>? request;

  /// Set when an edit was queued offline («ذخیره شد؛ پس از اتصال ارسال می‌شود»).
  final String? queuedMessage;
}

/// Everything a template form page shares: the [form] controller, the request
/// id, saving/error state and the create or update call. The pages only lay the
/// fields out.
class TemplateFormSession extends ChangeNotifier {
  TemplateFormSession({
    required this.repository,
    required this.type,
    this.existing,
    RequestFilePicker? filePicker,
    this.rules = const [],
  }) : form = RequestFormController.fromType(type,
            existing: existing,
            loadOptions: RequestFormController.loaderFor(repository),
            filePicker: filePicker,
            showRequiredMarks: true) {
    form.addListener(_applyRules);
    _applyRules();
  }

  final GenericRequestRepository repository;
  final Map<String, dynamic> type;
  final Map<String, dynamic>? existing;
  final RequestFormController form;
  final List<TemplateFormRule> rules;
  final String requestId = GenericRequestRepository.requestId();

  /// Key of the `Form` that [AsoudFormPage] wraps the sections in. The
  /// sections validate through [form], so nothing reads this state.
  final formKey = GlobalKey<FormState>();
  bool saving = false;
  bool _reviewing = false;
  String? error;
  final Set<String> _ruleKeys = {};
  bool _applying = false;

  bool get editing => existing != null;
  String get templateKey => '${type['template_key'] ?? ''}';
  String get typeTitle => '${type['workflow_title'] ?? ''}';

  void _applyRules() {
    if (_applying) return;
    _applying = true;
    try {
      final next = <String, String>{};
      for (final rule in rules) {
        next.addAll(rule(form));
      }
      for (final key in {..._ruleKeys}) {
        if (!next.containsKey(key)) {
          form.setExternalError(key, null);
          _ruleKeys.remove(key);
        }
      }
      for (final entry in next.entries) {
        if (form.errorFor(entry.key) != entry.value) {
          form.setExternalError(entry.key, entry.value);
        }
        _ruleKeys.add(entry.key);
      }
    } finally {
      _applying = false;
    }
  }

  /// The exact `create_request` arguments (CONTRACT §4.3): `template_key`,
  /// `subject` only when the user types it, `values` and `attachments`.
  Map<String, dynamic> buildPayload() => {
        'template_key': templateKey,
        if (form.subjectMode == 'input') 'subject': form.subject.text.trim(),
        'values': form.payloadValues(),
        'attachments': form.attachmentUploads(),
      };

  void setError(String? message) {
    error = message;
    notifyListeners();
  }

  Future<TemplateSubmitOutcome?> review(BuildContext context,
      {List<ReviewLine> extra = const []}) async {
    if (editing) return _saveEdit();
    if (saving || _reviewing) return null;
    _applyRules();
    if (!form.validate() || form.hasExternalErrors) {
      setError('لطفاً خطاهای فرم را برطرف کنید.');
      return null;
    }
    _reviewing = true;
    setError(null);
    try {
      final payload = buildPayload();
      final values = payload['values'] as Map<String, dynamic>;
      final client = context.read<FrappeApiClient?>();
      final user = client?.isAuthenticated == true ? await client!.getCurrentUser() : null;
      if (!context.mounted) return null;
      final display = requestReviewFields(form, user == null ? values
          : (Map<String, dynamic>.of(values)..remove('requester')));
      return await showRequestReview<TemplateSubmitOutcome>(context,
        title: 'بازبینی $typeTitle',
        rows: [
          if (user != null) (label: 'متقاضی', value: user.employeeName ?? user.fullName),
          if (form.subjectMode == 'input')
            (label: form.subjectLabel, value: form.subject.text.trim()),
          ...display.rows,
          ...extra,
        ],
        notes: display.notes,
        attachments: form.attachmentUploads().map((item) => item['filename'] ?? 'پیوست خصوصی').toList(),
        send: () async {
          final result = await repository.create(payload, requestId);
          if (result == null || '${result['name'] ?? ''}'.trim().isEmpty) {
            throw const ApiException(kind: ApiFailureKind.network,
                message: 'نتیجهٔ ارسال هنوز مشخص نیست. در تلاش دوباره، وضعیت همین ثبت بررسی می‌شود.');
          }
          return TemplateSubmitOutcome(edited: false, request: result);
        },
      );
    } catch (failure) {
      if (context.mounted) setError(offlineFailureMessage(failure));
      return null;
    } finally {
      _reviewing = false;
    }
  }

  Future<TemplateSubmitOutcome?> _saveEdit() async {
    if (saving) return null;
    _applyRules();
    if (!form.validate() || form.hasExternalErrors) {
      error = 'لطفاً خطاهای فرم را برطرف کنید.';
      notifyListeners();
      return null;
    }
    saving = true;
    error = null;
    notifyListeners();
    try {
      final uploads = form.attachmentUploads();
      final removed = form.removedAttachmentNames;
      final text = form.subjectMode == 'input' ? form.subject.text.trim() : '';
      await repository.update('${existing!['name']}', text, form.payloadValues(),
          attachments: uploads.isEmpty ? null : uploads,
          removeAttachments: removed.isEmpty ? null : removed);
      return const TemplateSubmitOutcome(edited: true);
    } on QueuedOfflineException catch (e) {
      return TemplateSubmitOutcome(edited: true, queuedMessage: e.message);
    } catch (e) {
      error = requestErrorMessage(e, 'ذخیره تغییرات انجام نشد.');
      return null;
    } finally {
      saving = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    form.removeListener(_applyRules);
    form.dispose();
    super.dispose();
  }
}
