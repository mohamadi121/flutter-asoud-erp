import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/network/frappe_client.dart';
import '../../../core/offline/offline_failure.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/utils/persian_format.dart' show formatNumber;
import '../../../core/widgets/asoud_ui.dart';
import '../../workflows/data/generic_request_repository.dart';
import '../../workflows/data/repositories/frappe_workflow_task_repository.dart';
import '../../workflows/domain/entities/request_models.dart';
import '../../workflows/domain/entities/workflow_task.dart';
import '../../workflows/presentation/pages/workflow_task_detail_page.dart';
import '../../workflows/presentation/pages/workflow_instance_detail_page.dart';
import '../../workflows/presentation/request_screen_registry.dart';
import '../../workflows/presentation/widgets/request_attachments.dart'
    show requestAttachmentOrigins, saveRequestFile;
import '../../workflows/presentation/widgets/request_certificate_card.dart';
import '../../workflows/presentation/widgets/request_detail_scaffold.dart'
    show RequestPrintPage, RequestCancelDialog;
import '../../workflows/presentation/widgets/request_status.dart';
import '../../workflows/presentation/widgets/workflow_activity_timeline.dart';
import '../form_repository.dart';
import 'form_fields_view.dart';
import 'rules_engine.dart';
import 'schema_migration.dart';
import 'traffic_entry_style.dart';

class TrafficRequestDetailsPage extends StatefulWidget {
  const TrafficRequestDetailsPage({
    required this.repository,
    required this.entry,
    this.instanceHint,
    this.initialData,
    this.salaryAdvance = false,
    this.employmentCertificate = false,
    this.shiftChange = false,
    this.settlement = false,
    this.training = false,
    this.equipment = false,
    this.periodKind,
    this.genericTitle,
    super.key,
  });

  final FormRepository repository;
  final String entry;
  final String? instanceHint;
  final FormMap? initialData;
  final bool salaryAdvance;
  final bool employmentCertificate;
  final bool shiftChange;
  final bool settlement;
  final bool training;
  final bool equipment;
  final String? periodKind;
  final String? genericTitle;

  @override
  State<TrafficRequestDetailsPage> createState() =>
      _TrafficRequestDetailsPageState();
}

class _TrafficRequestDetailsPageState extends State<TrafficRequestDetailsPage> {
  late Future<FormMap> _data = _load();
  int _tab = 0;
  bool _acting = false;

  Future<void> _correct(String task) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      await Navigator.push<Object?>(context, MaterialPageRoute(
        builder: (_) => WorkflowTaskDetailPage(task: task),
      ));
      if (mounted) _reload();
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _edit(String name) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      final repo = GenericRequestRepository(widget.repository.client, widget.repository.company);
      final current = await repo.detail(name);
      final types = await repo.options();
      final type = types.where((row) => row['name'] == current['workflow_definition']).firstOrNull;
      if (!mounted) return;
      if (current['can_edit'] != true || type == null) {
        throw StateError('ویرایش این درخواست در وضعیت فعلی ممکن نیست.');
      }
      final saved = await RequestScreenRegistry.openForm(context, repo, type, existing: current);
      if (saved == true && mounted) _reload();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(offlineFailureMessage(error))));
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _cancel(String name) async {
    if (_acting) return;
    setState(() => _acting = true);
    final repo = GenericRequestRepository(widget.repository.client, widget.repository.company);
    try {
      final reason = await showDialog<String>(context: context,
          builder: (_) => const RequestCancelDialog());
      if (reason == null || !mounted) return;
      await repo.cancel(name, reason: reason);
      if (mounted) _reload();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(offlineFailureMessage(e))));
    } finally {
      repo.dispose();
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<FormMap> _load() async => formMap(
      await widget.repository.call('get_entry', {'name': widget.entry}));

  void _reload() => setState(() => _data = _load());

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF5F8FC),
          appBar: AsoudHeader(
            title: widget.genericTitle ?? (widget.periodKind == 'mission'
                ? 'جزئیات درخواست مأموریت'
                : widget.periodKind == 'overtime' ? 'جزئیات درخواست اضافه‌کار'
                : widget.equipment
                ? 'جزئیات درخواست تجهیزات'
                : widget.training
                ? 'جزئیات درخواست آموزش'
                : widget.settlement
                ? 'جزئیات تسویه‌حساب'
                : widget.shiftChange
                ? 'جزئیات درخواست تغییر شیفت'
                : widget.employmentCertificate
                    ? 'جزئیات درخواست گواهی اشتغال'
                    : widget.salaryAdvance
                        ? 'جزئیات درخواست مساعده'
                        : 'جزئیات درخواست اصلاح تردد'),
            subtitle: widget.genericTitle == null ? 'منابع انسانی · ثبت‌های من' : 'ثبت‌های من',
            action: IconButton(
              tooltip: 'بازخوانی جزئیات',
              onPressed: _reload,
              icon: const Icon(Icons.refresh),
            ),
          ),
          body: FutureBuilder<FormMap>(
            future: _data,
            initialData: widget.initialData,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                    child: TextButton(
                  onPressed: _reload,
                  child: Text(
                      '${offlineFailureMessage(snapshot.error!)} — تلاش دوباره'),
                ));
              }
              final data = snapshot.data;
              if (data == null) {
                return const Center(child: CircularProgressIndicator());
              }
              final correction = snapshot.connectionState == ConnectionState.done
                  ? '${data['correction_task'] ?? ''}' : '';
              final reference = '${data['reference_name'] ?? ''}';
              final canCancel = snapshot.connectionState == ConnectionState.done &&
                  data['can_cancel'] == true && reference.isNotEmpty;
              final canEdit = snapshot.connectionState == ConnectionState.done &&
                  data['can_edit'] == true && reference.isNotEmpty && correction.isEmpty;
              return Column(children: [
                Expanded(child: _TrafficTracking(
                key: ObjectKey(data),
                data: data,
                client: widget.repository.client,
                instanceHint: widget.instanceHint,
                salaryAdvance: widget.salaryAdvance,
                employmentCertificate: widget.employmentCertificate,
                shiftChange: widget.shiftChange,
                settlement: widget.settlement,
                training: widget.training,
                equipment: widget.equipment,
                periodKind: widget.periodKind,
                company: widget.repository.company,
                genericRepository: widget.genericTitle != null ? widget.repository : null,
                tab: _tab,
                onTab: (tab) => setState(() => _tab = tab),
              )),
              if (correction.isNotEmpty || canCancel || canEdit)
                SafeArea(top: false, child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    if (correction.isNotEmpty)
                      Expanded(child: FilledButton(
                        onPressed: _acting ? null : () => _correct(correction),
                        child: const Text('اصلاح و ارسال مجدد'),
                      )),
                    if (canEdit)
                      Expanded(child: FilledButton(
                        onPressed: _acting ? null : () => _edit(reference),
                        child: const Text('ویرایش درخواست'),
                      )),
                    if ((correction.isNotEmpty || canEdit) && canCancel) const SizedBox(width: 8),
                    if (canCancel)
                      Expanded(child: OutlinedButton(
                        onPressed: _acting ? null : () => _cancel(reference),
                        child: const Text('انصراف درخواست'),
                      )),
                  ]),
                )),
              ]);
            },
          ),
        ),
      );
}

