part of 'personnel_page.dart';

class _InitialSalaryDraft extends StatefulWidget {
  const _InitialSalaryDraft({required this.repository, required this.company,
    required this.employee});
  final PersonnelFileRepository repository;
  final String company, employee;

  @override
  State<_InitialSalaryDraft> createState() => _InitialSalaryDraftState();
}

class _InitialSalaryDraftState extends State<_InitialSalaryDraft> {
  late Future<Map<String, dynamic>> options = _load();
  final date = TextEditingController();
  final base = TextEditingController();
  final variable = TextEditingController();
  String? selected, error, draftId, revision, minimumDate;
  bool saving = false;
  StreamSubscription<bool>? session;
  Map definitions = {};
  final fixedAmounts = <String, TextEditingController>{};

  void selectStructure(String? value) {
    selected = value;
    for (final controller in fixedAmounts.values) { controller.dispose(); }
    fixedAmounts.clear();
    final definition = definitions[value];
    if (definition is Map) {
      for (final row in (definition['components'] as List? ?? const []).whereType<Map>()) {
        if (row['variable'] != true && row['salary_component'] is String) {
          fixedAmounts[row['salary_component'] as String] = TextEditingController(text: row['amount']?.toString() ?? '');
        }
      }
    }
  }


  @override
  void initState() {
    super.initState();
    session = widget.repository.client.authenticationChanges.listen((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> _openNativeSettings(String doctypeRoute) async {
    final client = widget.repository.client;
    if (client is! FrappeClient || !client.isAuthenticated) return;
    final base = Uri.parse(client.serverIdentity);
    final opened = await launchUrl(base.resolve('/app/$doctypeRoute'),
        mode: LaunchMode.externalApplication);
    if (mounted && !opened) setState(() => error = 'باز کردن تنظیمات حقوق انجام نشد.');
  }

  @override
  void dispose() {
    for (final controller in fixedAmounts.values) { controller.dispose(); }
    session?.cancel();
    date.dispose();
    base.dispose();
    variable.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _load() async {
    final data = await widget.repository.initialSalaryOptions(widget.company, widget.employee);
    if (!mounted) return data;
    definitions = data['structure_definitions'] is Map ? data['structure_definitions'] as Map : {};
    minimumDate = data['minimum_date']?.toString();
    final draft = data['assignment_draft'];
    if (draft is Map) {
      draftId = draft['name']?.toString();
      revision = draft['revision']?.toString();
      selected = draft['salary_structure']?.toString();
      date.text = draft['from_date']?.toString() ?? '';
      base.text = draft['base']?.toString() ?? '';
      variable.text = draft['variable']?.toString() ?? '';
    }
    selectStructure(selected);
    return data;
  }

  Future<void> save() async {
    final amount = toLatinDigits(base.text.trim()).replaceAll(RegExp(r'[,٬]'), '');
    final variableAmount = toLatinDigits(variable.text.trim()).replaceAll(RegExp(r'[,٬]'), '');
    final isoDate = DateTime.tryParse(date.text);
    final minimum = DateTime.tryParse(minimumDate ?? '');
    if (selected == null || isoDate == null || (minimum != null && isoDate.isBefore(minimum)) ||
        !RegExp(r'^\d+(\.\d+)?$').hasMatch(amount) ||
        (variableAmount.isNotEmpty && !RegExp(r'^\d+(\.\d+)?$').hasMatch(variableAmount))) {
      setState(() => error = 'ساختار حقوق، تاریخ اثر و مبلغ پایهٔ معتبر را وارد کنید.');
      return;
    }
    setState(() { saving = true; error = null; });
    try {
      await widget.repository.saveInitialSalaryDraft(
          employee: widget.employee, structure: selected!, date: date.text, base: amount,
          variable: variableAmount.isEmpty ? null : variableAmount, draft: draftId, revision: revision,
          structureRevision: (definitions[selected] as Map?)?['revision']?.toString(),
          currency: (definitions[selected] as Map?)?['currency']?.toString(),
          components: definitions[selected] == null ? null : [
            for (final entry in fixedAmounts.entries)
              if (entry.value.text.trim().isNotEmpty)
                {'salary_component': entry.key, 'amount': toLatinDigits(entry.value.text.trim()).replaceAll(RegExp(r'[,٬]'), '')},
          ]);
      if (mounted) Navigator.pop(context, true);
    } catch (failure) {
      if (mounted) setState(() { saving = false; error = failureMessage(failure); });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: FutureBuilder<Map<String, dynamic>>(
      future: options,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final structures = (data?['salary_structures'] as List? ?? const [])
            .whereType<Map>().where((row) => row['name'] is String).toList();
        final currency = structures.where((row) => row['name'] == selected)
            .firstOrNull?['currency'] ?? data?['currency'];
        return AlertDialog(
          title: const Text('تخصیص اولیه حقوق'),
          scrollable: true,
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            if (snapshot.connectionState != ConnectionState.done)
              const LinearProgressIndicator(),
            if (snapshot.error case final failure?)
              ErrorState(failure: failure, onRetry: () => setState(() {
                options = _load();
              })),
            if (data != null && structures.isEmpty)
              Text(data['salary_structure_state'] == 'not_permitted'
                ? 'مجوز مشاهدهٔ ساختار حقوق این دفتر را ندارید.'
                : 'ساختار حقوق فعال و تأییدشده برای این دفتر ثبت نشده است.'),
            if (data?['can_manage_structures'] == true)
              Wrap(spacing: 8, runSpacing: 4, children: [
                TextButton(onPressed: saving ? null : () => _openNativeSettings('salary-structure'),
                  child: const Text('تنظیمات ساختار حقوق')),
                TextButton(onPressed: saving ? null : () => _openNativeSettings('salary-component'),
                  child: const Text('تنظیمات اقلام حقوق')),
              ]),
            if (structures.isNotEmpty) ...[
              const Text('این ثبت پیش‌نویس است؛ تأیید با مجوز مستقل انجام می‌شود.'),
              AppSelectField(
                label: 'ساختار حقوق', value: selected, enabled: !saving,
                onPick: () => showDialog<String>(
                  context: context,
                  builder: (_) => SimpleDialog(
                    title: const Text('ساختار حقوق'),
                    children: [for (final row in structures)
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(context, row['name'] as String),
                        child: Text(row['name'] as String),
                      )],
                  ),
                ),
                onChanged: (value) => setState(() => selectStructure(value)),
              ),
              AsoudFormDateField(controller: date, required: true,
                  label: 'تاریخ اثر', enabled: !saving),
              if (data?['minimum_date'] case final String minimum)
                Text('شروع همکاری: ${capDate(minimum)}'),
              AppTextField(controller: base, label: 'حقوق پایه', required: true,
                  enabled: !saving, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
              AppTextField(controller: variable, label: 'حقوق متغیر',
                  enabled: !saving, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
              for (final entry in fixedAmounts.entries)
                AppTextField(controller: entry.value, label: entry.key, enabled: !saving,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true)),
              if (definitions[selected] is Map)
                for (final row in (((definitions[selected] as Map)['components'] as List?) ?? const []).whereType<Map>())
                  if (row['variable'] == true) Text('${row['salary_component']} · مبلغ وابسته به فرمول'),
              if (currency != null) Text('ارز: $currency'),
            ],
            if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ]),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(context), child: const Text('انصراف')),
            FilledButton(onPressed: saving || structures.isEmpty ? null : save,
                child: Text(saving ? 'در حال ذخیره...' : 'ذخیره پیش‌نویس')),
          ],
        );
      },
    ),
  );
}

