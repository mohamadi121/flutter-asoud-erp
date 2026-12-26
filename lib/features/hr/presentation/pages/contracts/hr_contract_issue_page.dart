import 'package:flutter/material.dart';
import 'dart:math';

import 'package:asoud_erp/core/theme/asoud_colors.dart';
import 'package:asoud_erp/core/network/frappe_client.dart';
import 'package:asoud_erp/core/utils/jalali_date.dart';
import 'package:asoud_erp/core/utils/failure_message.dart';
import 'package:asoud_erp/core/widgets/asoud_ui.dart';
import 'package:asoud_erp/core/widgets/states.dart';
import 'package:asoud_erp/features/hr/data/hr_contracts_repository.dart';
import 'package:asoud_erp/features/hr/data/hr_contract_template_repository.dart';
import 'package:asoud_erp/features/hr/domain/hr_contract_models.dart';
import 'hr_contract_builder_page.dart';
import 'hr_contract_print_page.dart';

Future<T?> confirmContractOverlap<T>(BuildContext context,
    Future<T> Function(String? confirmation) write) async {
  String? confirmation;
  while (context.mounted) {
    try {
      return await write(confirmation);
    } on ContractOverlapWarning catch (warning) {
      if (!context.mounted) return null;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('هم‌پوشانی بازهٔ قرارداد'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('این بازه با قراردادهای زیر مشترک است. آیا با آگاهی از این هم‌پوشانی ادامه می‌دهید؟'),
              for (final period in warning.periods)
                Text('${period.name} · ${formatJalaliIso(period.start)} تا ${period.end.isEmpty ? 'بدون تاریخ پایان' : formatJalaliIso(period.end)}'),
            ],
          )),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(dialog, true),
              child: const Text('تأیید هم‌پوشانی و ادامه')),
          ],
        ),
      );
      if (accepted != true) return null;
      confirmation = warning.token;
    }
  }
  return null;
}

class HrContractIssuePage extends StatefulWidget {
  const HrContractIssuePage({
    required this.company,
    required this.repository,
    required this.templateRepository,
    this.initialDraft,
    this.initialEmployeeId,
    this.initialEmployee,
    this.renewalOf,
    this.addendumOf,
    super.key,
  });

  final String company;
  final HrContractsRepository repository;
  final HrContractTemplateRepository templateRepository;
  final HrContractRecord? initialDraft;
  final String? initialEmployeeId;
  final EmployeeOption? initialEmployee;
  final HrContractRecord? renewalOf;
  final HrContractRecord? addendumOf;

  @override
  State<HrContractIssuePage> createState() => _HrContractIssuePageState();
}