class _TrafficTracking extends StatefulWidget {
  const _TrafficTracking({
    required this.data,
    required this.client,
    required this.tab,
    required this.onTab,
    this.instanceHint,
    required this.salaryAdvance,
    required this.employmentCertificate,
    required this.shiftChange,
    required this.settlement,
    required this.training,
    required this.equipment,
    required this.periodKind,
    required this.company,
    this.genericRepository,
    super.key,
  });

  final FormMap data;
  final FrappeApiClient client;
  final String? instanceHint;
  final bool salaryAdvance;
  final bool employmentCertificate;
  final bool shiftChange;
  final bool settlement;
  final bool training;
  final bool equipment;
  final String? periodKind;
  final String company;
  final FormRepository? genericRepository;
  final int tab;
  final ValueChanged<int> onTab;

  @override
  State<_TrafficTracking> createState() => _TrafficTrackingState();
}

class _TrafficTrackingState extends State<_TrafficTracking> {
  GenericRequestRepository? _certificateRepository;
  GenericRequestRepository get _certificates => _certificateRepository ??=
      GenericRequestRepository(widget.client, widget.company);
  bool _openingCertificate = false;

  @override
  void dispose() {
    _certificateRepository?.dispose();
    super.dispose();
  }

  Future<void> _openCertificate(String requestName) async {
    if (_openingCertificate) return;
    setState(() => _openingCertificate = true);
    try {
      final file = await _certificates.certificate(requestName);
      if (!mounted) return;
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => RequestPrintPage(
          title: 'گواهی اشتغال',
          headerTitle: 'پیش‌نمایش گواهی',
          document: () async => file.bytes,
        ),
      ));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(offlineFailureMessage(error))),
        );
      }
    } finally {
      if (mounted) setState(() => _openingCertificate = false);
    }
  }

  Widget? _issuedCertificate() {
    final certificate = RequestCertificate.fromMap(widget.data['certificate']);
    final name = '${widget.data['reference_name'] ?? ''}';
    if (certificate == null || name.isEmpty) return null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      RequestCertificateCard(
        certificate: certificate,
        requestName: name,
        repository: _certificates,
        saver: saveRequestFile,
      ),
      OutlinedButton.icon(
        onPressed: _openingCertificate ? null : () => _openCertificate(name),
        icon: const Icon(Icons.picture_as_pdf_outlined),
        label: Text(_openingCertificate ? 'در حال دریافت…' : 'پیش‌نمایش گواهی'),
      ),
    ]);
  }

  String get _instance {
    if (widget.data['workflow_tracking_unavailable'] == true) return '';
    return '${widget.data['workflow_instance'] ?? widget.instanceHint ?? ''}';
  }

  late final Future<WorkflowInstanceDetail?> _tracking = _read();

  Future<WorkflowInstanceDetail?> _read() async {
    final client = widget.client;
    if (client is! FrappeClient || _instance.isEmpty) return null;
    return FrappeWorkflowTaskRepository(client).getInstance(_instance);
  }

  Future<void> _downloadAttachment(String name, String entryName) async {
    try {
      final file = formMap(await widget.client.callAsoudMethod(
        'asoud_erp.api.v1.workflow_request.get_attachment', data: {
          'name': name, if (entryName.isNotEmpty) 'entry_name': entryName,
        }));
      await saveRequestFile('${file['filename']}', base64Decode(file['content_base64'] as String));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('دریافت فایل ممکن نشد. ${offlineFailureMessage(error)}')));
      }
    }
  }

  Widget _attachments() {
    final list = widget.data['request_attachments'];
    return _TrafficPanel(children: [
      const _TrafficHeading('پیوست‌ها', Icons.attach_file, Color(0xFFE5F5F7)),
      if (list is! List || widget.data['attachments_incomplete'] == true)
        const _TrafficNote('اطلاعات بعضی پیوست‌ها در دسترس نیست.')
      else if (list.isEmpty)
        const _TrafficNote('بدون پیوست'),
      for (final item in formMaps(list))
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${item['filename']}'),
          subtitle: Text([
            if ('${item['type'] ?? ''}'.isNotEmpty) '${item['type']}',
            requestAttachmentOrigins(item['sources']),
            if ('${item['download_name'] ?? ''}'.isEmpty) 'دانلود در دسترس نیست',
          ].join(' · ')),
          trailing: '${item['download_name'] ?? ''}'.isEmpty ? null : IconButton(
            tooltip: 'دریافت فایل', icon: const Icon(Icons.download_outlined),
            onPressed: () => _downloadAttachment('${item['download_name']}', '${item['download_entry'] ?? ''}'),
          ),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<WorkflowInstanceDetail?>(
        future: _tracking,
        builder: (context, snapshot) {
          final tracking = snapshot.data;
          final summary = tracking?.summary;
          final (status, color) = workspaceStatus(widget.data) ?? (summary == null
              ? ('ثبت شده', AsoudColors.primary)
              : summary.status == 'Running'
                  ? (
                      widget.shiftChange &&
                              widget.data['shift_colleague_pending'] == true
                          ? 'در انتظار اقدام همکار'
                          : 'در حال بررسی',
                      AsoudColors.primary
                    )
                  : requestStatus({
                      'status': summary.status,
                      'end_outcome': summary.endOutcome,
                    }));
          final String trackingNotice;
          if (snapshot.connectionState == ConnectionState.waiting &&
              _instance.isNotEmpty) {
            trackingNotice = 'در حال دریافت وضعیت گردش‌کار…';
          } else if (snapshot.hasError ||
              widget.data['workflow_tracking_unavailable'] == true ||
              (_instance.isNotEmpty && summary == null)) {
            trackingNotice = 'اطلاعات گردش‌کار در دسترس نیست.';
          } else if (summary == null) {
            trackingNotice = widget.data['tracking_state'] == 'recorded_only'
                ? 'این درخواست در حالت «فقط ثبت» ذخیره شده است.'
                : 'اطلاعات گردش‌کار در دسترس نیست.';
          } else {
            final stage = '${widget.data['stage_title'] ?? summary.currentStageTitle}';
            final execution = '${widget.data['execution_label'] ?? ''}';
            trackingNotice = execution.isNotEmpty ? execution
                : stage.isEmpty ? status : 'مرحلهٔ فعلی: $stage';
          }
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (widget.data.containsKey('display_number'))
                _TrafficPanel(children: [
                  _TrafficHeading('${widget.data['subject'] ?? ''}', Icons.assignment_outlined, const Color(0xFFE7F1FF)),
                  _TrafficRow('متقاضی', _applicantText(widget.data)),
                  _TrafficRow('ماژول', '${widget.data['module_label'] ?? ''}'),
                  _TrafficRow('شماره پیگیری', requestTrackingNumber(widget.data).isEmpty
                      ? 'تخصیص نیافته' : toPersianDigits(requestTrackingNumber(widget.data))),
                  _TrafficRow('تاریخ ثبت', formatJalaliIso('${widget.data['creation'] ?? ''}'.split(' ').first)),
                  _TrafficRow('وضعیت', status),
                  _TrafficNote(trackingNotice),
                  if ('${widget.data['return_reason'] ?? ''}'.trim().isNotEmpty)
                    _TrafficRow('علت بازگشت', '${widget.data['return_reason']}'),
                  if ('${widget.data['rejection_reason'] ?? ''}'.trim().isNotEmpty)
                    _TrafficRow('علت رد', '${widget.data['rejection_reason']}'),
                ]),
              if (widget.genericRepository != null)
                _TrafficPanel(children: [
                  _TrafficHeading('${widget.data['subject'] ?? 'درخواست'}',
                      Icons.description_outlined, AsoudColors.border),
                  _TrafficNote(summary == null ? trackingNotice : status),
                ])
              else if (widget.periodKind != null)
                PeriodOverview(kind: widget.periodKind!, data: widget.data, applicantView: true,
                    status: summary?.status == 'Running' ? trackingNotice : status)
              else if (widget.equipment)
                EquipmentOverview(data: widget.data, applicantView: true,
                    status: summary?.status == 'Running' ? trackingNotice : status)
              else if (widget.training)
                TrainingOverview(data: widget.data, applicantView: true,
                    status: summary?.status == 'Running' ? trackingNotice : status)
              else if (widget.settlement) ...[
                SettlementOverview(
                  data: widget.data,
                  viewer: 'کارمند',
                  status: status,
                ),
                const SizedBox(height: 8),
                SettlementUnitProgress(data: widget.data),
              ] else if (widget.shiftChange)
                ShiftChangeOverview(
                  data: widget.data,
                  status: status,
                  statusColor: color,
                )
              else if (widget.employmentCertificate)
                EmploymentCertificateOverview(
                  data: widget.data,
                  status: status,
                  statusColor: color,
                )
              else if (widget.salaryAdvance)
                SalaryAdvanceOverview(
                  data: widget.data,
                  status: status,
                  statusColor: color,
                )
              else
                TrafficRequestOverview(
                    data: widget.data, status: status, statusColor: color),
              const SizedBox(height: 8),
              _TrafficPanel(children: [
                AsoudSegmentedControl<int>(
                  value: widget.tab,
                  options: const [
                    AsoudSegmentedOption(value: 0, label: 'جزئیات'),
                    AsoudSegmentedOption(value: 1, label: 'گردش کار'),
                    AsoudSegmentedOption(value: 2, label: 'سوابق'),
                  ],
                  onChanged: widget.onTab,
                ),
                const SizedBox(height: 10),
                if (widget.tab == 0)
                  if (widget.genericRepository case final repository?)
                    FormFieldsView(schema: formMap(widget.data['schema']),
                        values: formMap(widget.data['values']), repository: repository,
                        enabled: false, snapshot: true, onChanged: (_) {})
                  else if (widget.periodKind != null)
                    PeriodFacts(kind: widget.periodKind!, data: widget.data)
                  else if (widget.equipment)
                    EquipmentFacts(data: widget.data)
                  else if (widget.training)
                    TrainingFacts(data: widget.data)
                  else if (widget.settlement)
                    SettlementFacts(data: widget.data)
                  else if (widget.shiftChange)
                    ShiftChangeFacts(data: widget.data)
                  else if (widget.employmentCertificate)
                    EmploymentCertificateFacts(
                        data: widget.data, issued: _issuedCertificate())
                  else if (widget.salaryAdvance)
                    SalaryAdvanceFacts(data: widget.data)
                  else
                    TrafficRequestFacts(data: widget.data)
                else if (widget.tab == 1) ...[
                  _TrafficNote(trackingNotice),
                  for (final name in (widget.data['stage_assignees'] as List? ?? const []))
                    _TrafficRow('مسئول مرحله', '$name'),
                ]
                else if (tracking == null || tracking.activities.isEmpty)
                  _TrafficNote(tracking == null
                      ? trackingNotice
                      : 'سابقه‌ای برای نمایش ثبت نشده است.')
                else
                  WorkflowActivityTimeline(activities: tracking.activities),
                if (widget.tab == 2 && tracking != null && _instance.isNotEmpty)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.history),
                    label: const Text('مشاهدهٔ سوابق کامل گردش‌کار'),
                    onPressed: () => Navigator.push<void>(context, MaterialPageRoute(
                      builder: (_) => WorkflowInstanceDetailPage(instance: _instance))),
                  ),
              ]),
              if (widget.tab == 0 && widget.data.containsKey('request_attachments')) ...[
                const SizedBox(height: 8),
                _attachments(),
              ],
              const SizedBox(height: 8),
              _TrafficPanel(children: [
                _TrafficHeading(widget.settlement || widget.training || widget.equipment || widget.periodKind != null
                    ? 'پیگیری درخواست من' : 'وضعیت رسیدگی', Icons.fact_check_outlined,
                    Color(0xFFE9F7EF)),
                const SizedBox(height: 8),
                _TrafficNote(trackingNotice),
              ]),
            ],
          );
        },
      );
}

