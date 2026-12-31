import 'workflow_instance_detail_page.dart';
import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/file_name_label.dart';
import '../../../../core/utils/persian_server_values.dart';
import '../../../../core/utils/persian_format.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/asoud_form.dart';
import '../../../../core/widgets/states.dart';
import '../../../../core/network/frappe_client.dart';
import '../../data/generic_request_repository.dart';
import '../../data/task_recovery_api.dart';
import '../../domain/entities/workflow_definition.dart';
import '../../domain/entities/workflow_task.dart';
import '../../domain/repositories/workflow_task_repository.dart';
import '../cubit/workflow_task_detail_cubit.dart';
import 'request_flow_pages.dart' show RequestDetailPage;
import '../widgets/request_custom_table.dart';
import '../widgets/receipt_confirmation_bar.dart';
import '../widgets/request_link_fields.dart';
import '../widgets/workflow_activity_timeline.dart';
import '../widgets/user_action_execution.dart';
import '../widgets/user_action_reassignment_picker.dart';
import '../../../directives/presentation/directive_pages.dart';
import '../../../secretariats/data/letter_repository.dart';
import '../../../secretariats/presentation/letter_pages.dart';
import '../../../form_builder/form_repository.dart';
import '../../../form_builder/form_runtime/form_fields_view.dart';
import '../../../form_builder/form_runtime/traffic_entry_style.dart';
import '../../../form_builder/form_runtime/traffic_request_details.dart';

class WorkflowTaskDetailPage extends StatelessWidget {
  const WorkflowTaskDetailPage({required this.task, this.recoveryCompany, super.key});
  final String task;
  final String? recoveryCompany;

  @override
  Widget build(BuildContext context) {
    if (recoveryCompany case final String company) {
      return _RecoveryDetail(key: ValueKey((task, company)), task: task, company: company);
    }
    return BlocProvider(
        create: (_) {
          FrappeApiClient? client;
          try { client = context.read<FrappeApiClient>(); } on ProviderNotFoundException { /* isolated repository preview */ }
          return WorkflowTaskDetailCubit(context.read<WorkflowTaskRepository>(), task, actionClient: client)..load();
        },
        child: const _TaskDetailView(),
      );
  }
}

class _RecoveryDetail extends StatefulWidget {
  const _RecoveryDetail({required this.task, required this.company, super.key});
  final String task;
  final String company;

  @override
  State<_RecoveryDetail> createState() => _RecoveryDetailState();
}

class _RecoveryDetailState extends State<_RecoveryDetail> with WidgetsBindingObserver {
  final _reason = TextEditingController();
  Map<String, dynamic>? _data;
  String? _replacement, _replacementName, _error;
  bool _busy = false;
  int _generation = 0;

  TaskRecoveryApi get _api => TaskRecoveryApi(
    context.read<FrappeApiClient>(), widget.company,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_generation == 0) _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reason.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _read() =>
      _api.call('get_task_recovery', {'task': widget.task});

  Future<void> _load({String? notice}) async {
    final generation = ++_generation;
    setState(() {
      _data = null;
      _error = null;
      _replacement = _replacementName = null;
      _reason.clear();
    });
    try {
      final data = await _read();
      if (!mounted || generation != _generation) return;
      setState(() { _data = data; _error = notice; });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() => _error = 'دریافت اطلاعات یا احراز اختیار تعیین تکلیف ممکن نشد.');
    }
  }

  Future<void> _pick() async {
    final generation = _generation;
    var invalidated = false;
    final selected = await showModalBottomSheet<String>(
      context: context, isScrollControlled: true,
      builder: (_) => UserActionReassignmentPicker.recovery(
        loadCandidates: (query, start) async {
          final current = await _read().catchError((Object error) {
            invalidated = true;
            throw error;
          });
          if (!mounted || generation != _generation || current['revision'] != _data?['revision']) {
            invalidated = true;
            throw StateError('وظیفه تغییر کرده است.');
          }
          final candidates = (current['candidates'] as List).whereType<Map>();
          final matches = candidates.where((row) => '${row['name']}'.contains(query)).toList();
          return {
            'reassignment_candidates': [
              for (final row in matches.skip(start).take(25))
                {'user': row['user'], 'label': row['name']},
            ],
            'has_more': matches.length > start + 25,
          };
        },
      ),
    );
    if (!mounted || generation != _generation) return;
    if (invalidated) {
      await _load(notice: 'وضعیت وظیفه تغییر کرده است.');
      return;
    }
    if (selected == null) return;
    final candidates = (_data?['candidates'] as List? ?? const []).whereType<Map>();
    for (final candidate in candidates) {
      if (candidate['user'] != selected) continue;
      setState(() { _replacement = selected; _replacementName = '${candidate['name']}'; });
      break;
    }
  }

  Future<void> _confirm() async {
    final generation = _generation;
    final reason = _reason.text.trim();
    final replacement = _replacement;
    if (_busy || replacement == null || reason.isEmpty) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأیید انتقال'),
        content: Text('از ${_data?['assignee']} به $_replacementName\n$reason\n'
          'وظیفه و سوابق دریافت آن حفظ می‌شوند.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأیید انتقال')),
        ],
      ),
    );
    if (!mounted || generation != _generation || accepted != true || _busy) return;
    setState(() => _busy = true);
    final random = Random.secure();
    final key = List.generate(24, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    try {
      final result = await _api.call('recover_secretariat_task', {
        'task': widget.task, 'assignee': replacement, 'reason': reason,
        'revision': _data?['revision'], 'request_key': key,
      });
      if (result['reassigned'] != true) throw StateError('انتقال تأیید نشد.');
      if (!mounted) return;
      setState(() { _data = null; _reason.clear(); });
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) await _load(notice: 'انتقال تأیید نشد؛ وضعیت تازهٔ وظیفه را بررسی کنید.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      appBar: const AsoudHeader(title: 'جزئیات کار'),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_busy || (data == null && _error == null)) const LinearProgressIndicator(),
        if (_error case final String message)
          ListTile(title: Text(message), trailing: IconButton(
            icon: const Icon(Icons.refresh), tooltip: 'تلاش دوباره', onPressed: _busy ? null : _load,
          )),
        if (data != null) ...[
          Card(color: AsoudColors.surface, child: ListTile(
            title: Text('${data['action_label']}'),
            subtitle: Text('${data['task']}\n${data['secretariat']} · ${data['company']}\n'
              'مسئول فعلی: ${data['assignee']}\nمهلت: ${data['due_on'] ?? '—'}'),
          )),
          Card(color: AsoudColors.surface, child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const ListTile(
                leading: Icon(Icons.people_outline, color: AsoudColors.purple),
                title: Text('تعیین تکلیف مدیریتی'),
                subtitle: Text('انتخاب مجری جایگزین واجد شرایط'),
              ),
              if ((data['candidates'] as List).isEmpty)
                const Text('هیچ مجری جایگزین واجد شرایطی وجود ندارد.')
              else ...[
                OutlinedButton(onPressed: _busy ? null : _pick,
                  child: Text(_replacementName ?? 'انتخاب مجری جایگزین')),
                TextField(controller: _reason, enabled: !_busy, maxLength: 1000, maxLines: 3,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'علت تعیین مجری جدید *')),
                FilledButton(
                  onPressed: _busy || _replacement == null || _reason.text.trim().isEmpty ? null : _confirm,
                  child: const Text('بررسی و تأیید انتقال'),
                ),
              ],
            ]),
          )),
        ],
      ]),
    );
  }
}