class _HrContractIssuePageState extends State<HrContractIssuePage> {
  final _formKey = GlobalKey<FormState>();
  late final String _clientId = widget.initialDraft?.clientId ??
      List.generate(24, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  late String? _savedContractId = widget.initialDraft?.id;
  late int? _revision = widget.initialDraft?.revision;
  bool get _renewal => widget.renewalOf != null || widget.initialDraft?.renewedFrom != null;
  bool get _addendum => widget.addendumOf != null || widget.initialDraft?.addendum != null;
  HrContractRecord? _addendumBase;
  final _changedTerms = <String, String>{};

  bool loading = true;
  bool saving = false;
  String? errorMessage;
  String? loadError;
  bool _templateMissing = false;

  late HrContractTemplate template;
  List<EmployeeOption> staffList = [];

  EmployeeOption? selectedEmployee;
  Map<String, int?> currentSalaries = {};

  String contractKind = 'مدت‌معین';
  final TextEditingController startDateController =
      TextEditingController(text: toPersianDigits(JalaliDate.fromDateTime(DateTime.now()).format()));
  final TextEditingController endDateController =
      TextEditingController();
  final TextEditingController workplaceController = TextEditingController();
  final TextEditingController subjectController = TextEditingController();
  final TextEditingController notesController = TextEditingController();

  int? openClauseIndex;

  static const _kindRequired = 'نوع قرارداد را انتخاب کنید.';

  static const List<String> contractKinds = [
    'مدت‌معین',
    'غیرمدت‌معین',
    'کار معین',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    startDateController.dispose();
    endDateController.dispose();
    workplaceController.dispose();
    subjectController.dispose();
    notesController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      loadError = null;
      _templateMissing = false;
    });
    try {
      final initial = widget.initialDraft;
      final source = widget.templateRepository;
      final t = _addendum
          ? const HrContractTemplate(id: '', title: '', clauses: [], payrollRows: [])
          : source is ServerHrContractTemplateRepository
              ? await source.getPublishedTemplate(company: widget.company,
                  version: initial?.publishedRevision != null ? initial?.templateVersion : null)
              : await source.getTemplate(company: widget.company);
      if (!mounted) return;
      if (!_addendum && (!t.isPublished || t.clauses.isEmpty)) {
        setState(() {
          template = t;
          loading = false;
          _templateMissing = true;
        });
        return;
      }
      final staff = widget.initialEmployee != null
          ? [widget.initialEmployee!]
          : await widget.repository.getStaffList(company: widget.company);
      final parentId = initial?.addendum?['parent']?.toString();
      if (_addendum) {
        _addendumBase = widget.addendumOf ?? await widget.repository.getContract(company: widget.company, id: parentId!);
        if (!mounted) return;
        notesController.text = initial?.addendum?['reason']?.toString() ?? '';
        final previousChanges = initial?.addendum?['changes'] as Map? ?? const {};
        for (final entry in previousChanges.entries) {
          if (entry.value is Map) _changedTerms['${entry.key}'] = '${entry.value['new'] ?? ''}';
        }
      }

      if (mounted) {
        setState(() {
          template = t;
          staffList = staff;
          loading = false;
        });

        if (_addendum) {
          if (initial != null) startDateController.text = initial.startDate;
          final match = staff.where((s) => s.id == _addendumBase!.staffId).firstOrNull;
          if (match != null) setState(() => selectedEmployee = match);
        } else if (widget.initialDraft != null) {
          final draft = widget.initialDraft!;
          contractKind = draft.kind;
          startDateController.text = draft.startDate;
          endDateController.text = draft.endDate ?? '';
          workplaceController.text = draft.workplace;
          subjectController.text = draft.subject ?? '';
          notesController.text = draft.notes ?? '';

          final match = staff.where((s) => s.id == draft.staffId).firstOrNull;
          if (match != null) {
            _onEmployeeSelected(match, initialSalaries: draft.salaries);
          }
        } else if (widget.renewalOf case final parent?) {
          final end = parseJalaliDate(parent.endDate ?? '');
          if (end != null) {
            startDateController.text = formatJalaliIso(
              DateTime(end.year, end.month, end.day + 1).toIso8601String());
          }
          workplaceController.text = parent.workplace;
          final match = staff.where((s) => s.id == parent.staffId).firstOrNull;
          if (match != null) _onEmployeeSelected(match);
        } else if (widget.initialEmployeeId != null || widget.initialEmployee != null) {
          final match = widget.initialEmployee ??
              staff.where((s) => s.id == widget.initialEmployeeId).firstOrNull;
          if (match != null) _onEmployeeSelected(match);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          loadError = failureDetail(e);
          loading = false;
        });
      }
    }
  }

  Future<void> _onEmployeeSelected(EmployeeOption employee,
      {Map<String, int?>? initialSalaries}) async {
    final request = ++_salaryRequest;
    final startDate = startDateController.text.trim();
    setState(() {
      selectedEmployee = employee;
      currentSalaries = initialSalaries ?? {};
    });

    if (initialSalaries == null && _startDateError(startDate) == null) {
      try {
        final repository = widget.repository;
        final salaries = repository is ServerHrContractsRepository
            ? await repository.getStaffSalaries(company: widget.company, staffId: employee.id,
                startDate: startDate, templateVersion: template.version)
            : await repository.getStaffSalaries(company: widget.company, staffId: employee.id,
                startDate: startDate);
        if (mounted && request == _salaryRequest) {
          setState(() {
            currentSalaries = salaries;
          });
        }
      } catch (_) {}
    }
  }

  int _salaryRequest = 0;

  String _formatMoney(int? amount) {
    if (amount == null) return 'اطلاعات موجود نیست';
    final str = amount.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(str[i]);
    }
    return '${toPersianDigits(buffer.toString())} ریال';
  }

  List<String> get _missingLabels {
    final repository = widget.repository;
    final staffId = selectedEmployee?.id;
    return repository is HrContractReadiness && staffId != null
        ? [
            for (final field
                in (repository as HrContractReadiness).missingFieldsOf(staffId))
              field.label
          ]
        : const [];
  }

  bool _isSalaryValid() {
    if (_addendum) return true;
    if (selectedEmployee == null) return false;
    final monthlyRows =
        template.payrollRows.where((r) => r.period == 'monthly').toList();
    return monthlyRows.every((r) =>
        currentSalaries.containsKey(r.fieldRef) &&
        currentSalaries[r.fieldRef] != null);
  }

  int _calculateMonthlyTotal() {
    final monthlyRows =
        template.payrollRows.where((r) => r.period == 'monthly').toList();
    return monthlyRows.fold<int>(
      0,
      (sum, r) => sum + (currentSalaries[r.fieldRef] ?? 0),
    );
  }

  HrContractRecord _buildContractRecord({required String status}) {
    final employee = selectedEmployee!;
    return HrContractRecord(
      clientId: _clientId,
      renewedFrom: widget.renewalOf?.id ?? widget.initialDraft?.renewedFrom,
      addendum: _addendum ? {
        'parent': _addendumBase!.id,
        'reason': notesController.text.trim(),
        'changes': Map<String, String>.of(_changedTerms),
      } : null,
      id: _savedContractId ?? 'شماره پس از صدور',
      staffId: employee.id,
      employeeName: employee.name,
      employeeCode: employee.code,
      unit: employee.unit,
      jobTitle: employee.jobTitle,
      kind: contractKind,
      status: status,
      startDate: startDateController.text.trim(),
      endDate: !_addendum && (_renewal || contractKind == 'مدت‌معین') ? endDateController.text.trim() : null,
      workplace: workplaceController.text.trim(),
      subject: contractKind == 'کار معین' ? subjectController.text.trim() : null,
      notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
      salaries: currentSalaries,
      templateVersion: template.version,
      revision: _revision,
      snapshotClauses: template.clauses,
      snapshotPayrollRows: template.payrollRows,
    );
  }

  String? _startDateError(String? value) {
    if (value == null || value.trim().isEmpty) return 'تاریخ شروع الزامی است.';
    final start = parseJalaliDate(value);
    if (start == null) return 'تاریخ شروع معتبر نیست.';
    if (_addendum && _addendumBase != null) {
      final baseStart = parseJalaliDate(_addendumBase!.startDate);
      final baseEnd = parseJalaliDate(_addendumBase!.endDate ?? '');
      if ((baseStart != null && start.isBefore(baseStart)) || (baseEnd != null && start.isAfter(baseEnd))) {
        return 'تاریخ اثر الحاقیه باید در دورهٔ قرارداد مبنا باشد.';
      }
    }
    final parentEnd = parseJalaliDate(widget.renewalOf?.endDate ?? '');
    return parentEnd != null && !start.isAfter(parentEnd)
        ? 'شروع تمدید باید پس از پایان دورهٔ قرارداد مبنا باشد.' : null;
  }

  String? _endDateError(String? value) {
    if (value == null || value.trim().isEmpty) return 'تاریخ پایان الزامی است.';
    final end = parseJalaliDate(value);
    if (end == null) return 'تاریخ پایان معتبر نیست.';
    final start = parseJalaliDate(startDateController.text);
    return start != null && end.isBefore(start)
        ? 'تاریخ پایان نباید پیش از تاریخ شروع باشد.' : null;
  }

  bool _validateDates() {
    final message = (!_addendum && contractKind.isEmpty ? _kindRequired : null) ??
        _startDateError(startDateController.text) ??
        (!_addendum && (_renewal || contractKind == 'مدت‌معین') ? _endDateError(endDateController.text) : null) ??
        (_addendum && (notesController.text.trim().isEmpty || _changedTerms.isEmpty ||
            _changedTerms.values.any((value) => value.trim().isEmpty))
            ? 'دلیل و مقدار جدید دست‌کم یک شرط را وارد کنید.' : null);
    if (message == null) return true;
    setState(() => errorMessage = message);
    return false;
  }

  Future<void> _saveDraft() async {
    if (saving) return;
    if (selectedEmployee == null) {
      setState(() => errorMessage = 'برای ثبت پیش‌نویس، ابتدا پرسنل را انتخاب کنید.');
      return;
    }
    if (!_validateDates()) return;
    setState(() {
      saving = true;
      errorMessage = null;
    });

    try {
      final record = _buildContractRecord(status: 'پیش‌نویس');
      final saved = await _write(record);
      if (mounted && saved != null) {
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) {
        setState(() => errorMessage = failureMessage(error));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _submitFinal() async {
    if (saving) return;
    if (_addendum && !_validateDates()) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => errorMessage = 'لطفاً فیلدهای الزامی را تکمیل کنید.');
      return;
    }
    if (selectedEmployee == null) {
      setState(() => errorMessage = 'انتخاب پرسنل الزامی است.');
      return;
    }
    if (!_isSalaryValid()) {
      setState(() => errorMessage =
          'یکی از فیلدهای حقوقی ناقص است. قبل از ثبت نهایی باید مقادیر حقوقی تکمیل شوند.');
      return;
    }

    setState(() {
      saving = true;
      errorMessage = null;
    });

    try {
      final record = _buildContractRecord(status: 'نهایی');
      final saved = await _write(record, finalize: true);
      if (mounted && saved != null) {
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) {
        setState(() => errorMessage = failureMessage(error));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _openPrintPreview() async {
    if (saving) return;
    if (selectedEmployee == null) {
      setState(() => errorMessage = 'برای پیش‌نمایش، ابتدا پرسنل را انتخاب کنید.');
      return;
    }
    if (!_validateDates()) return;
    final record = _buildContractRecord(
        status: widget.initialDraft?.status ?? 'پیش‌نویس');
    setState(() => saving = true);
    try {
    final saved = await _write(record);
    if (saved == null) return;
    _savedContractId = saved.id;
    _revision = saved.revision;
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => HrContractPrintPage(
          contract: saved,
          template: template,
          loadPayload: () => widget.repository.getPrintPayload(company: widget.company, id: saved.id),
        ),
      ),
    );
    } catch (error) {
      if (mounted) setState(() => errorMessage = failureMessage(error));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<HrContractRecord?> _write(HrContractRecord record, {bool finalize = false}) {
    final repository = widget.repository;
    final client = repository is ServerHrContractsRepository ? repository.client : null;
    final scope = client is FrappeClient ? client.queueContext : null;
    return confirmContractOverlap(context, (confirmation) {
      if (client is FrappeClient && client.queueContext != scope) {
        throw FrappeClient.queueContextChanged;
      }
      final draft = record.copyWith(overlapConfirmation: confirmation);
      return finalize
          ? repository.submitContract(company: widget.company, draft: draft)
          : repository.saveDraftContract(company: widget.company, draft: draft);
    });
  }

  Future<void> _manageTemplates() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => HrContractBuilderPage(company: widget.company,
          repository: widget.templateRepository, canManageTemplate: true),
    ));
    if (mounted) await _load();
  }

  Widget _buildAddendumSection() {
    final options = _addendumBase?.addendumFields ?? const <Map<String, dynamic>>[];
    final available = options.where((field) => !_changedTerms.containsKey(field['key'])).toList();
    return _buildSectionCard(
      icon: Icons.edit_note_outlined,
      title: 'شروط منتخب برای تغییر',
      subtitle: 'فقط شروط درج‌شده تغییر می‌کنند. مدت قرارداد و انتساب سازمانی در این فرم تغییر نمی‌کنند.',
      children: [
        TextFormField(controller: startDateController, validator: _startDateError,
          decoration: const InputDecoration(labelText: 'تاریخ اثر (شمسی) *', border: OutlineInputBorder())),
        const SizedBox(height: 8),
        TextFormField(controller: notesController, maxLines: 2, maxLength: 2000,
          decoration: const InputDecoration(labelText: 'دلیل تغییر *', border: OutlineInputBorder())),
        DropdownButtonFormField<String>(
          key: ValueKey(_changedTerms.length),
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'افزودن شرط', border: OutlineInputBorder()),
          items: [for (final field in available)
            DropdownMenuItem(value: '${field['key']}', child: Text('${field['label']}', overflow: TextOverflow.ellipsis))],
          onChanged: saving || available.isEmpty ? null : (key) {
            if (key != null) setState(() => _changedTerms[key] = '');
          },
        ),
        for (final field in options.where((f) => _changedTerms.containsKey(f['key']))) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextFormField(
              key: ValueKey(field['key']),
              initialValue: _changedTerms[field['key']],
              enabled: !saving,
              maxLines: field['type'] == 'Text' ? 3 : 1,
              keyboardType: field['type'] == 'Text' ? TextInputType.text :
                TextInputType.numberWithOptions(decimal: field['type'] == 'Hours'),
              decoration: InputDecoration(labelText: '${field['label']} — مقدار جدید', border: const OutlineInputBorder()),
              onChanged: (value) => _changedTerms['${field['key']}'] = value,
            )),
            IconButton(tooltip: 'حذف شرط', icon: const Icon(Icons.close),
              onPressed: saving ? null : () => setState(() => _changedTerms.remove(field['key']))),
          ]),
          Text('مقدار مؤثر در اطلاعات فعلی: ${field['value'] ?? 'ثبت نشده'}'),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AsoudHeader(
          title: _addendum ? 'الحاقیه قرارداد کار' : _renewal ? 'تمدید قرارداد کار' : 'ایجاد قرارداد کار',
          subtitle: widget.company,
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : loadError != null
            ? ErrorState(failure: loadError!, onRetry: _load)
            : _templateMissing
            ? SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
                const Text('برای صدور قرارداد، ابتدا یک قالب معتبر در فرمساز منتشر کنید.'),
                if (template.canEditTemplate)
                  TextButton(onPressed: _manageTemplates, child: const Text('مدیریت قالب قرارداد در فرمساز')),
              ]))
            : Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (!_addendum) Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F6FC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFD7E8F7)),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'قالب قرارداد کار آماده است',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1E3A8A),
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'مواد و اتصال فیلدها از فرم‌ساز سند بارگذاری شده‌اند؛ در این صفحه قابل طراحی نیستند.',
                            style: TextStyle(
                              fontSize: 11,
                              color: AsoudColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ۱. مشخصات طرفین
                    _buildSectionCard(
                      icon: Icons.person_outline,
                      title: '۱. مشخصات طرفین',
                      children: [
                        if (widget.renewalOf case final parent?)
                          Text('قرارداد مبنا: ${parent.displayNumber}'),
                        if (_addendumBase case final parent?)
                          Text('قرارداد مبنا: ${parent.displayNumber}'),
                        DropdownButtonFormField<String>(
                          initialValue: selectedEmployee?.id,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'انتخاب پرسنل *',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          hint: const Text('انتخاب پرسنل...'),
                          items: staffList
                              .map((s) => DropdownMenuItem(
                                    value: s.id,
                                    child: Text(
                                      '${s.name} (${s.code})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ))
                              .toList(),
                          onChanged: _renewal || _addendum || widget.initialEmployee != null ||
                                  widget.initialEmployeeId != null ? null : (id) {
                            if (id != null) {
                              final staff =
                                  staffList.firstWhere((s) => s.id == id);
                              _onEmployeeSelected(staff);
                            }
                          },
                          validator: (v) =>
                              v == null ? 'انتخاب پرسنل الزامی است.' : null,
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'اطلاعات سیستمی',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 8),
                              _buildInfoRow('نام و نام خانوادگی',
                                  selectedEmployee?.name ?? 'پس از انتخاب'),
                              _buildInfoRow('کد پرسنلی',
                                  selectedEmployee?.code ?? 'پس از انتخاب'),
                              _buildInfoRow('واحد',
                                  selectedEmployee?.unit ?? 'پس از انتخاب'),
                              _buildInfoRow('جایگاه شغلی',
                                  selectedEmployee?.jobTitle ?? 'پس از انتخاب'),
                              _buildInfoRow(
                                  'کارفرما', 'از تنظیمات سازمان'),
                              if (_missingLabels case final labels
                                  when labels.isNotEmpty)
                                Text(
                                  'ناقص در پروندهٔ پرسنلی: ${labels.join('، ')}',
                                  style: const TextStyle(
                                      fontSize: 11, color: AsoudColors.warning),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    if (_addendum) _buildAddendumSection() else ...[
                    // ۲. شرایط قرارداد
                    _buildSectionCard(
                      icon: Icons.grid_view,
                      title: '۲. شرایط قرارداد',
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: contractKind.isEmpty ? null : contractKind,
                          hint: const Text('ثبت نشده'),
                          validator: (v) => v == null ? _kindRequired : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'نوع قرارداد',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: contractKinds
                              .map((k) =>
                                  DropdownMenuItem(value: k, child: Text(k)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => contractKind = v);
                            }
                          },
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: startDateController,
                                decoration: const InputDecoration(
                                  labelText: 'شروع (شمسی)',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                validator: _startDateError,
                                onChanged: (_) {
                                  final employee = selectedEmployee;
                                  if (employee != null) _onEmployeeSelected(employee);
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _renewal || contractKind == 'مدت‌معین'
                                  ? TextFormField(
                                      controller: endDateController,
                                      decoration: const InputDecoration(
                                        labelText: 'پایان (شمسی)',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                      validator: _endDateError,
                                    )
                                  : Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF1F5F9),
                                        borderRadius:
                                            BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'مطابق نوع قرارداد',
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF64748B)),
                                      ),
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: workplaceController,
                          decoration: const InputDecoration(
                            labelText: 'محل انجام کار *',
                            hintText: 'محل خدمت یا کارگاه',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'محل انجام کار الزامی است.'
                              : null,
                        ),
                        if (contractKind == 'کار معین') ...[
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: subjectController,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'موضوع کار معین',
                              hintText: 'شرح کار موردنظر',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'موضوع کار معین الزامی است.'
                                : null,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),

                    // ۳. ماده ۴ ـ حقوق و مزایا
                    _buildSectionCard(
                      icon: Icons.attach_money,
                      title: '۳. ماده ۴ ـ حقوق و مزایا',
                      subtitle: 'از ردیف‌های متصل‌شده در فرم‌ساز سند',
                      children: [
                        for (int i = 0; i < template.payrollRows.length; i++) ...[
                          _buildSalaryRow(i, template.payrollRows[i]),
                          const SizedBox(height: 8),
                        ],
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'جمع اقلام ماهانه',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  selectedEmployee != null && _isSalaryValid()
                                      ? _formatMoney(_calculateMonthlyTotal())
                                      : 'ناقص',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: selectedEmployee != null &&
                                            _isSalaryValid()
                                        ? AsoudColors.primary
                                        : Colors.orange,
                                  ),
                                  textAlign: TextAlign.end,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (selectedEmployee != null && !_isSalaryValid()) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFF87171)),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.warning_amber_rounded,
                                    size: 16, color: Colors.red),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'یکی از فیلدهای حقوقی داده ندارد و قبل از صدور نهایی باید در منبع اصلی بررسی شود.',
                                    style: TextStyle(
                                        fontSize: 11, color: Color(0xFF991B1B)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),

                    // ۴. مفاد قرارداد (Read-only view)
                    _buildSectionCard(
                      icon: Icons.description_outlined,
                      title: '۴. مفاد قرارداد',
                      subtitle:
                          'مواد مصوب فقط جهت مشاهده هستند؛ تغییر قالب در این صفحه انجام نمی‌شود.',
                      children: [
                        for (int i = 0; i < template.clauses.length; i++) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              border:
                                  Border.all(color: const Color(0xFFE2E8F0)),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                InkWell(
                                  onTap: () {
                                    setState(() {
                                      openClauseIndex = openClauseIndex == i
                                          ? null
                                          : i;
                                    });
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 24,
                                          height: 24,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF1F5F9),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            toPersianDigits('${i + 1}'),
                                            style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            template.clauses[i].title,
                                            style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                        Icon(
                                          openClauseIndex == i
                                              ? Icons.keyboard_arrow_up
                                              : Icons.keyboard_arrow_down,
                                          size: 18,
                                          color: AsoudColors.muted,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (openClauseIndex == i)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        10, 0, 10, 10),
                                    child: Text(
                                      template.clauses[i].body,
                                      style: const TextStyle(
                                          fontSize: 11,
                                          height: 1.5,
                                          color: Color(0xFF475569)),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: notesController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'شروط اختصاصی مجاز',
                            hintText: 'شرط یا توضیح مجاز برای این قرارداد',
                            border: OutlineInputBorder(),
                            alignLabelWithHint: true,
                          ),
                        ),
                      ],
                    ),

                    ],
                    if (errorMessage != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          border: Border.all(color: Colors.red),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          errorMessage!,
                          style: const TextStyle(
                              fontSize: 12, color: Colors.red),
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: saving ? null : _openPrintPreview,
                      icon: const Icon(Icons.preview_outlined),
                      label: const Text('◉ پیش‌نمایش چاپ'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AsoudColors.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: saving ? null : _saveDraft,
                            child: const Text('ذخیره پیش‌نویس'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            onPressed: saving ? null : _submitFinal,
                            child: saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : const Text('ثبت نهایی'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildSectionCard({
    required IconData icon,
    required String title,
    String? subtitle,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, size: 16, color: AsoudColors.primary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: const TextStyle(
                            fontSize: 10, color: Color(0xFF64748B)),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E293B)),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSalaryRow(int index, HrPayrollTableRow row) {
    final value = currentSalaries[row.fieldRef];
    final isMissing = selectedEmployee != null && value == null;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isMissing ? const Color(0xFFFCA5A5) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${toPersianDigits('${index + 1}')}. ${row.name}',
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const Text('ماهانه',
                  style: TextStyle(fontSize: 10, color: Color(0xFF64748B))),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('مبلغ (ریال)',
                  style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  selectedEmployee != null
                      ? _formatMoney(value)
                      : 'پس از انتخاب',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isMissing ? Colors.red : const Color(0xFF1E293B),
                  ),
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