String _applicantText(FormMap data) {
  final value = '${data['applicant_name'] ?? ''}'.trim();
  return value.isEmpty ? 'اطلاعات متقاضی در دسترس نیست' : value;
}

String _overviewNumber(FormMap data) =>
    data.containsKey('display_number') ? '' : requestTrackingNumber(data);

class _TrafficData {
  _TrafficData(this.data)
      : values = formMap(data['values']),
        schema = formMap(data['schema']);
  final FormMap data, values, schema;

  String value(String key) => '${values[key] ?? ''}'.trim();

  String choice(String key) {
    final f =
        schemaFields(schema).where((field) => field['key'] == key).firstOrNull;
    final option = f == null
        ? null
        : choiceOptions(f)
            .where((option) => option['id'] == choiceOptionId(f, values[key]))
            .firstOrNull;
    return '${option?['label'] ?? ''}';
  }

  bool get isExit =>
      value('recorded_event') == 'check_out' ||
      value('correction_type') == 'missing_check_out';
  String get currentTime =>
      value(isExit ? 'current_out_time' : 'current_in_time');
  String get proposedKey {
    if (value('correction_type') == 'correct_recorded_time') {
      return isExit ? 'proposed_correct_out_time' : 'proposed_correct_in_time';
    }
    return isExit ? 'proposed_check_out_time' : 'proposed_check_in_time';
  }

  String get proposed {
    final time = value(proposedKey);
    if (time.isEmpty) return '';
    return values['${proposedKey}__next_day'] == true
        ? '$time (روز بعد)'
        : time;
  }
}

/// Shared read-only snapshot. Parent pages are responsible for fetching only
/// the data the current viewer is allowed to see.
class TrafficRequestOverview extends StatelessWidget {
  const TrafficRequestOverview({
    required this.data,
    this.status,
    this.statusColor = AsoudColors.primary,
    super.key,
  });