class _TaskDetailView extends StatelessWidget {
  const _TaskDetailView();

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<WorkflowTaskDetailCubit, WorkflowTaskDetailState>(
        listenWhen: (old, current) =>
            old.message != current.message && current.message != null,
        listener: (context, state) => ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(state.message!))),
        builder: (context, state) {
          final detail = state.detail;
          if (detail?.activityType == 'Directive' &&
              detail!.referenceName.isNotEmpty) {
            return DirectiveDetailPage(id: detail.referenceName, company: detail.task.company);
          }
          final cubit = context.read<WorkflowTaskDetailCubit>();
          return PopScope(
            canPop: state.status != WorkflowTaskDetailStatus.saving &&
                (!cubit.hasUnsavedChanges || state.status == WorkflowTaskDetailStatus.success),
            onPopInvokedWithResult: (didPop, result) async {
              if (didPop || state.status == WorkflowTaskDetailStatus.saving) return;
              final discard = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
                title: const Text('تغییرات ذخیره نشده است'),
                content: const Text('بدون ذخیره از این اقدام خارج می‌شوید؟'),
                actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('ادامه ویرایش')),
                  TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('خروج بدون ذخیره'))],
              ));
              if (discard == true && context.mounted) {
                cubit.discardChanges();
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (context.mounted) Navigator.pop(context);
                });
              }
            },
            child: Scaffold(
            appBar: AsoudHeader(
              title: detail?.task.title.isNotEmpty == true
                  ? persianWorkflowStageTitle(detail!.task.title)
                  : 'جزئیات کار',
              subtitle: detail?.task.instance,
              subtitleWidget: detail?.task.instance.isNotEmpty == true
                  ? AsoudIdChip(detail!.task.instance)
                  : null,
            ),
            body: detail == null
                ? state.status == WorkflowTaskDetailStatus.failure
                    ? ErrorState(failure: state.failure ?? StateError(state.message ?? 'دریافت اطلاعات ممکن نشد.'),
                        onRetry: context.read<WorkflowTaskDetailCubit>().load)
                    : const Center(child: CircularProgressIndicator())
                : Column(children: [
                    if (state.offline) const AsoudOfflinePreviewBanner(),
                    if (state.offline) const _LocalNotice(),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                        children: [
                          _TaskSummaryCard(rows: _summaryRows(detail)),
                          if (detail.task.canAct && detail.draftSavedOn.isNotEmpty)
                            Text('آخرین ذخیرهٔ پیش‌نویس اقدام: ${formatJalaliDateTimeIso(detail.draftSavedOn)}'),
                          if (!detail.task.canAct)
                            const Text('این وظیفه فقط خواندنی است؛ وضعیت گردش یا مسئول اقدام تغییر کرده است.'),
                          if (detail.allowOriginalAccess && detail.submittedForm.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            const AsoudSectionTitle(title: 'درخواست یا سند ارسال‌شده'),
                            const Text('اطلاعات ثبت اصلی؛ فقط مشاهده',
                                style: TextStyle(color: AsoudColors.muted, fontSize: 11)),
                            if (detail.submittedForm['builtin_key'] == 'traffic_correction') ...[
                              TrafficRequestOverview(data: detail.submittedForm),
                              const SizedBox(height: 12),
                              TrafficRequestFacts(data: detail.submittedForm),
                            ] else if (detail.submittedForm['builtin_key'] == 'salary_advance') ...[
                              SalaryAdvanceOverview(data: detail.submittedForm),
                              const SizedBox(height: 12),
                              SalaryAdvanceFacts(data: detail.submittedForm),
                            ] else if (detail.submittedForm['builtin_key'] == 'employment_certificate') ...[
                              EmploymentCertificateOverview(data: detail.submittedForm),
                              const SizedBox(height: 12),
                              EmploymentCertificateFacts(data: detail.submittedForm),
                            ] else if (detail.submittedForm['builtin_key'] == 'shift_change') ...[
                              ShiftChangeOverview(data: detail.submittedForm),
                              const SizedBox(height: 12),
                              ShiftChangeFacts(data: detail.submittedForm),
                            ] else if (detail.submittedForm['builtin_key'] == 'settlement') ...[
                              SettlementOverview(data: detail.submittedForm),
                              const SizedBox(height: 12),
                              SettlementFacts(data: detail.submittedForm),
                            ] else if (detail.submittedForm['builtin_key'] == 'training') ...[
                              TrainingOverview(data: detail.submittedForm),
                              const SizedBox(height: 12),
                              TrainingFacts(data: detail.submittedForm),
                            ] else if (detail.submittedForm['builtin_key'] == 'equipment') ...[
                              EquipmentOverview(data: detail.submittedForm),
                              const SizedBox(height: 12),
                              EquipmentFacts(data: detail.submittedForm),
                            ] else if (const {'mission', 'overtime'}.contains(detail.submittedForm['builtin_key'])) ...[
                              PeriodOverview(kind: '${detail.submittedForm['builtin_key']}', data: detail.submittedForm),
                              const SizedBox(height: 12),
                              PeriodFacts(kind: '${detail.submittedForm['builtin_key']}', data: detail.submittedForm),
                            ] else FormFieldsView(
                              schema: formMap(detail.submittedForm['schema']),
                              values: formMap(detail.submittedForm['values']),
                              enabled: false, snapshot: true,
                              onChanged: (_) {},
                              repository: FormRepository(context.read<FrappeApiClient>(),
                                  '${detail.submittedForm['company'] ?? ''}')),
                          ],
                          if (detail.allowOriginalAccess && detail.requestName.isNotEmpty &&
                              !(detail.submittedForm['builtin_key'] == 'shift_change' &&
                                formMap(detail.submittedForm['shift_comparison'])['viewer'] == 'colleague'))
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: TextButton.icon(
                                onPressed: () => _openRequest(context, detail),
                                icon: const Icon(Icons.description_outlined),
                                label: const Text('مشاهده درخواست'),
                              ),
                            ),
                          if (_isReceipt(detail)) ...[
                            const SizedBox(height: 16),
                            const AsoudSectionTitle(title: 'مشخصات تحویل'),
                            _PreviousDataCard(section: _receiptSection(detail)),
                          ],
                          if (detail.previousData.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            const AsoudSectionTitle(
                                title: 'اطلاعات ثبت‌شده مراحل قبل'),
                            for (final section in detail.previousData) ...[
                              _PreviousDataCard(section: section),
                              const SizedBox(height: 10),
                            ],
                          ],
                          if (detail.supplementaryForm.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _SupplementaryFormCard(detail: detail),
                          ],
                          if (detail.actionSchema.isNotEmpty) UserActionExecution(detail: detail),
                          if (_advanceApprovalField(detail) case final amount?)
                            _SalaryAdvanceDecisionCard(detail: detail, amountField: amount)
                          else if (detail.actionSchema.isEmpty && detail.fields.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            const AsoudSectionTitle(title: 'اطلاعات این مرحله'),
                            for (final field in detail.fields) ...[
                              _DynamicField(field: field, enabled: detail.task.canAct),
                              const SizedBox(height: 12),
                            ],
                          ],
                          if (_certificateDecision(detail) || _shiftDecision(detail))
                            Container(
                              margin: const EdgeInsets.only(top: 12),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(color: Colors.white,
                                  border: Border.all(color: trafficPanelBorder),
                                  borderRadius: BorderRadius.circular(8)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  AsoudSectionTitle(
                                    title: detail.task.title.trim().isEmpty
                                        ? (_shiftDecision(detail) ? 'رسیدگی تغییر شیفت'
                                            : 'رسیدگی درخواست گواهی اشتغال') : detail.task.title,
                                  ),
                                  _DecisionBar(detail: detail, inlineCertificate: _certificateDecision(detail),
                                      inlineShift: _shiftDecision(detail)),
                                ],
                              ),
                            ),
                          if (!_isReceipt(detail) &&
                              _technicalValues(detail).isNotEmpty) ...[
                            const SizedBox(height: 4),
                            _TechnicalDetailsSection(
                                values: _technicalValues(detail)),
                          ],
                          if (detail.referenceDoctype == 'ASOUD Internal Communication' && detail.referenceName.isNotEmpty)
                            TextButton.icon(icon: const Icon(Icons.mail_outline),
                              label: const Text('مشاهده نامه اصلی'),
                              onPressed: () async {
                                final cubit = context.read<WorkflowTaskDetailCubit>();
                                await Navigator.of(context).push<void>(MaterialPageRoute(
                                  builder: (_) => LetterDetailPage(
                                    repository: LetterRepository(context.read<FrappeApiClient>(), detail.task.company),
                                    name: detail.referenceName)));
                                if (context.mounted) await cubit.load();
                              }),
                          if (detail.task.instance.isNotEmpty)
                            TextButton.icon(icon: const Icon(Icons.history),
                              label: const Text('پیگیری گردش و تاریخچهٔ قدیمی‌تر'),
                              onPressed: () async {
                                final cubit = context.read<WorkflowTaskDetailCubit>();
                                await Navigator.of(context).push<void>(MaterialPageRoute(
                                  builder: (_) => WorkflowInstanceDetailPage(instance: detail.task.instance)));
                                if (context.mounted) await cubit.load();
                              }),
                          if (detail.activities.isNotEmpty ||
                              detail.task.canAct) ...[
                            const SizedBox(height: 16),
                            const AsoudSectionTitle(title: 'تاریخچه اقدامات'),
                            WorkflowActivityTimeline(
                              activities: detail.activities,
                              pending: detail.task.canAct,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ]),
            bottomNavigationBar: detail == null || !detail.task.canAct ||
                detail.actionSchema.isNotEmpty || _advanceApprovalField(detail) != null ||
                _certificateDecision(detail) || _shiftDecision(detail)
                ? null
                : _isReceipt(detail)
                    ? ReceiptConfirmationBar(task: detail.task.id)
                    : _DecisionBar(detail: detail),
          ));
        },
      );
}

