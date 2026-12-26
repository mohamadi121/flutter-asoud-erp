import 'package:flutter/material.dart';

import 'package:asoud_erp/core/theme/asoud_colors.dart';
import 'package:asoud_erp/core/utils/jalali_date.dart';
import 'package:asoud_erp/core/utils/failure_message.dart';
import 'package:asoud_erp/core/widgets/asoud_ui.dart';
import 'package:asoud_erp/core/widgets/asoud_jalali_picker.dart';
import 'package:asoud_erp/core/widgets/states.dart';
import 'package:asoud_erp/features/hr/data/hr_contracts_repository.dart';
import 'package:asoud_erp/features/hr/data/hr_contract_template_repository.dart';
import 'package:asoud_erp/features/hr/domain/hr_contract_models.dart';
import 'hr_contract_builder_page.dart';
import 'hr_contract_issue_page.dart';
import 'hr_contract_print_page.dart';

class HrContractsPage extends StatefulWidget {
  const HrContractsPage({
    required this.company,
    this.repository,
    this.templateRepository,
    this.canManageTemplate = false,
    this.registrationAction,
    this.scopedEmployee,
    this.canIssue = true,
    super.key,
  });

  final String company;
  final HrContractsRepository? repository;
  final HrContractTemplateRepository? templateRepository;
  final bool canManageTemplate;
  final String? registrationAction;
  final EmployeeOption? scopedEmployee;
  final bool canIssue;

  @override
  State<HrContractsPage> createState() => _HrContractsPageState();
}

class _HrContractsPageState extends State<HrContractsPage> {
  late final HrContractsRepository repository =
      widget.repository ?? FakeHrContractsRepository();
  late final HrContractTemplateRepository templateRepository =
      widget.templateRepository ?? FakeHrContractTemplateRepository();

  bool loading = true;
  int loadRequest = 0;
  String? error;
  List<HrContractRecord> records = [];

  String searchQuery = '';
  String statusFilter = 'همه';
  String? _fromDate, _toDate;
  int _page = 1;
  bool _hasMore = false;
  final TextEditingController searchController = TextEditingController();

