import 'dart:async';
import '../../../../core/network/api_exception.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/network/frappe_client.dart';
import '../../data/workflow_action_repository.dart';

import '../../domain/entities/workflow_task.dart';
import '../../domain/repositories/workflow_task_repository.dart';
import '../../domain/repositories/workflow_task_supplementary_repository.dart';

enum WorkflowTaskDetailStatus { loading, ready, saving, success, failure }

class WorkflowTaskDetailState extends Equatable {
  const WorkflowTaskDetailState({
    this.status = WorkflowTaskDetailStatus.loading,
    this.detail,
    this.values = const {},
    this.supplementaryValues = const {},
    this.message,
    this.offline = false,
    this.failure,
  });
  final WorkflowTaskDetailStatus status;
  final WorkflowTaskDetail? detail;
  final Map<String, dynamic> values;

  /// The approval stage's supplementary form values, kept apart from the
  /// decision `values` (contract C6).
  final Map<String, dynamic> supplementaryValues;
  final String? message;
  final bool offline;
  final Object? failure;
  WorkflowTaskDetailState copyWith({
    WorkflowTaskDetailStatus? status,
    WorkflowTaskDetail? detail,
    Map<String, dynamic>? values,
    Map<String, dynamic>? supplementaryValues,
    String? message,
    bool? offline,
    Object? failure,
    bool clearFeedback = false,
  }) => WorkflowTaskDetailState(
    status: status ?? this.status,
    detail: detail ?? this.detail,
    values: values ?? this.values,
    supplementaryValues: supplementaryValues ?? this.supplementaryValues,
    message: message ?? (clearFeedback ? null : this.message),
    offline: offline ?? this.offline,
    failure: failure ?? (clearFeedback ? null : this.failure),
  );

  @override
  List<Object?> get props =>
      [status, detail, values, supplementaryValues, message, offline, failure];
}

class WorkflowTaskDetailCubit extends Cubit<WorkflowTaskDetailState> {
  WorkflowTaskDetailCubit(this._repository, this.task, {this.actionClient})
       : super(const WorkflowTaskDetailState()) {
    final client = actionClient;
    _authentication = (client is FrappeClient ? client.accessChanges : client?.authenticationChanges)?.listen((_) {
      _scopeInvalidated = true;
      _invalidate();
      if (!isClosed) {
        emit(const WorkflowTaskDetailState(status: WorkflowTaskDetailStatus.failure,
          message: 'نشست یا دفتر تغییر کرده است؛ به کارتابل برگردید و اقدام را دوباره باز کنید.'));
      }
    });
  }
  final WorkflowTaskRepository _repository;
  final String task;
  int _generation = 0;
  bool _scopeInvalidated = false;
  StreamSubscription<bool>? _authentication;
  bool _active(int generation) => !isClosed && generation == _generation;
  void _invalidate() {
    ++_generation;
    _valuesEdited = false;
    _supplementaryEdited = false;
    _actionRepository = null;
  }
  @override
  Future<void> close() async {
    _invalidate();
    await _authentication?.cancel();
    await super.close();
  }
  bool get hasUnsavedChanges => _valuesEdited || _supplementaryEdited;
  void discardChanges() {
    _valuesEdited = false;
    _supplementaryEdited = false;
    emit(state.copyWith(values: state.detail?.values ?? const {}));
  }
  bool _valuesEdited = false;
  bool _supplementaryEdited = false;
  final FrappeApiClient? actionClient;
  WorkflowActionRepository? _actionRepository;
  WorkflowActionRepository get _action => _actionRepository ??= WorkflowActionRepository(actionClient!, state.detail!.actionCompany, task,
    uploads: state.detail!.allowAddAttachments, taskCompany: state.detail!.task.company);

  void setValues(Map<String, dynamic> values) {
    if (_scopeInvalidated || isClosed) return;
    _valuesEdited = true;
    emit(state.copyWith(clearFeedback: true,
    status: WorkflowTaskDetailStatus.ready, values: values,
    ));
  }

  void setSupplementaryValues(Map<String, dynamic> values) {
    if (_scopeInvalidated || isClosed) return;
    _supplementaryEdited = true;
    emit(state.copyWith(clearFeedback: true,
    status: WorkflowTaskDetailStatus.ready,
    supplementaryValues: values));
  }