  final FormMap data;
  final String? status;
  final Color statusColor;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final date = fields.value('attendance_date');
    final number = _overviewNumber(data);
    return _TrafficPanel(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _TrafficHeading(
              'درخواست اصلاح تردد', Icons.more_time, Color(0xFFF1EAFB)),
          if (number.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text('شماره ثبت: ${toPersianDigits(number)}',
                  style:
                      const TextStyle(fontSize: 11, color: AsoudColors.muted)),
            ),
        ])),
        if (status != null) ...[
          const SizedBox(width: 8),
          Flexible(
              child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
                color: statusColor.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(6)),
            child: Text(status!,
                style: TextStyle(fontSize: 11, color: statusColor)),
          )),
        ],
      ]),
      const Divider(),
      if (!data.containsKey('display_number')) _TrafficRow('متقاضی', _applicantText(data)),
      _TrafficRow('نوع اصلاح', fields.choice('correction_type')),
      _TrafficRow('تاریخ تردد', date.isEmpty ? '' : formatJalaliIso(date)),
      if (fields.value('attendance_record').isNotEmpty)
        _TrafficRow(
            'رکورد انتخاب‌شده',
            [
              fields.choice('recorded_event'),
              fields.currentTime,
            ].where((part) => part.isNotEmpty).join(' · ')),
      if (fields.proposed.isNotEmpty || fields.currentTime.isNotEmpty)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(
              color: const Color(0xFFE7F1FF),
              borderRadius: BorderRadius.circular(6)),
          child: Column(children: [
            _TrafficRow('ساعت ثبت‌شده', fields.currentTime),
            _TrafficRow('ساعت پیشنهادی', fields.proposed, highlight: true),
          ]),
        ),
    ]);
  }
}

class TrafficRequestFacts extends StatelessWidget {
  const TrafficRequestFacts({required this.data, super.key});

  final FormMap data;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final files = fields.values['attachments'];
    final fileCount = files is List
        ? files.where((file) => !isEmptyValue(file)).length
        : isEmptyValue(files)
            ? 0
            : 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _TrafficHeading(
          'علت درخواست', Icons.notes_rounded, Color(0xFFFFEFDA)),
      const SizedBox(height: 8),
      _TrafficNote(fields.value('correction_reason').isEmpty
          ? 'دلیلی برای نمایش در دسترس نیست.'
          : fields.value('correction_reason')),
      if (fields.value('other_correction_description').isNotEmpty)
        _TrafficRow(
            'شرح نوع اصلاح', fields.value('other_correction_description')),
      const Divider(height: 24),
      const _TrafficHeading('پیوست‌ها', Icons.attach_file, Color(0xFFE5F5F7)),
      const SizedBox(height: 8),
      _TrafficNote(
        !schemaFields(fields.schema)
                .any((field) => field['key'] == 'attachments')
            ? 'اطلاعات پیوست در این نما در دسترس نیست.'
            : fileCount == 0
                ? 'پیوستی ثبت نشده است.'
                : '${toPersianDigits('$fileCount')} پیوست ثبت شده است.',
      ),
      const Divider(height: 24),
      const _TrafficHeading(
          'اطلاعات رکورد تردد', Icons.storage_outlined, Color(0xFFE9F7EF)),
      const SizedBox(height: 8),
      _TrafficNote(fields.currentTime.isNotEmpty
          ? 'ساعت ثبت‌شده از اطلاعات ذخیره‌شده همراه درخواست نمایش داده می‌شود.'
          : 'ساعت ثبت‌شدهٔ رکورد تردد در این ثبت در دسترس نیست.'),
    ]);
  }
}

String salaryAdvanceAmount(Object? value, Object? currency) {
  if (isEmptyValue(value)) return '';
  final formatted = formatNumber(value);
  final unit = salaryAdvanceCurrencyLabel(currency);
  return unit.isEmpty ? formatted : '$formatted $unit';
}

class SalaryAdvanceOverview extends StatelessWidget {
  const SalaryAdvanceOverview({
    required this.data,
    this.status,
    this.statusColor = AsoudColors.primary,
    super.key,
  });

  final FormMap data;
  final String? status;
  final Color statusColor;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final number = _overviewNumber(data);
    String money(Object? value) => salaryAdvanceAmount(value, data['currency']);
    return _TrafficPanel(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _TrafficHeading(
              'درخواست مساعده', Icons.payments_outlined, Color(0xFFE6F4ED)),
          if (number.isNotEmpty)
            Text('شماره ثبت: ${toPersianDigits(number)}',
                style: const TextStyle(fontSize: 11, color: AsoudColors.muted)),
        ])),
        if (status != null) ...[
          const SizedBox(width: 8),
          Flexible(
              child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
                color: statusColor.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(6)),
            child: Text(status!,
                style: TextStyle(fontSize: 11, color: statusColor)),
          )),
        ],
      ]),
      const Divider(),
      if (!data.containsKey('display_number')) _TrafficRow('متقاضی', _applicantText(data)),
      _TrafficRow('مبلغ درخواستی', money(fields.values['requested_amount'])),
      _TrafficRow('مبلغ تأییدشدهٔ مرحله', money(data['stage_approved_amount'])),
      const _TrafficRow('مبلغ مصوب نهایی', 'در این نما در دسترس نیست'),
      const _TrafficRow('مبلغ پرداخت‌شده', 'در این نما در دسترس نیست'),
    ]);
  }
}

class SalaryAdvanceFacts extends StatelessWidget {
  const SalaryAdvanceFacts({required this.data, super.key});

  final FormMap data;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final files = fields.values['attachments'];
    final count = files is List
        ? files.where((file) => !isEmptyValue(file)).length
        : isEmptyValue(files)
            ? 0
            : 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _TrafficHeading(
          'مشخصات درخواست', Icons.notes_rounded, Color(0xFFFFEFDA)),
      const SizedBox(height: 8),
      _TrafficRow('دلیل درخواست', fields.choice('advance_reason')),
      if (fields.value('reason_detail').isNotEmpty)
        _TrafficRow('شرح دلیل درخواست', fields.value('reason_detail')),
      _TrafficRow('روش تسویه پیشنهادی', fields.choice('repayment_method')),
      _TrafficRow('اقساط پیشنهادی', fields.choice('installment_count')),
      if (fields.value('additional_notes').isNotEmpty) ...[
        const SizedBox(height: 6),
        const _TrafficHeading(
            'توضیحات تکمیلی', Icons.notes_outlined, Color(0xFFE7F1FF)),
        _TrafficNote(fields.value('additional_notes')),
      ],
      const Divider(height: 24),
      const _TrafficHeading('پیوست‌ها', Icons.attach_file, Color(0xFFE5F5F7)),
      const SizedBox(height: 8),
      _TrafficNote(
        !schemaFields(fields.schema)
                .any((field) => field['key'] == 'attachments')
            ? 'اطلاعات پیوست در این نما در دسترس نیست.'
            : count == 0
                ? 'پیوستی ثبت نشده است.'
                : '${toPersianDigits('$count')} پیوست ثبت شده است.',
      ),
    ]);
  }
}