  static const List<String> statusOptions = [
    'همه',
    'پیش‌نویس',
    'در جریان',
    'نهایی',
    'ردشده',
    'لغوشده',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  String _normalize(String input) {
    return input
        .replaceAll('ي', 'ی')
        .replaceAll('ك', 'ک')
        .replaceAll('۰', '0')
        .replaceAll('۱', '1')
        .replaceAll('۲', '2')
        .replaceAll('۳', '3')
        .replaceAll('۴', '4')
        .replaceAll('۵', '5')
        .replaceAll('۶', '6')
        .replaceAll('۷', '7')
        .replaceAll('۸', '8')
        .replaceAll('۹', '9')
        .replaceAll('٠', '0')
        .replaceAll('١', '1')
        .replaceAll('٢', '2')
        .replaceAll('٣', '3')
        .replaceAll('٤', '4')
        .replaceAll('٥', '5')
        .replaceAll('٦', '6')
        .replaceAll('٧', '7')
        .replaceAll('٨', '8')
        .replaceAll('٩', '9')
        .toLowerCase()
        .trim();
  }

  Future<void> _pickDate(bool beginning) async {
    final chosen = await showAsoudJalaliPicker(context);
    if (!mounted || chosen == null) return;
    final value = chosen.toIso8601String().split('T').first;
    final from = beginning ? value : _fromDate;
    final to = beginning ? _toDate : value;
    if (from != null && to != null && from.compareTo(to) > 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('بازهٔ تاریخ معتبر نیست.')));
      return;
    }
    _fromDate = from;
    _toDate = to;
    await _load();
  }

  Future<void> _load({bool more = false}) async {
    final request = ++loadRequest;
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final page = more ? _page + 1 : 1;
      final repo = repository;
      final list = repo is ServerHrContractsRepository && widget.scopedEmployee != null
          ? await repo.listDossierContracts(company: widget.company, employee: widget.scopedEmployee!.id,
              fromDate: _fromDate, toDate: _toDate, query: searchQuery, statusFilter: statusFilter, page: page)
          : await repo.listContracts(company: widget.company, query: searchQuery, statusFilter: statusFilter);
      if (mounted && request == loadRequest) {
        setState(() {
          records = more ? [...records, ...list] : list;
          _page = page;
          _hasMore = widget.scopedEmployee != null && list.length == 20;
          loading = false;
        });
      }
    } catch (failure) {
      if (mounted && request == loadRequest) {
        setState(() {
          error = failureDetail(failure);
          loading = false;
        });
      }
    }
  }

  List<HrContractRecord> get filteredRecords {
    if (widget.scopedEmployee != null && repository is ServerHrContractsRepository) return records;
    final q = _normalize(searchQuery);
    return records.where((r) {
      if (statusFilter != 'همه' && r.statusGroup != statusFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      final haystack = _normalize(
          '${r.employeeName} ${r.employeeCode} ${r.displayNumber} ${r.kind} ${r.statusGroup} ${r.status}');
      return haystack.contains(q);
    }).toList();
  }

  Color _statusColor(String status) => switch (HrContractRecord.mapStatusToGroup(status)) {
        'نهایی' => AsoudColors.success,
        'در جریان' => AsoudColors.primary,
        'ردشده' => AsoudColors.danger,
        _ => const Color(0xFFD97706),
      };

  Color _statusBg(String status) => switch (HrContractRecord.mapStatusToGroup(status)) {
        'نهایی' => const Color(0xFFECFDF5),
        'در جریان' => const Color(0xFFEFF6FF),
        'ردشده' => const Color(0xFFFEF2F2),
        _ => const Color(0xFFFFFBEB),
      };

  Future<void> _openNewContract() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => HrContractIssuePage(
          company: widget.company,
          repository: repository,
          templateRepository: templateRepository,
          initialEmployee: widget.scopedEmployee,
        ),
      ),
    );
    if (result == true && mounted) {
      _load();
    }
  }

  Future<void> _continueDraft(HrContractRecord contract) async {
    final draft = await _loadContractDetails(contract);
    if (draft == null || draft.externalRecord || !mounted) return;
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => HrContractIssuePage(
          company: widget.company,
          repository: repository,
          templateRepository: templateRepository,
          initialDraft: draft,
          initialEmployee: widget.scopedEmployee,
        ),
      ),
    );
    if (result == true && mounted) {
      _load();
    }
  }

  Future<HrContractRecord?> _loadContractDetails(HrContractRecord contract) async {
    try {
      final detail = await repository.getContract(company: widget.company, id: contract.id);
      if (detail.id != contract.id || detail.staffId != contract.staffId ||
          (widget.scopedEmployee != null && detail.staffId != widget.scopedEmployee!.id)) {
        throw const FormatException('قرارداد به پرسنل انتخاب‌شده تعلق ندارد.');
      }
      return detail;
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(error))));
      return null;
    }
  }

  void _openPrint(HrContractRecord contract) {
    if (widget.registrationAction == 'renewal') {
      if (contract.canRenew) _openRenewal(context, contract);
      return;
    }
    if (widget.registrationAction == 'addendum') {
      if (contract.canAddendum) _openAddendum(context, contract);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => HrContractPrintPage(
          contract: contract,
          loadPayload: () => repository.getPrintPayload(company: widget.company, id: contract.id),
          onRenew: widget.canIssue && contract.canRenew ? (context) => _openRenewal(context, contract) : null,
          onAddendum: widget.canIssue && contract.canAddendum ? (context) => _openAddendum(context, contract) : null,
        ),
      ),
    );
  }

  Future<void> _openAddendum(BuildContext context, HrContractRecord contract) async {
    final parent = await _loadContractDetails(contract);
    if (parent == null || !context.mounted) return;
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(
      builder: (_) => HrContractIssuePage(company: widget.company, repository: repository,
        templateRepository: templateRepository, addendumOf: parent),
    ));
    if (saved == true && mounted) {
      if (widget.registrationAction != null) {
        Navigator.pop(this.context);
      } else {
        await _load();
      }
    }
  }

  Future<void> _openRenewal(BuildContext context, HrContractRecord contract) async {
    try {
      final parent = await repository.getContract(company: widget.company, id: contract.id);
      if (!context.mounted) return;
      final saved = await Navigator.push<bool>(context, MaterialPageRoute(
        builder: (_) => HrContractIssuePage(company: widget.company,
          repository: repository, templateRepository: templateRepository, renewalOf: parent),
      ));
      if (saved == true && mounted) {
        if (widget.registrationAction != null) {
          Navigator.pop(this.context);
        } else {
          await _load();
        }
      }
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(error))));
    }
  }

  void _openTemplateBuilder() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => HrContractBuilderPage(
          company: widget.company,
          repository: templateRepository,
          canManageTemplate: widget.canManageTemplate,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayed = filteredRecords.where((item) => switch (widget.registrationAction) {
      'renewal' => item.canRenew,
      'addendum' => item.canAddendum,
      _ => true,
    }).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AsoudHeader(
          title: switch (widget.registrationAction) {
            'renewal' => 'انتخاب قرارداد برای تمدید',
            'addendum' => 'انتخاب قرارداد برای الحاقیه',
            _ => 'قراردادهای پرسنلی',
          },
          subtitle: widget.company,
          action: widget.canManageTemplate
              ? IconButton(
                  icon: const Icon(Icons.settings_outlined),
                  tooltip: 'قالب قرارداد کار',
                  onPressed: _openTemplateBuilder,
                )
              : null,
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Action Card
              if (widget.registrationAction == null) Container(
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
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.badge_outlined,
                              color: AsoudColors.primary),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'مدیریت قراردادهای کارکنان',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'ایجاد، جست‌وجو و پیگیری قراردادها',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: widget.canIssue ? _openNewContract : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: AsoudColors.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text('＋ قرارداد جدید'),
                    ),
                    if (widget.canManageTemplate) ...[
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        onPressed: _openTemplateBuilder,
                        icon: const Icon(Icons.tune, size: 16),
                        label: const Text('تنظیم قالب قرارداد'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Search & Filter Card
              Container(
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
                    const Row(
                      children: [
                        Icon(Icons.search, size: 18, color: AsoudColors.primary),
                        SizedBox(width: 8),
                        Text(
                          'فهرست قراردادها',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (widget.scopedEmployee != null) Wrap(spacing: 8, runSpacing: 4, children: [
                      OutlinedButton(onPressed: () => _pickDate(true),
                        child: Text(_fromDate == null ? 'از تاریخ' : formatJalaliIso(_fromDate!))),
                      OutlinedButton(onPressed: () => _pickDate(false),
                        child: Text(_toDate == null ? 'تا تاریخ' : formatJalaliIso(_toDate!))),
                      if (_fromDate != null || _toDate != null)
                        TextButton(onPressed: () async {
                          _fromDate = null;
                          _toDate = null;
                          await _load();
                        }, child: const Text('پاک‌کردن بازه')),
                      if (_hasMore) TextButton(onPressed: loading ? null : () => _load(more: true),
                        child: const Text('قراردادهای بیشتر')),
                    ]),
                    TextField(
                      controller: searchController,
                      decoration: InputDecoration(
                        hintText: 'نام، کد پرسنلی یا شماره قرارداد...',
                        prefixIcon: const Icon(Icons.search, size: 18),
                        suffixIcon: searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 16),
                                onPressed: () {
                                  searchController.clear();
                                  setState(() => searchQuery = '');
                                },
                              )
                            : null,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => searchQuery = v),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: statusFilter,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'وضعیت قرارداد',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: statusOptions
                          .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setState(() => statusFilter = v);
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${toPersianDigits('${displayed.length}')} قرارداد',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Flexible(
                          child: Text(
                            'برای چاپ هر ردیف، دکمه چاپ را بزنید',
                            style: TextStyle(
                                fontSize: 10, color: Color(0xFF64748B)),
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Results
              if (loading)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (error != null)
                ErrorState(failure: error!, onRetry: _load)
              else if (displayed.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    records.isEmpty
                        ? 'قراردادی برای این سازمان ثبت نشده است.'
                        : 'قراردادی مطابق عبارت جست‌وجو یا فیلتر وضعیت پیدا نشد.',
                    style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                  ),
                )
              else
                for (final contract in displayed) ...[
                  _buildContractCard(contract),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContractCard(HrContractRecord c) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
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
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                c.employeeName,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _statusBg(c.statusGroup),
                  border: Border.all(color: _statusColor(c.statusGroup)),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  c.statusGroup,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: _statusColor(c.statusGroup),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${c.displayNumber} · ${c.employeeCode}\n${c.addendum == null ? 'نوع: ${c.kindLabel}' : 'الحاقیه'} · ${c.addendum == null ? 'شروع' : 'تاریخ اثر'} ${c.startDate}',
            style: const TextStyle(
              fontSize: 11,
              height: 1.5,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _openPrint(c),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(switch (widget.registrationAction) {
                    'renewal' => 'تمدید این قرارداد',
                    'addendum' => 'الحاقیه برای این قرارداد',
                    _ => 'مشاهده',
                  }),
                ),
              ),
              if (widget.registrationAction == null) const SizedBox(width: 8),
              if (widget.registrationAction == null) Expanded(
                child: TextButton.icon(
                  onPressed: () => _openPrint(c),
                  icon: const Icon(Icons.print, size: 16),
                  label: const Text('چاپ'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
              if (c.isDraft && !c.externalRecord && widget.canIssue) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _continueDraft(c),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('ادامه'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