  /// True when the task's stage has a supplementary form binding.
  bool get _hasSupplementaryForm =>
      state.detail?.supplementaryForm.isNotEmpty == true;

  /// The repository that can send the supplementary values, if any. Only used
  /// when the user actually typed something; an empty form keeps the plain
  /// decision path so offline preview and legacy flows are unaffected.
  WorkflowTaskSupplementaryRepository? get _supplementaryRepository =>
      _hasSupplementaryForm && state.supplementaryValues.isNotEmpty
          ? _repository is WorkflowTaskSupplementaryRepository
              ? _repository as WorkflowTaskSupplementaryRepository
              : null
          : null;

  Future<bool> performAction(String action) async {
    final generation = _generation;
    if (_scopeInvalidated || state.status == WorkflowTaskDetailStatus.saving || state.detail == null) return false;
    if (actionClient == null || state.offline || !actionClient!.isAuthenticated) {
      _failure(StateError('ثبت اقدام نیازمند ارتباط واقعی با سرور است.')); return false;
    }
    emit(state.copyWith(clearFeedback: true, status: WorkflowTaskDetailStatus.saving,
      ));
    try {
      await _action.perform(action, state.values);
      if (!_active(generation)) return false;
      if (action == 'Complete') {
        emit(state.copyWith(clearFeedback: true, status: WorkflowTaskDetailStatus.success,
          message: 'اقدام ثبت و تکمیل شد.')); return true;
      }
      await load();
      if (isClosed || state.status == WorkflowTaskDetailStatus.failure) return false;
      emit(state.copyWith(clearFeedback: true, status: WorkflowTaskDetailStatus.ready,
        message: action == 'Claim' ? 'اقدام دریافت شد.' : 'وضعیت اقدام ثبت شد؛ گردش کار در همین مرحله باقی ماند.'));
      return true;
    } catch (error) { if (_active(generation)) _failure(error); return false; }
  }

  Future<void> load() async {
    if (isClosed || _scopeInvalidated) return;
    final generation = ++_generation;
    emit(state.copyWith(status: WorkflowTaskDetailStatus.loading, clearFeedback: true));
    try {
      final detail = await _repository.getTask(task);
      if (!_active(generation)) return;
      final rawSupplementary = detail.supplementaryForm['values'];
      emit(state.copyWith(clearFeedback: true,
        status: WorkflowTaskDetailStatus.ready,
        detail: detail,
        values: _valuesEdited ? state.values : detail.values,
        supplementaryValues: _supplementaryEdited ? state.supplementaryValues : rawSupplementary is Map
            ? Map<String, dynamic>.from(rawSupplementary)
            : const {},
        offline: _repository.isOfflinePreview,
      ));
    } catch (error) {
      if (_active(generation)) _failure(error);
    }
  }

  Future<bool> reassign(String user, {String? reason}) async {
    final generation = _generation;
    if (state.status == WorkflowTaskDetailStatus.saving) return false;
    if (state.detail?.allowReassign != true || state.detail?.task.canAct != true || state.detail?.requiresClaim == true ||
        actionClient == null || !actionClient!.isAuthenticated || state.offline) {
      _failure(StateError('واگذاری این اقدام در وضعیت فعلی مجاز نیست.'));
      return false;
    }
    emit(state.copyWith(clearFeedback: true, status: WorkflowTaskDetailStatus.saving));
    try {
      await _action.reassign(user, reason: reason);
      if (!_active(generation)) return false;
      emit(state.copyWith(clearFeedback: true, status: WorkflowTaskDetailStatus.success,
          message: 'وظیفه به مسئول جدید واگذار شد.'));
      return true;
    } catch (error) {
      if (_active(generation)) _failure(error);
      return false;
    }
  }

  void setValue(String key, dynamic value) {
    if (_scopeInvalidated || isClosed) return;
    _valuesEdited = true;
    emit(state.copyWith(clearFeedback: true,
        status: WorkflowTaskDetailStatus.ready,
        values: {...state.values, key: value},
      ));
  }