class EmploymentCertificateOverview extends StatelessWidget {
  const EmploymentCertificateOverview({
    required this.data,
    this.status,
    this.statusColor = AsoudColors.primary,
    super.key,
  });

  final FormMap data;
  final String? status;
  final Color statusColor;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final number = _overviewNumber(data);
    return _TrafficPanel(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _TrafficHeading(
              'درخواست گواهی اشتغال', Icons.badge_outlined, Color(0xFFF1EAFB)),
          if (number.isNotEmpty)
            Text('شماره درخواست: ${toPersianDigits(number)}',
                style: const TextStyle(fontSize: 11, color: AsoudColors.muted)),
        ])),
        if (status != null) ...[
          const SizedBox(width: 8),
          Flexible(
              child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
                color: statusColor.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(6)),
            child: Text(status!,
                style: TextStyle(fontSize: 11, color: statusColor)),
          )),
        ],
      ]),
      const Divider(),
      if (!data.containsKey('display_number')) _TrafficRow('متقاضی', _applicantText(data)),
      _TrafficRow('مرجع دریافت‌کننده', fields.value('recipient')),
      _TrafficRow('هدف درخواست', fields.choice('purpose')),
      _TrafficRow('زبان گواهی', fields.choice('certificate_language')),
      _TrafficRow('درج حقوق و مزایا', fields.choice('include_compensation')),
      _TrafficRow('روش دریافت', fields.choice('delivery_method')),
    ]);
  }
}

class EmploymentCertificateFacts extends StatelessWidget {
  const EmploymentCertificateFacts(
      {required this.data, this.issued, super.key});

  final FormMap data;
  final Widget? issued;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final notes = fields.value('additional_notes');
    final purpose = fields.value('purpose_details');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _TrafficHeading(
          'اطلاعات درخواست', Icons.notes_rounded, Color(0xFFFFEFDA)),
      const SizedBox(height: 8),
      _TrafficNote([
        if (purpose.isNotEmpty) purpose,
        if (notes.isNotEmpty) notes,
        if (purpose.isEmpty &&
            notes.isEmpty &&
            fields.value('recipient').isNotEmpty)
          'گواهی اشتغال برای ارائه به «${fields.value('recipient')}» درخواست شده است.',
        if (purpose.isEmpty &&
            notes.isEmpty &&
            fields.value('recipient').isEmpty)
          'توضیح تکمیلی در این نما در دسترس نیست.',
      ].join('\n')),
      const Divider(height: 24),
      const _TrafficHeading(
          'سند گواهی', Icons.description_outlined, Color(0xFFE5F5F7)),
      const SizedBox(height: 8),
      issued ??
          const _TrafficNote('هنوز گواهی صادرشده‌ای برای نمایش در دسترس نیست.'),
    ]);
  }
}

class PeriodOverview extends StatelessWidget {
  const PeriodOverview({required this.kind, required this.data,
    this.applicantView = false, this.status, super.key});

  final String kind;
  final FormMap data;
  final bool applicantView;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final mission = kind == 'mission';
    final number = _overviewNumber(data);
    String date(String key) =>
        fields.value(key).isEmpty ? '' : formatJalaliIso(fields.value(key));
    final timeEnd = fields.value('end_time');
    final role = applicantView ? 'کارمند'
        : data['period_viewer'] == 'manager' ? 'مدیر' : 'رسیدگی‌کننده';
    return _TrafficPanel(children: [
      Align(alignment: AlignmentDirectional.centerStart,
          child: Chip(label: Text(role), visualDensity: VisualDensity.compact)),
      _TrafficHeading(mission ? 'درخواست مأموریت' : 'درخواست اضافه‌کار',
          mission ? Icons.work_outline : Icons.schedule, const Color(0xFFF1EAFB)),
      if (number.isNotEmpty)
        Text('شماره درخواست: ${toPersianDigits(number)}',
            style: const TextStyle(fontSize: 11, color: AsoudColors.muted)),
      if (status != null) ...[
        const SizedBox(height: 8),
        _TrafficNote(status!),
      ],
      const Divider(),
      if (!data.containsKey('display_number')) _TrafficRow('متقاضی', _applicantText(data)),
      if (mission) ...[
        _TrafficRow('مقصد مأموریت', fields.value('destination')),
        _TrafficRow('تاریخ شروع', date('from_date')),
        _TrafficRow('تاریخ پایان', date('to_date')),
        if (fields.values['half_day'] == true) _TrafficRow('تاریخ نیم‌روز', date('half_day_date')),
      ] else ...[
        _TrafficRow('تاریخ اضافه‌کار', date('work_date')),
        _TrafficRow('ساعت شروع', toPersianDigits(fields.value('start_time'))),
        _TrafficRow('ساعت پایان', timeEnd.isEmpty ? '' : '${toPersianDigits(timeEnd)}'
            '${fields.values['end_time__next_day'] == true ? ' (روز بعد)' : ''}'),
      ],
    ]);
  }
}

class PeriodFacts extends StatelessWidget {
  const PeriodFacts({required this.kind, required this.data, super.key});
  final String kind;
  final FormMap data;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final mission = kind == 'mission';
    final files = fields.values['attachments'];
    final count = files is List
        ? files.where((item) => !isEmptyValue(item)).length
        : isEmptyValue(files) ? 0 : 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _TrafficHeading(mission ? 'هدف مأموریت' : 'شرح کار', Icons.notes_rounded, const Color(0xFFFFEFDA)),
      const SizedBox(height: 8),
      _TrafficNote(fields.value('purpose').isEmpty ? 'توضیح در دسترس نیست.' : fields.value('purpose')),
      if (mission && fields.value('shift').isNotEmpty) _TrafficRow('شیفت مرتبط', fields.value('shift')),
      if (fields.value('notes').isNotEmpty) _TrafficRow('توضیحات تکمیلی', fields.value('notes')),
      const Divider(height: 24),
      const _TrafficHeading('پیوست‌ها', Icons.attach_file, Color(0xFFE5F5F7)),
      const SizedBox(height: 8),
      _TrafficNote(count > 0 ? '${toPersianDigits('$count')} پیوست ثبت شده است.' :
          'پیوستی برای نمایش در دسترس نیست.'),
      const Divider(height: 24),
      _TrafficHeading(mission ? 'نتیجهٔ ثبت حضور' : 'نتیجهٔ رسیدگی به کارکرد',
          Icons.fact_check_outlined, const Color(0xFFE5F5EF)),
      const SizedBox(height: 8),
      _TrafficNote(switch (data['period_result']) {
        'draft' => 'سند حضور پیش‌نویس است و قطعی نشده است.',
        'submitted' => 'سند حضور مرتبط ثبت قطعی شده است.',
        'needs_review' => 'درخواست نیازمند رسیدگی منابع انسانی است.',
        'failed' => 'ثبت نتیجه کامل نشده است.',
        'voided' => 'نتیجهٔ ثبت‌شده ابطال شده است.',
        _ => 'نتیجهٔ اجرایی قابل نمایش نیست.',
      }),
      if (!mission) const _TrafficNote('ثبت یا تأیید درخواست به معنی محاسبه یا پرداخت اضافه‌کار نیست.'),
    ]);
  }
}