class _BenefitsCategory extends StatelessWidget {
  const _BenefitsCategory({required this.profile, this.salary, this.repository,
    this.company = '', this.employeeId = '', this.actions = const []});
  final Map<String, dynamic> profile;
  final SalarySummary? salary;
  final PersonnelFileRepository? repository;
  final String company, employeeId;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    if (salary?.visible == false || salary?.state == 'not_permitted') {
      return const Text('مجوز مشاهده اطلاعات حقوق را ندارید.');
    }
    final status = salary?.employmentStatus;
    final ended = status != null && status.code != 'active';
    final conflictDate = salary?.conflict == true ? salary!.conflictDate : null;
    bool conflicting(SalaryAssignment row) =>
        row.conflict || row.fromDate == conflictDate;
    Map<String, String> amounts(SalaryAssignment row) => {
      'تاریخ اثر': capDate(row.fromDate),
      if (row.salaryStructure.isNotEmpty) 'ساختار حقوق': row.salaryStructure,
      if (conflicting(row))
        'مبلغ': 'نامشخص (تعارض)'
      else ...{
        'حقوق پایه': formatNumber(row.base),
        'حقوق متغیر': formatNumber(row.variable),
        'واحد پول': capText(row.currency.isEmpty ? salary?.currency : row.currency),
      },
    };
    final current = salary?.current;
    final slip = salary?.latestSlip;
    final noCurrentLabel = salary == null
        ? 'وضعیت تخصیص در دسترس نیست'
        : salary!.state == 'not_configured'
            ? 'حقوق و دستمزد راه‌اندازی نشده است'
        : salary!.state == 'unavailable'
            ? 'اطلاعات حقوق در دسترس نیست'
        : salary!.initialAssignmentState == 'draft'
            ? 'پیش‌نویس تخصیص ثبت شده؛ تأیید نشده'
            : salary!.history.isNotEmpty
            ? 'تخصیص ثبت شده؛ هنوز مؤثر نیست'
            : 'تخصیص حقوق ثبت نشده';
    final legacy = <String, String>{
      for (final entry in _benefits.entries)
        if (profile[entry.key] != null && '${profile[entry.key]}'.trim().isNotEmpty)
          entry.value: _valueOf(profile, entry.key),
    };
    final historyEntries = <Widget>[
      for (final assignment in (salary?.history ?? const <SalaryAssignment>[]))
        if (assignment.name != current?.name) ...[
          const SizedBox(height: 10),
          _CategoryCard(
            title: 'سوابق تخصیص حقوق',
            icon: Icons.history,
            color: const Color(0xFFF2485B),
            values: amounts(assignment),
          ),
        ],
      if (legacy.isNotEmpty) ...[
        const SizedBox(height: 10),
        _CategoryCard(
          title: 'مقادیر قدیمی پرونده (نه پرداخت)',
          icon: Icons.history,
          color: const Color(0xFFF2485B),
          values: legacy,
        ),
      ],
      if (slip != null)
        ExpansionTile(title: const Text('فیش حقوقی و اطلاعات پرداخت'), children: [
        const SizedBox(height: 10),
        _CategoryCard(
          title: 'آخرین فیش حقوقی صادرشده',
          icon: Icons.receipt_long_outlined,
          color: const Color(0xFFF2485B),
          values: {
            'دوره': '${capDate(slip.startDate)} تا ${capDate(slip.endDate)}',
            'ناخالص': formatNumber(slip.grossPay),
            'کسورات': formatNumber(slip.totalDeduction),
            'خالص': formatNumber(slip.netPay),
            for (final (index, line) in slip.earnings.indexed)
              'مزایا و دریافتی ${toPersianDigits(index + 1)} ـ ${line.component}': formatNumber(line.amount),
            for (final (index, line) in slip.deductions.indexed)
              'کسورات ${toPersianDigits(index + 1)} ـ ${line.component}': formatNumber(line.amount),
            'پرداخت': 'صدور فیش به معنی تأیید پرداخت نیست.',
          },
        ),
        ]),
    ];
    return Column(children: [
      if (conflictDate != null)
        _CategoryCard(
          title: 'تعارض تخصیص حقوق',
          icon: Icons.warning_amber_rounded,
          color: const Color(0xFFF2485B),
          values: {
            'وضعیت': 'چند تخصیص برای یک تاریخ اثر ثبت شده؛ مبلغ تعیین نمی‌شود.',
            for (final (index, row) in salary!.conflicts.indexed)
              'سند ${toPersianDigits(index + 1)}':
                  '${capText(row.salaryStructure)} · ${capDate(row.fromDate)}',
          },
        )
      else
        _CategoryCard(
          title: ended ? 'آخرین تخصیص حقوق' : 'حقوق و مزایای فعلی',
          icon: Icons.account_balance_wallet_outlined,
          color: const Color(0xFFF2485B),
          values: {
            if (current == null) 'وضعیت': noCurrentLabel else ...amounts(current),
            if (ended) 'وضعیت همکاری': status.label,
          },
        ),
      ...actions,
      if (repository != null && employeeId.isNotEmpty && company.isNotEmpty)
        _CompensationRecords(
          key: ValueKey((company, employeeId)),
          repository: PersonnelCompensationRepository(repository!.client),
          company: company, employee: employeeId,
          historyEntries: historyEntries,
        )
      else
        ExpansionTile(title: const Text('سوابق تغییر حقوق و مزایا'), children: historyEntries),
    ]);
  }
}