  String? validate() {
    final detail = state.detail;
    if (detail == null) return 'فرم مرحله دریافت نشده است.';
    for (final field in detail.fields.where((field) => field.required)) {
      final value = state.values[field.key];
      if (value == null || value == '' || (value is List && value.isEmpty)) {
        return 'فیلد «${field.label}» الزامی است.';
      }
    }
    num? number(Object? value) {
      if (value is num) return value;
      return num.tryParse((value ?? '').toString().replaceAll(',', ''));
    }
    for (final field in detail.fields) {
      final value = number(state.values[field.key]);
      if (value != null && field.minValueExclusive != null &&
          value <= field.minValueExclusive!) {
        return 'مقدار «${field.label}» باید بیشتر از ${field.minValueExclusive} باشد.';
      }
      final maximum = number(detail.requestValues[field.maxFromRequest]);
      if (value != null && maximum != null && value > maximum) {
        return 'مقدار «${field.label}» نباید از مقدار درخواست‌شده بیشتر باشد.';
      }
      final comparison = number(detail.requestValues[field.reasonRequiredIfLessThan]);
      if (value != null && comparison != null && value < comparison) {
        final reason = state.values[field.reasonField]?.toString().trim() ?? '';
        if (reason.isEmpty) return 'ثبت علت کاهش الزامی است.';
      }
      if (field.rowsFromRequest == null) continue;
      final rows = state.values[field.key];
      final requestRows = detail.requestValues[field.rowsFromRequest];
      if (rows is! List || requestRows is! List || rows.length != requestRows.length) {
        return 'تعداد ردیف‌های «${field.label}» نباید تغییر کند.';
      }
      for (var index = 0; index < rows.length; index++) {
        if (rows[index] is! Map || requestRows[index] is! Map) continue;
        for (final column in field.columns) {
          final rowValue = number((rows[index] as Map)[column.key]);
          final rowMaximum = number((requestRows[index] as Map)[column.maxFromRow]);
          if (rowValue != null && rowMaximum != null && rowValue > rowMaximum) {
            return 'مقدار «${column.label}» در ردیف ${index + 1} نباید از مقدار درخواست‌شده بیشتر باشد.';
          }
        }
      }
    }
    return null;
  }

  /// A supplementary form the repository cannot send must not be dropped
  /// silently; the decision or draft is blocked until it can be sent.
  bool get _supplementaryBlocked =>
      _hasSupplementaryForm &&
      _supplementaryRepository == null &&
      state.supplementaryValues.isNotEmpty;

  void _supplementaryUnsupported() {
    emit(state.copyWith(clearFeedback: true,
        status: WorkflowTaskDetailStatus.failure,
        message: 'این نسخه از برنامه امکان ثبت فرم تکمیلی را ندارد.'));
  }

  Future<bool> saveDraft() async {
    final generation = _generation;
    if (state.status == WorkflowTaskDetailStatus.saving || state.detail?.task.canAct != true || state.detail?.requiresClaim == true) return false;
    if (_supplementaryBlocked) {
      _supplementaryUnsupported();
      return false;
    }
    emit(state.copyWith(clearFeedback: true,
        status: WorkflowTaskDetailStatus.saving,
        offline: state.offline));
    try {
      if (state.detail?.actionSchema.isNotEmpty == true) {
        if (actionClient == null || !actionClient!.isAuthenticated || state.offline) throw StateError('ذخیرهٔ پیش‌نویس اقدام به ارتباط با سرور نیاز دارد.');
        await _action.draft(state.values);
      } else {
        final supplementary = _supplementaryRepository;
        if (supplementary != null) {
          await supplementary.saveDraftWithSupplementary(task, state.values,
              supplementaryValues: state.supplementaryValues);
        } else { await _repository.saveDraft(task, state.values); }
      }
      if (!_active(generation)) return false;
      _valuesEdited = false;
      _supplementaryEdited = false;
      emit(state.copyWith(clearFeedback: true,
          status: WorkflowTaskDetailStatus.ready,
          offline: _repository.isOfflinePreview,
          message: _repository.isOfflinePreview
              ? 'پیش‌نویس داخل گوشی ذخیره شد.'
              : 'پیش‌نویس ذخیره شد.'));
      return true;
    } catch (error) {
      if (_active(generation)) _failure(error);
      return false;
    }
  }