class _EquipmentData {
  _EquipmentData(FormMap data)
      : fields = _TrafficData(data), movement = formMap(data['equipment_movement']);
  final _TrafficData fields;
  final FormMap movement;

  bool get returning => fields.value('equipment_request_type') == 'return_equipment';
  String get operation => returning ? 'عودت' : 'تحویل';
  List<FormMap> get rows => formMaps(fields.values[
      returning ? 'returnable_equipment' : 'requested_equipment']);
  List<FormMap> get verified => formMaps(movement['rows']);
  String get actionStatus => switch (movement['state']) {
    'submitted' => 'سند قطعی مرتبط ثبت شده است.',
    'draft' => 'سند جابه‌جایی پیش‌نویس است؛ عملیات قطعی نیست.',
    _ => 'عملیات قطعی برای نمایش در دسترس نیست.',
  };
}

class EquipmentOverview extends StatelessWidget {
  const EquipmentOverview({
    required this.data, this.applicantView = false, this.status, super.key,
  });
  final FormMap data;
  final bool applicantView;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final equipment = _EquipmentData(data);
    final number = _overviewNumber(data);
    final role = applicantView ? 'کارمند' : switch (data['equipment_viewer']) {
      'manager' => 'مدیر',
      'inventory' => 'انبار / اموال',
      _ => 'رسیدگی‌کننده',
    };
    final total = equipment.rows.fold(0, (n, row) => n + formNumber(row['quantity']).toInt());
    final moved = equipment.verified.fold(0, (n, row) => n + formNumber(row['quantity']).toInt());
    return _TrafficPanel(children: [
      Align(alignment: AlignmentDirectional.centerStart,
          child: Chip(label: Text(role), visualDensity: VisualDensity.compact)),
      _TrafficHeading(equipment.returning ? 'درخواست عودت تجهیزات' : 'درخواست دریافت تجهیزات',
          Icons.inventory_2_outlined, const Color(0xFFF1EAFB)),
      if (number.isNotEmpty)
        Text('شماره درخواست: ${toPersianDigits(number)}',
            style: const TextStyle(fontSize: 11, color: AsoudColors.muted)),
      if (status != null) ...[
        const SizedBox(height: 8),
        _TrafficNote(status!),
      ],
      const SizedBox(height: 8),
      _equipmentCounts(requested: toPersianDigits('$total'), approved: '—',
          moved: equipment.verified.isEmpty ? '—' : toPersianDigits('$moved'),
          operation: equipment.operation),
      const SizedBox(height: 8),
      _TrafficNote(equipment.actionStatus),
    ]);
  }
}

Widget _equipmentCounts({
  required String requested, required String approved, required String moved,
  required String operation,
}) => Row(children: [
  for (final (label, value, color) in [
    ('درخواستی', requested, trafficPanelMuted),
    ('تأیید تعداد', approved, trafficPanelMuted),
    ('$operation قطعی', moved, const Color(0xFFE5F5EF)),
  ])
    Expanded(child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 3),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5)),
      child: Column(children: [
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10)),
      ]),
    )),
]);

class EquipmentFacts extends StatelessWidget {
  const EquipmentFacts({required this.data, super.key});
  final FormMap data;

  @override
  Widget build(BuildContext context) {
    final equipment = _EquipmentData(data);
    final fields = equipment.fields;
    final date = fields.value(equipment.returning ? 'suggested_return_date' : 'needed_date');
    final verified = {for (final row in equipment.verified) row['index']: row['quantity']};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _TrafficHeading('ردیف‌های تجهیزات', Icons.table_rows_outlined, Color(0xFFFFEFDA)),
      const SizedBox(height: 8),
      if (equipment.rows.isEmpty) const _TrafficNote('ردیفی برای نمایش در دسترس نیست.'),
      for (final (index, row) in equipment.rows.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: trafficPanelMuted, borderRadius: BorderRadius.circular(6)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${toPersianDigits('${index + 1}')}. ${row[equipment.returning ? 'equipment_reference' : 'item'] ?? '—'}'),
              _equipmentCounts(requested: toPersianDigits('${row['quantity'] ?? '—'}'),
                  approved: '—', moved: toPersianDigits('${verified[index] ?? '—'}'),
                  operation: equipment.operation),
            ]),
          ),
        ),
      const _TrafficNote('خط تیره یعنی مقدار قابل تأیید ثبت نشده یا به این ردیف قابل انتساب نیست. '
          'تأیید گردش‌کار به معنی تغییر موجودی یا رفع مسئولیت اموال نیست.'),
      if (date.isNotEmpty) _TrafficRow('تاریخ پیشنهادی', formatJalaliIso(date)),
      if (!equipment.returning) _TrafficRow('دلیل درخواست', fields.choice('receive_reason')),
      if (fields.value('general_notes').isNotEmpty)
        _TrafficRow('توضیحات تکمیلی', fields.value('general_notes')),
    ]);
  }
}

class TrainingOverview extends StatelessWidget {
  const TrainingOverview({
    required this.data, this.applicantView = false, this.status, super.key,
  });

  final FormMap data;
  final bool applicantView;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final outcome = formMap(data['training_outcome']);
    final number = _overviewNumber(data);
    final role = applicantView ? 'کارمند' : switch (data['training_viewer']) {
      'manager' => 'مدیر',
      'training' => 'مسئول آموزش',
      _ => 'رسیدگی‌کننده',
    };
    final isExisting = fields.value('request_type') == 'existing_course';
    final course = fields.value('course_title').isNotEmpty
        ? fields.value('course_title') : '${outcome['course_name'] ?? ''}';
    final amount = fields.value('estimated_cost');
    final cost = fields.value('cost_status') == 'known_cost' && amount.isNotEmpty
        ? salaryAdvanceAmount(amount, data['currency']) : fields.choice('cost_status');
    return _TrafficPanel(children: [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Chip(label: Text(role), visualDensity: VisualDensity.compact),
      ),
      const _TrafficHeading('درخواست آموزش کارکنان',
          Icons.school_outlined, Color(0xFFF1EAFB)),
      if (number.isNotEmpty)
        Text('شماره درخواست: ${toPersianDigits(number)}',
            style: const TextStyle(fontSize: 11, color: AsoudColors.muted)),
      if (status != null) ...[
        const SizedBox(height: 8),
        _TrafficNote(status!),
      ],
      const Divider(),
      if (!data.containsKey('display_number')) _TrafficRow('متقاضی', _applicantText(data)),
      _TrafficRow('نوع درخواست', fields.choice('request_type')),
      _TrafficRow('عنوان آموزش', isExisting ? course : fields.value('proposed_training_title')),
      _TrafficRow('هزینهٔ برآوردی', cost),
    ]);
  }
}