bool _isReceipt(WorkflowTaskDetail detail) =>
    detail.activityType == 'ConfirmReceipt';

/// The equipment rows of a receipt task; the delivery date is shown in Jalali.
WorkflowTaskDataSection _receiptSection(WorkflowTaskDetail detail) =>
    WorkflowTaskDataSection(title: 'مشخصات تحویل', values: [
      for (final value in detail.documentValues)
        if ((value.value?.toString().trim() ?? '').isNotEmpty)
          value.key == 'transaction_date'
              ? WorkflowTaskDataValue(
                  key: value.key,
                  label: value.label,
                  value: formatJalaliIso(value.value.toString()))
              : WorkflowTaskDataValue(
                  key: value.key,
                  label: value.label,
                  value: _documentValueDisplay(value)),
    ]);

/// The display value of a document value: an Attach/Attach Image value is
/// shown by its file name, never the raw `/private/files/...` path. Other
/// fieldtypes (and an unknown or missing one) keep the raw value.
dynamic _documentValueDisplay(WorkflowTaskDataValue value) {
  if (value.fieldtype == 'Attach' || value.fieldtype == 'Attach Image') {
    final text = fileNamesLabel(value.value);
    if (text.isNotEmpty) return text;
  }
  return value.value;
}

void _openRequest(BuildContext context, WorkflowTaskDetail detail) {
  final repository = GenericRequestRepository(
      context.read<FrappeApiClient>(), detail.requestCompany);
  Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: RequestDetailPage(
              name: detail.requestName,
              repository: repository,
              // Editability is the server's `can_edit` (requester only, while
              // running and un-acted); the stage's document_access no longer
              // grants edit. Client-side gates stay for a closed task or a
              // task that still needs claiming.
              readOnly: !detail.task.canAct || detail.requiresClaim))));
}