  Future<void> setAttachment(
      String key, String filename, List<int> bytes) async {
    if (_scopeInvalidated || isClosed || state.detail?.task.canAct != true || state.status == WorkflowTaskDetailStatus.saving) return;
    final generation = _generation;
    emit(state.copyWith(clearFeedback: true,
        status: WorkflowTaskDetailStatus.saving,
        offline: state.offline));
    try {
      final url = await _repository.uploadAttachment(
          task: task, filename: filename, bytes: bytes);
      if (_active(generation)) setValue(key, url);
    } catch (error) {
      if (_active(generation)) _failure(error);
    }
  }

  Future<String?> uploadTableAttachment(
      String filename, List<int> bytes) async {
    if (_scopeInvalidated || isClosed || state.detail?.task.canAct != true || state.status == WorkflowTaskDetailStatus.saving) return null;
    final generation = _generation;
    emit(state.copyWith(clearFeedback: true,
        status: WorkflowTaskDetailStatus.saving,
        offline: state.offline));
    try {
      final url = await _repository.uploadAttachment(
          task: task, filename: filename, bytes: bytes);
      if (!_active(generation)) return null;
      emit(state.copyWith(clearFeedback: true,
          status: WorkflowTaskDetailStatus.ready,
          offline: state.offline));
      return url;
    } catch (error) {
      if (_active(generation)) _failure(error);
      return null;
    }
  }

  Future<bool> submit(String action, {String? comment}) async {
    final generation = _generation;
    if (state.status == WorkflowTaskDetailStatus.saving || state.detail == null) return false;
    final detail = state.detail!;
    if (!detail.task.canAct || detail.requiresClaim ||
        (action == 'Reject' && !detail.allowReject) ||
        (action == 'Return' && !detail.allowReturn)) { return false; }
    if ((detail.commentRequired || action == 'Reject' || action == 'Return') &&
        (comment?.trim().isEmpty ?? true)) {
      emit(state.copyWith(status: WorkflowTaskDetailStatus.failure,
        message: 'ثبت توضیحات برای این تصمیم الزامی است.'));
      return false;
    }
    final error = validate();
    if ({'Complete', 'Approve'}.contains(action) && error != null) {
      emit(state.copyWith(clearFeedback: true,
          status: WorkflowTaskDetailStatus.failure,
          message: error));
      return false;
    }
    if (_supplementaryBlocked) {
      _supplementaryUnsupported();
      return false;
    }
    emit(state.copyWith(clearFeedback: true,
        status: WorkflowTaskDetailStatus.saving,
        offline: state.offline));
    try {
      final supplementary = _supplementaryRepository;
      if (supplementary != null) {
        await supplementary.completeTaskWithSupplementary(
            task: task,
            action: action,
            comment: comment,
            response: state.values,
            supplementaryValues: state.supplementaryValues);
      } else {
        await _repository.completeTask(
            task: task, action: action, comment: comment, response: state.values);
      }
      if (!_active(generation)) return false;
      emit(state.copyWith(clearFeedback: true,
          status: WorkflowTaskDetailStatus.success,
          offline: _repository.isOfflinePreview,
          message: _repository.isOfflinePreview
              ? 'اقدام محلی ثبت شد و هنوز به سرور ارسال نشده است.'
              : 'اقدام با موفقیت ثبت شد.'));
      return true;
    } catch (error) {
      if (_active(generation)) _failure(error);
      return false;
    }
  }

  void _failure(Object error) {
    if (isClosed) return;
    if (error is ApiException && {
      ApiFailureKind.forbidden, ApiFailureKind.unauthenticated,
      ApiFailureKind.conflict,
    }.contains(error.kind)) {
      _invalidate();
      emit(WorkflowTaskDetailState(status: WorkflowTaskDetailStatus.failure,
        message: failureDetail(error), failure: error));
      return;
    }
    emit(state.copyWith(clearFeedback: true,
      status: WorkflowTaskDetailStatus.failure,
      message: failureDetail(error), failure: error));
  }
}