class TrainingFacts extends StatelessWidget {
  const TrainingFacts({required this.data, super.key});

  final FormMap data;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final outcome = formMap(data['training_outcome']);
    final start = fields.value('proposed_start_date');
    final end = fields.value('proposed_end_date');
    final proposedRange = [
      if (start.isNotEmpty) formatJalaliIso(start),
      if (end.isNotEmpty) formatJalaliIso(end),
    ].join(' تا ');
    final isExisting = fields.value('request_type') == 'existing_course';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _TrafficHeading('اطلاعات آموزش',
          Icons.menu_book_outlined, Color(0xFFE8F2FF)),
      _TrafficRow('هدف آموزش', fields.choice('training_goal')),
      if (fields.value('training_goal_details').isNotEmpty)
        _TrafficRow('شرح هدف', fields.value('training_goal_details')),
      _TrafficRow('شیوهٔ پیشنهادی', fields.choice('delivery_method')),
      _TrafficRow('بازهٔ زمانی', isExisting ? 'طبق برنامهٔ دوره' : proposedRange),
      if (isExisting && fields.value('course_trainer').isNotEmpty)
        _TrafficRow('مدرس', fields.value('course_trainer')),
      if (!isExisting && fields.value('proposed_provider').isNotEmpty)
        _TrafficRow('برگزارکنندهٔ پیشنهادی', fields.value('proposed_provider')),
      if (fields.value('additional_notes').isNotEmpty)
        _TrafficRow('توضیحات تکمیلی', fields.value('additional_notes')),
      const Divider(height: 24),
      const _TrafficHeading('بررسی هزینه و بودجه',
          Icons.wallet_outlined, Color(0xFFFFEFDA)),
      const _TrafficRow('وضعیت بودجه', 'نتیجهٔ ثبت‌شده‌ای برای نمایش در دسترس نیست.'),
      const Divider(height: 24),
      const _TrafficHeading('ثبت‌نام و نتیجهٔ آموزش',
          Icons.fact_check_outlined, Color(0xFFE5F5EF)),
      _TrafficRow('وضعیت ثبت‌نام', switch (outcome['registration']) {
        'listed' => 'در فهرست دورهٔ پیش‌نویس ثبت شده',
        'enrolled' => 'در فهرست دورهٔ ثبت‌شده قرار دارد',
        'needs_review' => 'نیازمند رسیدگی منابع انسانی',
        _ => 'ثبت‌نامی برای این درخواست گزارش نشده است.',
      }),
      _TrafficRow('نتیجهٔ آموزش', outcome['result_recorded'] == true
          ? 'نتیجهٔ آموزش ثبت شده است.' : 'نتیجه‌ای برای نمایش در دسترس نیست.'),
    ]);
  }
}

class SettlementOverview extends StatelessWidget {
  const SettlementOverview({
    required this.data, this.viewer, this.status, super.key,
  });

  final FormMap data;
  final String? viewer, status;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final number = _overviewNumber(data);
    final date = fields.value('proposed_end_date');
    final role = viewer ?? switch (data['settlement_viewer']) {
      'hr' => 'منابع انسانی',
      'unit' => 'واحد بررسی‌کننده',
      _ => 'رسیدگی‌کننده',
    };
    return _TrafficPanel(children: [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Chip(label: Text(role), visualDensity: VisualDensity.compact),
      ),
      const _TrafficHeading('درخواست تسویه‌حساب پرسنل',
          Icons.description_outlined, Color(0xFFF1EAFB)),
      if (number.isNotEmpty)
        Text('شماره درخواست: ${toPersianDigits(number)}',
            style: const TextStyle(fontSize: 11, color: AsoudColors.muted)),
      if (status != null) ...[
        const SizedBox(height: 8),
        _TrafficNote(status!),
      ],
      const Divider(),
      if (!data.containsKey('display_number')) _TrafficRow('پرسنل', _applicantText(data)),
      _TrafficRow('علت درخواست', fields.choice('settlement_reason')),
      _TrafficRow('تاریخ پیشنهادی', date.isEmpty ? '' : formatJalaliIso(date)),
      _TrafficRow('اظهار اولیهٔ اموال', fields.choice('property_declaration')),
      if ('${data['settlement_unit'] ?? ''}'.isNotEmpty)
        _TrafficRow('واحد این وظیفه', '${data['settlement_unit']}'),
    ]);
  }
}

class SettlementUnitProgress extends StatelessWidget {
  const SettlementUnitProgress({required this.data, super.key});

  final FormMap data;

  @override
  Widget build(BuildContext context) {
    final units = formMaps(data['settlement_units']);
    final reviewed = units.where((u) =>
        u['status'] == 'Completed' || u['status'] == 'Rejected').length;
    return _TrafficPanel(children: [
      const _TrafficHeading('وضعیت استعلام واحدها',
          Icons.fact_check_outlined, Color(0xFFE5F5F7)),
      const SizedBox(height: 8),
      if (units.isEmpty)
        const _TrafficNote('استعلام ثبت‌شده‌ای برای نمایش در دسترس نیست.')
      else ...[
        Text('${toPersianDigits('$reviewed')} از ${toPersianDigits('${units.length}')} واحد ثبت‌شده بررسی شده‌اند.',
            style: const TextStyle(fontSize: 11, color: AsoudColors.muted)),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: reviewed / units.length),
        for (final unit in units)
          _TrafficRow('${unit['name']}', switch (unit['status']) {
            'Completed' => 'رسیدگی ثبت شده',
            'Rejected' => 'رد شده',
            _ => 'در انتظار بررسی',
          }),
      ],
    ]);
  }
}

class SettlementFacts extends StatelessWidget {
  const SettlementFacts({required this.data, super.key});

  final FormMap data;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final statement = '${data['settlement_statement'] ?? ''}';
    final canShowStatement = !data.containsKey('settlement_viewer') ||
        data['settlement_viewer'] == 'hr';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _TrafficHeading('مشخصات درخواست',
          Icons.notes_rounded, Color(0xFFFFEFDA)),
      const SizedBox(height: 8),
      const _TrafficNote('ثبت این درخواست به معنی خاتمهٔ قطعی همکاری، تحویل اموال یا تسویهٔ مالی نیست.'),
      if (fields.value('reason_description').isNotEmpty)
        _TrafficRow('شرح علت', fields.value('reason_description')),
      if (fields.value('additional_notes').isNotEmpty)
        _TrafficRow('توضیحات تکمیلی', fields.value('additional_notes')),
      if (canShowStatement) ...[
        const Divider(height: 24),
        const _TrafficHeading('سند نهایی تسویه‌حساب',
            Icons.description_outlined, Color(0xFFE5F5F7)),
        const SizedBox(height: 8),
        _TrafficNote(statement.isEmpty
            ? 'سند نهایی برای این درخواست در دسترس نیست.'
            : 'شماره سند ثبت‌شده: ${toPersianDigits(statement)}'),
      ],
    ]);
  }
}