/// The sticky decision bar. Approve is the primary action; Reject and Return
/// are always visible (never hidden behind a menu) and stay disabled until the
/// user writes the reason they require.
bool _certificateDecision(WorkflowTaskDetail detail) =>
    detail.allowOriginalAccess && detail.task.canAct &&
    detail.stageType == 'Approval' && !detail.requiresClaim &&
    detail.actionSchema.isEmpty &&
    detail.submittedForm['builtin_key'] == 'employment_certificate';

bool _shiftDecision(WorkflowTaskDetail detail) {
  final side = formMap(detail.submittedForm['shift_comparison'])['viewer'];
  return detail.allowOriginalAccess && detail.task.canAct &&
      detail.stageType == 'Approval' && !detail.requiresClaim &&
      detail.actionSchema.isEmpty && detail.submittedForm['builtin_key'] == 'shift_change' &&
      const {'reviewer', 'colleague'}.contains(side);
}

WorkflowFormFieldDefinition? _advanceApprovalField(WorkflowTaskDetail detail) {
  if (!detail.allowOriginalAccess || !detail.task.canAct ||
      detail.stageType != 'Approval' || detail.requiresClaim ||
      detail.actionSchema.isNotEmpty ||
      detail.submittedForm['builtin_key'] != 'salary_advance') {
    return null;
  }
  return detail.fields.where((field) =>
    field.key == 'approved_amount' &&
    field.maxFromRequest == 'requested_amount' &&
    const {'Number', 'Currency'}.contains(field.type),
  ).firstOrNull;
}

class _SalaryAdvanceDecisionCard extends StatelessWidget {
  const _SalaryAdvanceDecisionCard({required this.detail, required this.amountField});