class ShiftChangeOverview extends StatelessWidget {
  const ShiftChangeOverview({
    required this.data,
    this.status,
    this.statusColor = AsoudColors.primary,
    super.key,
  });

  final FormMap data;
  final String? status;
  final Color statusColor;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final comparison = formMap(data['shift_comparison']);
    final single = fields.value('duration_mode') == 'single_day';
    String date(String key) {
      final raw = fields.value(key);
      return raw.isEmpty ? '' : formatJalaliIso(raw);
    }

    final dates = single
        ? date('change_date')
        : [date('start_date'), date('end_date')]
            .where((text) => text.isNotEmpty)
            .join(' تا ');
    final number = _overviewNumber(data);
    final viewer = switch (comparison['viewer']) {
      'applicant' => 'متقاضی',
      'colleague' => 'همکار طرف جابه‌جایی',
      'reviewer' => 'مسئول رسیدگی',
      _ => '',
    };
    return _TrafficPanel(children: [
      Row(children: [
        const Expanded(
            child: _TrafficHeading(
          'درخواست تغییر شیفت',
          Icons.calendar_month_outlined,
          Color(0xFFF1EAFB),
        )),
        if (viewer.isNotEmpty)
          Flexible(
              child: Text(viewer,
                  style:
                      const TextStyle(fontSize: 11, color: AsoudColors.muted))),
      ]),
      if (number.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Text('شماره درخواست: ${toPersianDigits(number)}',
              style: const TextStyle(fontSize: 11, color: AsoudColors.muted)),
        ),
      if (status != null)
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
              color: statusColor.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(6)),
          child: Text(status!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: statusColor)),
        ),
      _TrafficRow('متقاضی',
          '${comparison['applicant_name'] ?? data['applicant_name'] ?? ''}'),
      _TrafficRow('نوع درخواست', fields.choice('change_type')),
      _TrafficRow(
          'بازه درخواست',
          [fields.choice('duration_mode'), dates]
              .where((text) => text.isNotEmpty)
              .join(' · ')),
      if (fields.value('change_type') == 'swap_with_colleague')
        _TrafficRow(
            'همکار طرف جابه‌جایی', '${comparison['colleague_name'] ?? ''}'),
    ]);
  }
}

class ShiftChangeFacts extends StatelessWidget {
  const ShiftChangeFacts({required this.data, super.key});

  final FormMap data;

  @override
  Widget build(BuildContext context) {
    final fields = _TrafficData(data);
    final comparison = formMap(data['shift_comparison']);
    final swap = fields.value('change_type') == 'swap_with_colleague';
    final peerView = comparison['viewer'] == 'colleague';

    Widget comparisonPanel(
        String current, String proposed, String prefix, Color color) {
      final actual = formMaps(comparison['${prefix}_current']);
      final suggested = formMaps(comparison['${prefix}_proposed'] ??
          (prefix == 'applicant' ? fields.values['requested_shifts'] : null));
      return Container(
        padding: const EdgeInsets.all(8),
        margin: const EdgeInsets.only(bottom: 6),
        decoration:
            BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _ShiftPlanRows(label: current, rows: actual),
          const SizedBox(height: 4),
          _ShiftPlanRows(label: proposed, rows: suggested),
        ]),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _TrafficHeading('مقایسه برنامه شیفت', Icons.calendar_month_outlined,
          Color(0xFFE7F1FF)),
      const SizedBox(height: 8),
      comparisonPanel('برنامه فعلی متقاضی', 'برنامه پیشنهادی متقاضی',
          'applicant', trafficPanelMuted),
      if (swap)
        comparisonPanel('برنامه فعلی همکار', 'برنامه پیشنهادی همکار',
            'colleague', const Color(0xFFF1EAFB)),
      const Text(
          'برنامهٔ فعلی از اطلاعات مجاز دفتر خوانده می‌شود و ممکن است پس از ثبت درخواست تغییر کرده باشد.',
          style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
      if (!peerView) ...[
        const Divider(height: 24),
        const _TrafficHeading(
            'دلیل درخواست', Icons.notes_rounded, Color(0xFFFFEFDA)),
        _TrafficRow('علت', fields.choice('reason')),
        for (final key in ['reason_description', 'additional_notes'])
          if (fields.value(key).isNotEmpty) _TrafficNote(fields.value(key)),
      ],
      const Divider(height: 24),
      const _TrafficHeading('وضعیت اعمال در برنامه', Icons.fact_check_outlined,
          Color(0xFFE5F5F7)),
      const SizedBox(height: 8),
      _TrafficNote(data['shift_draft_created'] == true
          ? 'پیش‌نویس درخواست شیفت ایجاد شده است؛ این به معنی اعمال تغییر در برنامه نیست.'
          : 'اعمال تغییر در برنامهٔ شیفت در این نما تأیید نشده است.'),
    ]);
  }
}

class _ShiftPlanRows extends StatelessWidget {
  const _ShiftPlanRows({required this.label, required this.rows});

  final String label;
  final List<FormMap> rows;

  @override
  Widget build(BuildContext context) {
    String description(FormMap row) {
      final date = '${row['date'] ?? ''}';
      final from = shiftClockLabel(row['start_time']);
      final to = shiftClockLabel(row['end_time']);
      return [
        if (rows.length > 1 && date.isNotEmpty) formatJalaliIso(date),
        '${row['shift_type'] ?? row['source_label'] ?? 'بدون شیفت'}',
        if (from.isNotEmpty && to.isNotEmpty) '$from تا $to',
      ].join(' · ');
    }

    return _TrafficRow(label,
        rows.isEmpty ? 'در دسترس نیست' : rows.map(description).join('\n'));
  }
}

class _TrafficPanel extends StatelessWidget {
  const _TrafficPanel({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: trafficPanelBorder),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

class _TrafficHeading extends StatelessWidget {
  const _TrafficHeading(this.title, this.icon, this.background);
  final String title;
  final IconData icon;
  final Color background;

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
              color: background, borderRadius: BorderRadius.circular(6)),
          child: Icon(icon, size: 15, color: const Color(0xFF315D85)),
        ),
        const SizedBox(width: 7),
        Expanded(
            child: Text(title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF254664),
                ))),
      ]);
}

class _TrafficRow extends StatelessWidget {
  const _TrafficRow(this.label, this.value, {this.highlight = false});
  final String label, value;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: Text(label,
                  style:
                      const TextStyle(fontSize: 11, color: AsoudColors.muted))),
          const SizedBox(width: 8),
          Expanded(
              child: Text(
            value.isEmpty ? '—' : value,
            textAlign: TextAlign.end,
            style: TextStyle(
                fontSize: 12,
                color:
                    highlight ? AsoudColors.primary : const Color(0xFF254664)),
          )),
        ]),
      );
}

class _TrafficNote extends StatelessWidget {
  const _TrafficNote(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
            color: trafficPanelMuted, borderRadius: BorderRadius.circular(6)),
        child: Text(label,
            style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
      );
}