  final WorkflowTaskDetail detail;
  final WorkflowFormFieldDefinition amountField;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<WorkflowTaskDetailCubit>();
    final state = context.watch<WorkflowTaskDetailCubit>().state;
    final saved = state.values[amountField.key];
    final requested = detail.requestValues['requested_amount'];
    final currency = detail.submittedForm['currency'];
    final unit = salaryAdvanceCurrencyLabel(currency);
    final reasonKey = amountField.reasonField;
    final existingReason = detail.fields.where((field) => field.key == reasonKey).firstOrNull;
    final reduction = amountField.reasonRequiredIfLessThan == 'requested_amount' &&
        (num.tryParse('${saved ?? ''}') ?? double.infinity) <
            (num.tryParse('${requested ?? ''}') ?? double.negativeInfinity);
    final enabled = state.status != WorkflowTaskDetailStatus.saving;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: Colors.white,
          border: Border.all(color: trafficPanelBorder),
          borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AsoudSectionTitle(
          title: detail.task.title.trim().isEmpty ? 'اقدام مسئول بررسی' : detail.task.title,
        ),
        const SizedBox(height: 8),
        TrafficFieldLabel(
          '${amountField.label}${unit.isEmpty ? '' : ' ($unit)'}${amountField.required ? ' *' : ''}',
          child: TextFormField(
            key: ValueKey(amountField.key),
            initialValue: '${saved ?? ''}',
            enabled: enabled,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: trafficInputDecoration(hint: 'مبلغ را وارد کنید'),
            onChanged: (value) => cubit.setValue(
              amountField.key,
              toLatinDigits(value).replaceAll('٬', '').replaceAll(',', '').replaceAll('٫', '.'),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (requested != null || saved != null)
          Container(
            color: const Color(0xFFE7F1FF),
            padding: const EdgeInsets.all(8),
            child: Text(
              'درخواستی: ${salaryAdvanceAmount(requested, currency)} · '
              'پیشنهاد این مرحله: ${salaryAdvanceAmount(saved, currency)}',
              style: const TextStyle(fontSize: 11),
            ),
          ),
        if (existingReason != null) ...[
          const SizedBox(height: 8),
          TrafficFieldLabel(
            '${existingReason.label}${reduction || existingReason.required ? ' *' : ''}',
            child: TextFormField(
              key: ValueKey(existingReason.key),
              initialValue: '${state.values[existingReason.key] ?? ''}',
              enabled: enabled,
              minLines: 2,
              maxLines: 4,
              decoration: trafficInputDecoration(hint: 'توضیحات تصمیم…', multiline: true),
              onChanged: (value) => cubit.setValue(existingReason.key, value),
            ),
          ),
        ],
        for (final field in detail.fields)
          if (field.key != amountField.key && field.key != existingReason?.key)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _DynamicField(field: field, enabled: enabled),
            ),
        const SizedBox(height: 8),
        _DecisionBar(detail: detail, inlineAdvance: true),
      ]),
    );
  }
}

class _DecisionBar extends StatefulWidget {
  const _DecisionBar({
    required this.detail, this.inlineAdvance = false, this.inlineCertificate = false,
    this.inlineShift = false,
  });
  final WorkflowTaskDetail detail;
  final bool inlineAdvance;
  final bool inlineCertificate;
  final bool inlineShift;
  bool get inline => inlineAdvance || inlineCertificate || inlineShift;
  bool get inlineComment => inlineCertificate || inlineShift;

  @override
  State<_DecisionBar> createState() => _DecisionBarState();
}

class _DecisionBarState extends State<_DecisionBar> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  bool get _hasReason => _reason.text.trim().isNotEmpty;

  Future<void> _decide(String action) async {
    // Approve is irreversible and needs no reason, so it asks for an explicit
    // confirmation before it is sent; reject and return already require a
    // written reason.
    if (action == 'Approve' || action == 'Complete') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('تأیید اقدام'),
          content: const Text(
              'با لمس «تأیید» تصمیم شما برای این مرحله ثبت می‌شود و قابل بازگشت نیست. ادامه می‌دهید؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('تأیید و ثبت'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    final trimmed = _reason.text.trim();
    final comment = trimmed.isEmpty ? null : trimmed;
    final done = await context
        .read<WorkflowTaskDetailCubit>()
        .submit(action, comment: comment);
    if (done && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final saving = context.select((WorkflowTaskDetailCubit cubit) =>
        cubit.state.status == WorkflowTaskDetailStatus.saving);
    final detail = widget.detail;
    final approveAction =
        detail.stageType == 'Approval' ? 'Approve' : 'Complete';
    final approveLabel = detail.stageType == 'Approval'
        ? 'تأیید'
        : detail.activityType == 'Review'
            ? 'تأیید بررسی'
            : 'ثبت';

    final buttons = <Widget>[
      FilledButton(
        onPressed: saving || (detail.commentRequired && !_hasReason)
            ? null
            : () => _decide(approveAction),
        child: Text(widget.inline ? 'ثبت تصمیم' : approveLabel),
      ),
      if (detail.allowReject)
        OutlinedButton(
          style: asoudRejectButtonStyle(),
          onPressed: saving || !_hasReason ? null : () => _decide('Reject'),
          child: const Text('رد'),
        ),
      if (detail.allowReturn)
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: AsoudColors.warning,
              foregroundColor: Colors.white),
          onPressed: saving || !_hasReason ? null : () => _decide('Return'),
          child: const Text('بازگشت'),
        ),
    ];

    if (widget.inline) {
      buttons.add(OutlinedButton(
        onPressed: saving ? null : () => Navigator.maybePop(context),
        child: const Text('انصراف'),
      ));
    }

    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (!widget.inlineAdvance || widget.inlineShift || detail.allowReject ||
            detail.allowReturn || detail.commentRequired) TextField(
          controller: _reason,
          enabled: !saving,
          minLines: widget.inlineComment ? 2 : 1,
          maxLines: 3,
          onChanged: (_) => setState(() {}),
          decoration: widget.inlineComment
              ? trafficInputDecoration(hint: 'توضیحات تصمیم…', multiline: true).copyWith(
                  labelText: detail.commentRequired ? 'توضیحات *' : 'توضیحات (اختیاری)',
                  helperText: detail.allowReject || detail.allowReturn
                      ? 'برای رد یا بازگشت، نوشتن دلیل الزامی است.' : null,
                )
              : const InputDecoration(
            isDense: true,
            hintText: 'دلیل / توضیح',
            helperText: 'برای رد یا بازگشت، نوشتن دلیل الزامی است.',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, constraints) {
          final sized = [
            for (final button in buttons) SizedBox(height: 56, child: button),
          ];
          if (constraints.maxWidth < 360 && (!widget.inline || sized.length > 2)) {
            return Column(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < sized.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                sized[i],
              ],
            ]);
          }
          return Row(children: [
            for (var i = 0; i < sized.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: sized[i]),
            ],
          ]);
        }),
        const SizedBox(height: 4),
        TextButton(
          onPressed:
              saving ? null : context.read<WorkflowTaskDetailCubit>().saveDraft,
          child: const Text('ذخیره پیش‌نویس'),
        ),
      ]),
    );
  }
}

class _SummaryRow {
  const _SummaryRow(this.label, this.value);
  final String label, value;
}

const _priorityLabels = {
  'Low': 'کم',
  'Normal': 'عادی',
  'High': 'زیاد',
  'Urgent': 'فوری',
};

String _formatChoiceLabel(String option) => switch (option.trim()) {
      'Daily' => 'روزانه',
      'Hourly' => 'ساعتی',
      'Normal' => 'عادی',
      'High' => 'زیاد',
      'Low' => 'کم',
      'Urgent' => 'فوری',
      _ => option,
    };

String _taskStatusLabel(String status) => switch (status) {
      'Open' => 'در انتظار اقدام',
      'Completed' => 'انجام‌شده',
      'Rejected' => 'ردشده',
      'Cancelled' => 'لغوشده',
      _ => status,
    };

String _textValue(dynamic value) {
  final text = _displayValue(value).trim();
  return text == '—' ? '' : text;
}

String? _lookupValue(WorkflowTaskDetail detail, List<String> keys) {
  for (final key in keys) {
    for (final section in detail.previousData) {
      for (final value in section.values) {
        if (value.key == key) {
          final text = _textValue(value.value);
          if (text.isNotEmpty) return text;
        }
      }
    }
  }
  for (final key in keys) {
    for (final value in detail.documentValues) {
      if (value.key == key) {
        final text = _textValue(value.value);
        if (text.isNotEmpty) return text;
      }
    }
  }
  return null;
}

/// The at-most-five summary rows shown at the top of the page. Identifiers,
/// JSON payloads and hashes are deliberately left out.
List<_SummaryRow> _summaryRows(WorkflowTaskDetail detail) {
  final rows = <_SummaryRow>[];
  void add(String label, String? value) {
    final text = value?.trim() ?? '';
    if (text.isNotEmpty) rows.add(_SummaryRow(label, text));
  }

  add(
      'نوع درخواست',
      _lookupValue(detail,
          const ['request_type', 'request_type_title', 'workflow_definition']));
  add(
      'درخواست‌کننده',
      _lookupValue(detail, const [
        'requester',
        'requester_name',
        'owner',
        'started_by',
        'initiator_name',
      ]));
  add(
      'موضوع',
      _lookupValue(detail, const ['subject', 'request_title', 'title']) ??
          (detail.task.title.isEmpty ? null : detail.task.title));
  final assigned = detail.task.assignedOn;
  add('تاریخ', assigned == null ? null : formatDateTimeJalali(assigned));
  final priority = _lookupValue(detail, const ['priority']);
  add(
      'اولویت / وضعیت',
      [
        if (priority != null) _priorityLabels[priority] ?? priority,
        persianWorkflowTaskOutcome(detail.task.action).isNotEmpty
            ? persianWorkflowTaskOutcome(detail.task.action)
            : _taskStatusLabel(detail.task.status),
      ].where((value) => value.isNotEmpty).join(' • '));
  return rows.take(5).toList(growable: false);
}

/// Everything the user should not have to read first: the referenced
/// document, its identifiers, JSON payloads and hashes.
List<WorkflowTaskDataValue> _technicalValues(WorkflowTaskDetail detail) => [
      if (detail.referenceName.isNotEmpty)
        WorkflowTaskDataValue(
          key: 'reference',
          label: 'سند مرتبط',
          value:
              '${persianDoctypeLabel(detail.referenceDoctype)} • ${detail.referenceName}',
        ),
      if (detail.task.id.isNotEmpty)
        WorkflowTaskDataValue(
            key: 'task_id', label: 'شناسه کار', value: detail.task.id),
      if (detail.task.instance.isNotEmpty)
        WorkflowTaskDataValue(
            key: 'instance',
            label: 'شناسه درخواست',
            value: detail.task.instance),
      for (final value in detail.documentValues)
        if ((value.value?.toString().trim() ?? '').isNotEmpty) value,
    ];

class _TaskSummaryCard extends StatelessWidget {
  const _TaskSummaryCard({required this.rows});
  final List<_SummaryRow> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AsoudColors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 96,
              child: Text(rows[i].label,
                  style:
                      const TextStyle(fontSize: 12, color: AsoudColors.muted)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                rows[i].value,
                textAlign: TextAlign.end,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}

/// The approval stage's supplementary form (contract C6): a real ASOUD Form
/// rendered with the shared runtime, kept apart from the approve/reject
/// decision. Read-only once the task is finished.
class _SupplementaryFormCard extends StatelessWidget {
  const _SupplementaryFormCard({required this.detail});
  final WorkflowTaskDetail detail;

  @override
  Widget build(BuildContext context) {
    final supplementary = detail.supplementaryForm;
    final title = '${supplementary['title'] ?? ''}'.trim();
    final schema = formMap(supplementary['schema']);
    final formName = supplementary['form']?.toString() ?? '';
    final open = detail.task.canAct;
    final values = context.select(
        (WorkflowTaskDetailCubit cubit) => cubit.state.supplementaryValues);
    final repository =
        FormRepository(context.read<FrappeApiClient>(), detail.requestCompany);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AsoudColors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title.isEmpty ? 'فرم تکمیلی' : title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text('اطلاعات تکمیلی؛ جدا از تصمیم تأیید یا رد ثبت می‌شود.',
            style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
        const SizedBox(height: 12),
        FormFieldsView(
          schema: schema,
          values: values,
          enabled: open,
          snapshot: !open,
          onChanged: open
              ? (next) => context
                  .read<WorkflowTaskDetailCubit>()
                  .setSupplementaryValues(next)
              : (_) {},
          repository: repository,
          formName: formName,
        ),
      ]),
    );
  }
}

class _TechnicalDetailsSection extends StatelessWidget {
  const _TechnicalDetailsSection({required this.values});
  final List<WorkflowTaskDataValue> values;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: AsoudColors.border),
            borderRadius: BorderRadius.circular(14),
          ),
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: const PageStorageKey<String>('technical-details'),
              initiallyExpanded: false,
              tilePadding: const EdgeInsets.symmetric(horizontal: 14),
              childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              leading: const Icon(Icons.data_object_rounded,
                  size: 22, color: AsoudColors.muted),
              title: const Text('جزئیات فنی',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: const Text('شناسه‌ها، کدها و مقادیر خام سرور',
                  style: TextStyle(fontSize: 10, color: AsoudColors.muted)),
              children: [
                for (final value in values) _TechnicalRow(value: value),
              ],
            ),
          ),
        ),
      );
}

class _TechnicalRow extends StatelessWidget {
  const _TechnicalRow({required this.value});
  final WorkflowTaskDataValue value;

  @override
  Widget build(BuildContext context) {
    final text = _rawValue(_documentValueDisplay(value));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(persianDocumentFieldLabel(value.label),
                style: const TextStyle(fontSize: 10, color: AsoudColors.muted)),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              text,
              textAlign: TextAlign.end,
              textDirection:
                  RegExp(r'^[A-Za-z0-9_\-{}\[\]:".,/@ ]+$').hasMatch(text)
                      ? TextDirection.ltr
                      : null,
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviousDataCard extends StatelessWidget {
  const _PreviousDataCard({required this.section});
  final WorkflowTaskDataSection section;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AsoudColors.border),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(persianWorkflowStageTitle(section.title),
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
          const Divider(height: 18),
          for (final item in section.values)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                    child: Text(persianDocumentFieldLabel(item.label),
                        style: const TextStyle(
                            fontSize: 10, color: AsoudColors.muted))),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(_displayValue(item.value),
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                            fontSize: 10, fontWeight: FontWeight.w800))),
              ]),
            ),
        ]),
      );
}

/// Raw server values for the technical section: identifiers, hashes and JSON
/// payloads are shown verbatim, never re-formatted or converted to Persian
/// digits, but known status/priority/frequency labels are translated.
String _rawValue(dynamic value) {
  if (value == null || value == '') return '—';
  if (value is DateTime) return formatDateTimeJalali(value);
  final str = value.toString().trim();
  if (str == 'Normal') return 'عادی';
  if (str == 'High') return 'زیاد';
  if (str == 'Low') return 'کم';
  if (str == 'Urgent') return 'فوری';
  if (str == 'Daily') return 'روزانه';
  if (str == 'Hourly') return 'ساعتی';
  return value.toString();
}

String _displayValue(dynamic value) {
  if (value == null || value == '') return '—';
  if (value == true) return 'بله';
  if (value == false) return 'خیر';
  if (value is DateTime) {
    return formatDateTimeJalali(value);
  }
  if (value is num) {
    return formatNumber(value);
  }
  if (isDurationMap(value)) {
    return formatPersianDuration(value);
  }
  if (value is Map) {
    final parts = value.entries
        .map((e) =>
            '${persianDocumentFieldLabel(e.key.toString())}: ${_displayValue(e.value)}')
        .join('، ');
    return parts.isEmpty ? '—' : parts;
  }
  if (value is List) {
    final parts = value.map((e) => _displayValue(e)).join('، ');
    return parts.isEmpty ? '—' : parts;
  }
  final str = value.toString().trim();
  if (str == 'Normal') return 'عادی';
  if (str == 'High') return 'زیاد';
  if (str == 'Low') return 'کم';
  if (str == 'Urgent') return 'فوری';
  if (str == 'Daily') return 'روزانه';
  if (str == 'Hourly') return 'ساعتی';
  if (RegExp(r'^\d{4}[-/]\d{2}[-/]\d{2}').hasMatch(str)) {
    final formatted = formatDateTimeJalali(str);
    if (formatted.isNotEmpty) return formatted;
  }
  if (RegExp(r'^[+-]?\d+(?:\.\d+)?$').hasMatch(str)) {
    return formatNumber(str, thousands: false);
  }
  return toPersianDigits(str);
}

class _DynamicField extends StatelessWidget {
  const _DynamicField({required this.field, required this.enabled});
  final WorkflowFormFieldDefinition field;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<WorkflowTaskDetailCubit>();
    final value = context.select(
        (WorkflowTaskDetailCubit cubit) => cubit.state.values[field.key]);
    final label = '${field.label}${field.required ? ' *' : ''}';
    if (field.type == 'Table') {
      final rows = (value as List?)
              ?.whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList() ??
          const <Map<String, dynamic>>[];
      return RequestCustomTable(
          key: ValueKey(field.key),
          field: field,
          enabled: enabled,
          initialValue: rows,
          attachments: [
            for (final row in rows)
              for (final column in field.columns)
                if (column.type == 'Attachment' && row[column.key] is String)
                  row[column.key] as String,
          ],
          uploadAttachment: () async {
            final file = await openFile(acceptedTypeGroups: const [
              XTypeGroup(
                  label: 'اسناد مجاز',
                  extensions: ['pdf', 'png', 'jpg', 'jpeg', 'xlsx', 'docx']),
            ]);
            if (file == null || !context.mounted) return null;
            final bytes = await file.readAsBytes();
            if (!context.mounted || cubit.isClosed) return null;
            return cubit.uploadTableAttachment(file.name, bytes);
          },
          onChanged: (rows) => cubit.setValue(field.key, rows));
    }
    if (field.type == 'Checkbox') {
      return RequestBooleanField(
          label: label,
          initialValue: value is bool ? value : null,
          required: field.required,
          enabled: enabled,
          onChanged: (next) => cubit.setValue(field.key, next));
    }
    if (field.type == 'Date') {
      return AsoudFormDateValue(
          key: ValueKey(field.key),
          value: value?.toString() ?? '',
          label: label,
          enabled: enabled,
          required: field.required,
          onChanged: (next) => cubit.setValue(field.key, next));
    }
    if (field.type == 'Multi Choice') {
      return RequestMultiChoiceField(
          key: ValueKey(field.key),
          label: label,
          options: field.options,
          required: field.required,
          enabled: enabled,
          initialValue: (value as List?)?.cast<String>(),
          onChanged: (next) => cubit.setValue(field.key, next));
    }
    if (field.type == 'Choice') {
      return DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: field.options.contains(value) ? value?.toString() : null,
        decoration: InputDecoration(labelText: label),
        disabledHint: Text(_formatChoiceLabel(value?.toString() ?? '')),
        items: field.options
            .map((option) => DropdownMenuItem(
                value: option,
                child: Text(_formatChoiceLabel(option),
                    overflow: TextOverflow.ellipsis)))
            .toList(growable: false),
        onChanged: enabled ? (next) => cubit.setValue(field.key, next) : null,
      );
    }
    if (field.type == 'Attachment') {
      return OutlinedButton.icon(
        onPressed: enabled
            ? () async {
                final file = await openFile(
                  acceptedTypeGroups: const [
                    XTypeGroup(
                      label: 'اسناد مجاز',
                      extensions: ['pdf', 'png', 'jpg', 'jpeg', 'xlsx', 'docx'],
                    ),
                  ],
                );
                if (file != null && context.mounted) {
                  await cubit.setAttachment(
                      field.key, file.name, await file.readAsBytes());
                }
              }
            : null,
        icon: const Icon(Icons.attach_file_rounded),
        label: Text(value == null
            ? label
            : 'فایل انتخاب شد: ${value.toString().split('/').last}'),
      );
    }
    if (value is Map && !isDurationMap(value)) {
      return InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final entry in value.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Text(
                      '${persianDocumentFieldLabel(entry.key.toString())}: ',
                      style: const TextStyle(
                          fontSize: 11, color: AsoudColors.muted),
                    ),
                    Expanded(
                      child: Text(
                        _displayValue(entry.value),
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }
    if (value is List &&
        field.type != 'Table' &&
        field.type != 'Multi Choice') {
      return InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final item in value)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  _displayValue(item),
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
          ],
        ),
      );
    }
    final initialText = isDurationMap(value)
        ? formatPersianDuration(value)
        : _displayValue(value);
    return TextFormField(
      enabled: enabled,
      initialValue: initialText == '—' ? '' : initialText,
      minLines: field.type == 'Long Text' ? 3 : 1,
      maxLines: field.type == 'Long Text' ? 5 : 1,
      keyboardType: {'Number', 'Currency'}.contains(field.type)
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(labelText: label),
      onChanged: (next) => cubit.setValue(field.key, next),
    );
  }
}

class _LocalNotice extends StatelessWidget {
  const _LocalNotice();
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(16, 6, 16, 4),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AsoudColors.warning.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'این اطلاعات فقط داخل گوشی ذخیره شده و هنوز در ASOUD ERP همگام نشده است.',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
      );
}
