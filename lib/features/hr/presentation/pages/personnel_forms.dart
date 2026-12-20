part of 'personnel_page.dart';

const _extendedProfileFields = {
  'company_email',
  'reports_to',
  'final_confirmation_date',
  'contract_end_date',
  'notice_number_of_days',
};

const _profileGroups = {
  'اطلاعات اصلی': [
    'display_name',
    'alias_name',
    'national_id',
    'birth_date',
    'employee_gender',
    'father_name',
    'birth_certificate_number',
    'birth_certificate_issue_place',
    'marital_status',
    'blood_group',
    'nationality',
    'birth_place',
  ],
  'حقوق و مزایا': [
    'base_salary',
    'housing_allowance',
    'transport_allowance',
    'other_allowances',
    'deductions',
    'net_salary'
  ],
  'راه‌های ارتباطی': ['mobile', 'phone', 'email', 'company_email'],
  'تماس اضطراری': [
    'emergency_contact_name',
    'emergency_phone',
    'emergency_relation'
  ],
  'آدرس و موقعیت': ['province', 'residence_country', 'city', 'postal_code', 'address_line'],
  'اطلاعات سازمانی': [
    'job_title',
    'department',
    'date_of_joining',
    'employment_type',
    'reports_to',
    'final_confirmation_date',
    'contract_end_date',
    'notice_number_of_days',
  ],
};
const _genderOptions = {'Male': 'مرد', 'Female': 'زن', 'Other': 'سایر'};
const _maritalOptions = {
  'Single': 'مجرد',
  'Married': 'متأهل',
  'Divorced': 'مطلقه',
  'Widowed': 'همسر فوت‌شده'
};
const _recordLabels = {
  'title': 'عنوان',
  'date': 'تاریخ',
  'start': 'ساعت ورود',
  'end': 'ساعت خروج',
  'score': 'امتیاز هدف از ۱۰۰',
  'appraisal_cycle': 'دوره ارزیابی',
  'notes': 'توضیحات'
};

String _recordTitle(String kind) =>
    kind == 'all' ? 'سوابق و فعالیت‌ها' : personnelRecordKindLabel(kind);
IconData _recordIcon(String kind) => switch (kind) {
      'attendance' => Icons.event_available_outlined,
      'evaluation' => Icons.star_border_rounded,
      'photo' => Icons.photo_outlined,
      'document' => Icons.description_outlined,
      _ => Icons.history_rounded,
    };
Color _recordColor(String kind) => switch (kind) {
      'attendance' => const Color(0xFF04B985),
      'evaluation' => const Color(0xFFFFA42A),
      'photo' => const Color(0xFF8A52FA),
      _ => _blue,
    };

class _HrSummary extends StatelessWidget {
  const _HrSummary(
      {required this.title,
      required this.subtitle,
      required this.icon,
      this.color = _blue});
  final String title, subtitle;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: color.withValues(alpha: .055),
          border: Border.all(color: color.withValues(alpha: .13)),
          borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: color.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 28)),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(
                  color: _ink, fontSize: 15, fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          Text(subtitle,
              style: const TextStyle(color: Color(0xFF8392B8), fontSize: 11)),
        ])),
      ]));
}

class _HrInfoCard extends StatelessWidget {
  const _HrInfoCard({required this.title, required this.values, this.personal = false});
  final String title;
  final Map<String, String> values;
  final bool personal;
  IconData get icon => switch (title) {
        'اطلاعات اصلی' || 'اطلاعات فردی' => Icons.person_outline_rounded,
        'راه‌های ارتباطی' => Icons.call_outlined,
        'آدرس و موقعیت' => Icons.location_on_outlined,
        'تماس اضطراری' => Icons.contact_phone_outlined,
        'اطلاعات سازمانی' || 'جایگاه سازمانی' || 'اطلاعات سازمانی فعلی' => Icons.apartment_outlined,
        'اطلاعات استخدامی' => Icons.work_outline_rounded,
        'وضعیت همکاری' => Icons.check_circle_outline_rounded,
        'اطلاعات تکمیلی' => Icons.info_outline_rounded,
        _ => Icons.description_outlined,
      };
  Color get accent => personal ? _personalAccent(title) : _blue;
  @override
  Widget build(BuildContext context) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, color: accent, size: 21),
          const SizedBox(width: 8),
          Text(title,
              style: const TextStyle(
                  color: _ink, fontWeight: FontWeight.w900, fontSize: 12)),
        ]),
        const SizedBox(height: 8),
        if (personal)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
                color: _canvas, borderRadius: BorderRadius.circular(8)),
            child: Column(children: [
              for (final (index, entry) in values.entries.indexed) ...[
                if (index > 0) const Divider(height: 1, color: _line),
                IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Text(entry.key, style: const TextStyle(
                        color: Color(0xFF536B8D), fontSize: 12)),
                    )),
                    const VerticalDivider(width: 14, color: _line, indent: 8, endIndent: 8),
                    Expanded(child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: SelectableText(entry.value,
                        textDirection: capIsLtr(entry.value) ? TextDirection.ltr : TextDirection.rtl,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: _ink, fontSize: 12, fontWeight: FontWeight.w700)),
                    )),
                  ]),
                ),
              ],
            ]),
          )
        else for (final entry in values.entries.indexed)
          Column(children: [
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                          flex: 2,
                          child: Text(entry.$2.key,
                              style: const TextStyle(
                                  color: Color(0xFF8392B8), fontSize: 11))),
                      const SizedBox(width: 12),
                      Expanded(
                          flex: 3,
                          child: SelectableText(entry.$2.value,
                              textAlign: TextAlign.end,
                              style: const TextStyle(
                                  color: _ink,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700))),
                    ])),
            if (entry.$1 < values.length - 1)
              const Divider(height: 1, color: _line),
          ]),
      ]));
}

Color _personalAccent(String title) => switch (title) {
      'اطلاعات استخدامی' => const Color(0xFF087B5A),
      'راه‌های ارتباطی' => const Color(0xFF087B5A),
      'تماس اضطراری' => const Color(0xFFA65D17),
      'آدرس و موقعیت' => const Color(0xFF7855C2),
      _ => _blue,
    };

class _ProfileDetailHero extends StatelessWidget {
  const _ProfileDetailHero({required this.profile, required this.repository});
  final Map<String, dynamic> profile;
  final PersonnelRepository repository;
  @override
  Widget build(BuildContext context) => Container(
      constraints: const BoxConstraints(minHeight: 156),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
          gradient: const LinearGradient(
              colors: [Color(0xFF244D78), Color(0xFF6F94A9)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFB9D8E8))),
      child: Row(children: [
        ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: _PersonnelPhoto(
                recordId: profile['photo_record'] as String?,
                repository: repository,
                size: 140)),
        const SizedBox(width: 12),
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: _collaborationStatus(profile),
                  )),
              const SizedBox(height: 10),
              Text(_valueOf(profile, 'display_name'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w900)),
              Text(_valueOf(profile, 'job_title'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 11)),
              Text(_valueOf(profile, 'department'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(color: Color(0xFFDDEBFF), fontSize: 10)),
            ])),
      ]));
}

class _HrActionBar extends StatelessWidget {
  const _HrActionBar(
      {required this.label, required this.icon, required this.onPressed});
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => SafeArea(
      top: false,
      child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: _line))),
          child: FilledButton.icon(
              onPressed: onPressed,
              icon: Icon(icon, size: 18),
              label: Text(label),
              style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12))))));
}

class _PersonnelInfoSection extends StatelessWidget {
  const _PersonnelInfoSection(
      {required this.title,
      required this.icon,
      required this.color,
      required this.onTap});
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(13),
              child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: _line)),
                  child: Row(children: [
                    Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                            color: color.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(10)),
                        child: Icon(icon, color: color, size: 22)),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(title,
                            style: const TextStyle(
                                color: _ink,
                                fontSize: 12,
                                fontWeight: FontWeight.w800))),
                    const Icon(Icons.chevron_left_rounded,
                        color: Color(0xFF6680A8), size: 22),
                  ])))));
}

class _PersonnelCategoryPage extends StatefulWidget {
  const _PersonnelCategoryPage(
      {required this.category,
      required this.profile,
      required this.repository,
      required this.canEdit,
      this.snapshotFile,
      this.fileRepository});
  final String category;
  final Map<String, dynamic> profile;
  final PersonnelRepository repository;
  final PersonnelFileRepository? fileRepository;
  final PersonnelFile? snapshotFile;
  final bool canEdit;
  @override
  State<_PersonnelCategoryPage> createState() => _PersonnelCategoryPageState();
}

typedef _CategorySnapshot = ({Map<String, dynamic> detail, PersonnelFile? file});

class _PersonnelCategoryPageState extends State<_PersonnelCategoryPage> {
  late Future<_CategorySnapshot> future = _loadData();

  Future<_CategorySnapshot> _loadData() async {
    final id = '${widget.profile['id']}';
    final file = widget.snapshotFile ?? await loadPersonnelFile(
      id: id,
      repository: widget.repository,
      fileRepository: widget.fileRepository,
    );
    final detail = widget.snapshotFile != null
        ? widget.snapshotFile!.displayDetail
        : file != null && file.detail.isNotEmpty
        ? file.detail
        : await widget.repository.detail(id);
    return (detail: detail, file: file);
  }

  void _reload() {
    final next = _loadData();
    setState(() {
      future = next;
    });
  }

  String get title => switch (widget.category) {
        'employment' => 'اطلاعات استخدامی',
        'contracts' => 'قراردادها',
        _ => 'حقوق و مزایا',
      };

  Map<String, String> _categoryEditLabels(
      Map<String, dynamic>? data, PersonnelFile? file) => switch (widget.category) {
    'employment' => _employmentEdit,
    'contracts' when file?.contracts.isEmpty == true &&
        '${(data?['profile'] as Map?)?['contract_end_date'] ?? ''}'.isNotEmpty =>
      _legacyContractEdit,
    _ => const {},
  };

  Future<void> _editCategory(Map<String, dynamic> data, Map<String, String> labels) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(
      builder: (_) => _ProfileEditor(
        title: title, labels: labels,
        profile: Map<String, dynamic>.from(data['profile'] as Map),
        revision: '${data['revision']}', repository: widget.repository,
      ),
    ));
    if (mounted && saved == true) _reload();
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          backgroundColor: _canvas,
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(54),
            child: FutureBuilder<_CategorySnapshot>(
              future: future,
              builder: (context, snapshot) {
                final data = snapshot.data?.detail;
                final labels = _categoryEditLabels(data, snapshot.data?.file);
                return _personnelHeader(context, title,
                    onEdit: labels.isNotEmpty && widget.canEdit &&
                            snapshot.connectionState == ConnectionState.done &&
                            data?['can_edit'] == true
                        ? () => _editCategory(data!, labels)
                        : null);
              },
            ),
          ),
          body: FutureBuilder<_CategorySnapshot>(
              future: future,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                      child: TextButton(
                          onPressed: _reload,
                          child: const Text(
                              'دریافت اطلاعات ناموفق؛ تلاش دوباره')));
                }
                if (snapshot.connectionState == ConnectionState.waiting ||
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final data = snapshot.data!.detail;
                final file = snapshot.data!.file;
                final profile =
                    Map<String, dynamic>.from(data['profile'] as Map);
                final linked = profile['needs_employee_details'] != true;
                return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                    children: [
                      _ProfileDetailHero(
                          profile: profile, repository: widget.repository),
                      const SizedBox(height: 10),
                      _ProfileMetricStrip(profile: profile, file: file),
                      const SizedBox(height: 12),
                      if (widget.category == 'employment') ...[
                        _EmploymentCategory(profile: profile, file: file),
                        PersonnelPromotionSlot(
                          profileId: '${profile['id']}',
                          canEdit: widget.canEdit && data['can_edit'] == true && profile['needs_employee_details'] != true,
                          personnel: widget.repository, profile: profile,
                          repository: widget.fileRepository, employmentOnly: true,
                          onPromoted: _reload,
                        ),
                      ],
                      if (widget.category == 'contracts') ...[
                        if ('${profile['contract_end_date'] ?? ''}'.isNotEmpty &&
                            file != null && file.contracts.isEmpty)
                          Text('پایان قرارداد ثبت‌شده در پرونده: ${_valueOf(profile, 'contract_end_date')}'),
                        if (!linked) ...[
                          const Text('قراردادی ثبت نشده است. برای ثبت قرارداد، ابتدا اطلاعات استخدامی را تکمیل کنید.'),
                        ],
                        if (linked && widget.fileRepository != null && file != null && file.raw['legacy_source'] != true)
                          PersonnelContractsSlot(
                              file: file,
                              profileId: '${widget.profile['id']}',
                              profile: profile,
                              personnel: widget.repository,
                              canEdit: widget.canEdit && data['can_edit'] == true &&
                                  profile['needs_employee_details'] != true,
                              repository: widget.fileRepository,
                              onRefresh: () async => _reload())
                        else if (linked)
                          const Text('اطلاعات قرارداد از سرور در دسترس نیست.'),
                      ],
                      if (widget.category == 'benefits') ...[
                        if (!linked)
                          const Text('برای ثبت حقوق و مزایا، ابتدا اطلاعات استخدامی را تکمیل کنید.')
                        else if (file == null)
                          const Text('اطلاعات حقوق در دسترس نیست.')
                        else ...[
                          _BenefitsCategory(profile: profile, salary: file.salary),
                          if (widget.canEdit && data['offline'] != true &&
                              file.salary.initialAssignmentState == 'available' &&
                              file.header.linked && (file.header.employeeCode ?? '').isNotEmpty &&
                              widget.fileRepository != null)
                            OutlinedButton(
                              onPressed: () async {
                                final saved = await showDialog<bool>(
                                    context: context,
                                    builder: (_) => _InitialSalaryDraft(
                                        repository: widget.fileRepository!,
                                        company: file.header.company,
                                        employee: file.header.employeeCode!));
                                if (mounted && saved == true) _reload();
                              },
                              child: const Text('تخصیص اولیه حقوق'),
                            ),
                          if (widget.canEdit && data['offline'] != true &&
                              '${profile['company'] ?? ''}'.isNotEmpty)
                            FutureBuilder<Capabilities>(
                              future: capabilitiesOf(context),
                              builder: (context, snapshot) {
                                final caps = snapshot.data;
                                if (caps?.canReadSalaryOrders != true) {
                                  return const SizedBox.shrink();
                                }
                                return OutlinedButton(
                                  onPressed: () async {
                                    await Navigator.of(context).push(MaterialPageRoute<void>(
                                      builder: (_) => SalaryChangeOrdersPage(
                                        company: '${profile['company']}',
                                        canIssue: caps!.canManageSalaryTemplates,
                                        canExecutePayroll: caps.canSeeAccounting,
                                      ),
                                    ));
                                    if (mounted) _reload();
                                  },
                                  child: const Text('احکام تغییر حقوق و مزایا'),
                                );
                              },
                            ),
                        ],
                      ],
                    ]);
              })));
}

class _EmploymentCategory extends StatelessWidget {
  const _EmploymentCategory({required this.profile, this.file});
  final Map<String, dynamic> profile;
  final PersonnelFile? file;
  @override
  Widget build(BuildContext context) {
    final employment = file?.employment;
    final ended = const {'Left', 'Retired'}.contains(
        employment?.status.isNotEmpty == true ? employment!.status : profile['employee_status']);
    final scheduled = employment?.scheduledConfirmationDate ?? '';
    final confirmed = employment?.finalConfirmationDate ?? '';
    final notice = '${profile['notice_number_of_days'] ?? ''}'.trim();
    return Column(children: [
        _HrInfoCard(
            title: 'اطلاعات استخدامی',
            personal: true,
            values: {
              'نوع همکاری': _valueOf(profile, 'employment_type', capEmpty),
              'تاریخ شروع همکاری': _valueOf(profile, 'date_of_joining', capEmpty),
              'سابقه همکاری': file == null ? capEmpty : serviceLengthLabel(file!),
              'وضعیت دوره آزمایشی': confirmed.isNotEmpty
                  ? 'تاریخ تأیید ثبت شده' : scheduled.isNotEmpty ? 'تاریخ برنامه‌ریزی‌شده' : capEmpty,
              'پایان دوره آزمایشی': confirmed.isNotEmpty
                  ? capDate(confirmed)
                  : scheduled.isNotEmpty ? capDate(scheduled)
                  : _valueOf(profile, 'final_confirmation_date', capEmpty),
              'مهلت اعلام قطع همکاری': notice.isEmpty ? capEmpty : '${toPersianDigits(notice)} روز',
            }),
        _HrInfoCard(
            title: 'وضعیت همکاری',
            personal: true,
            values: {
              'وضعیت': PersonnelState.collaborationLabel(
                  employment?.status.isNotEmpty == true
                      ? employment!.status : PersonnelState.collaborationOf(profile)),
              'آخرین تغییر وضعیت': capDate(employment?.statusChangedAt ?? ''),
              if (ended || employment?.relievingDate.isNotEmpty == true)
                (ended ? 'تاریخ پایان همکاری' : 'تاریخ برنامه‌ریزی‌شدهٔ پایان'): capDate(employment?.relievingDate ?? ''),
              if (ended)
                'علت پایان همکاری': capText(employment?.relievingReason),
              if (ended || employment?.settlementState.isNotEmpty == true)
                'وضعیت تسویه‌حساب': switch (employment?.settlementState) {
                  'draft' => 'پیش‌نویس؛ نهایی نشده',
                  'submitted' => 'ثبت نهایی سند؛ پرداخت‌نشده',
                  'paid' => 'پرداخت‌شده',
                  _ => switch (employment?.settlementStatus) {
                    'Pending' => 'در انتظار بررسی',
                    'Unpaid' => 'پرداخت‌نشده',
                    _ => capEmpty,
                  },
                },
            }),
      ]);
  }
}

class _InitialSalaryDraft extends StatefulWidget {
  const _InitialSalaryDraft({required this.repository, required this.company,
    required this.employee});
  final PersonnelFileRepository repository;
  final String company, employee;

  @override
  State<_InitialSalaryDraft> createState() => _InitialSalaryDraftState();
}

class _InitialSalaryDraftState extends State<_InitialSalaryDraft> {
  late Future<Map<String, dynamic>> options =
      widget.repository.initialSalaryOptions(widget.company, widget.employee);
  final date = TextEditingController();
  final base = TextEditingController();
  String? selected, error;
  bool saving = false;

  @override
  void dispose() {
    date.dispose();
    base.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final amount = toLatinDigits(base.text.trim()).replaceAll(RegExp(r'[,٬]'), '');
    if (selected == null || date.text.isEmpty || !RegExp(r'^\d+(\.\d+)?$').hasMatch(amount)) {
      setState(() => error = 'ساختار حقوق، تاریخ اثر و مبلغ پایهٔ معتبر را وارد کنید.');
      return;
    }
    setState(() { saving = true; error = null; });
    try {
      await widget.repository.saveInitialSalaryDraft(
          employee: widget.employee, structure: selected!, date: date.text, base: amount);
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
                options = widget.repository.initialSalaryOptions(widget.company, widget.employee);
              })),
            if (data != null && structures.isEmpty)
              const Text('ساختار حقوق فعال و تأییدشده برای این دفتر در دسترس نیست.'),
            if (structures.isNotEmpty) ...[
              const Text('این ثبت فقط پیش‌نویس است. تأیید در HRMS انجام می‌شود.'),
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
                onChanged: (value) => setState(() => selected = value),
              ),
              AsoudFormDateField(controller: date, required: true,
                  label: 'تاریخ اثر', enabled: !saving),
              if (data?['minimum_date'] case final String minimum)
                Text('شروع همکاری: ${capDate(minimum)}'),
              AppTextField(controller: base, label: 'حقوق پایه', required: true,
                  enabled: !saving, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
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
  const _BenefitsCategory({required this.profile, this.salary});
  final Map<String, dynamic> profile;
  final SalarySummary? salary;
  @override
  Widget build(BuildContext context) {
    if (salary?.visible == false) return const Text('مجوز مشاهده اطلاعات حقوق را ندارید.');
    final current = salary?.current;
    final slip = salary?.latestSlip;
    final noCurrentLabel = salary == null
        ? 'وضعیت تخصیص در دسترس نیست'
        : salary!.initialAssignmentState == 'draft'
            ? 'پیش‌نویس تخصیص ثبت شده؛ تأیید نشده'
            : salary!.history.isNotEmpty
            ? 'تخصیص ثبت شده؛ هنوز مؤثر نیست'
            : 'تخصیص حقوق ثبت نشده';
    final legacy = <String, String>{
      for (final entry in _benefits.entries)
        if ('${profile[entry.key] ?? ''}'.trim().isNotEmpty)
          entry.value: _valueOf(profile, entry.key),
    };
    return Column(children: [
      _CategoryCard(
        title: 'ساختار حقوق مؤثر',
        icon: Icons.account_balance_wallet_outlined,
        color: const Color(0xFFF2485B),
        values: current == null ? {'وضعیت': noCurrentLabel} : {
          'تاریخ اثر': capDate(current.fromDate),
          'حقوق پایه': formatNumber(current.base),
          'حقوق متغیر': formatNumber(current.variable),
          'واحد پول': capText(current.currency),
        },
      ),
      if (slip != null) ...[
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
      ],
      for (final assignment in (salary?.history ?? const <SalaryAssignment>[]))
        if (assignment.name != current?.name) ...[
          const SizedBox(height: 10),
          _CategoryCard(
            title: 'سوابق تخصیص حقوق',
            icon: Icons.history,
            color: const Color(0xFFF2485B),
            values: {
              'تاریخ اثر': capDate(assignment.fromDate),
              'حقوق پایه': formatNumber(assignment.base),
              'حقوق متغیر': formatNumber(assignment.variable),
              'واحد پول': capText(assignment.currency),
            },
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
    ]);
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard(
      {required this.title,
      required this.icon,
      required this.color,
      required this.values});
  final String title;
  final IconData icon;
  final Color color;
  final Map<String, String> values;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 8),
          Expanded(
              child: Text(title,
                  style: const TextStyle(
                      color: _ink, fontSize: 13, fontWeight: FontWeight.w900))),
        ]),
        const SizedBox(height: 7),
        for (final entry in values.entries)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(children: [
                Expanded(
                    child: Text(entry.key,
                        style: const TextStyle(
                            color: Color(0xFF8392B8), fontSize: 10))),
                Expanded(
                    child: Text(entry.value,
                        textAlign: TextAlign.left,
                        style: const TextStyle(
                            color: _ink,
                            fontSize: 11,
                            fontWeight: FontWeight.w800))),
              ])),
      ]));
}


class _ProfileFields extends StatefulWidget {
  const _ProfileFields(
      {required this.title,
      required this.labels,
      required this.profile,
      required this.canEdit,
      required this.revision,
      required this.repository,
      this.fileRepository});
  final String title, revision;
  final Map<String, String> labels;
  final Map<String, dynamic> profile;
  final bool canEdit;
  final PersonnelRepository repository;
  final PersonnelFileRepository? fileRepository;
  @override
  State<_ProfileFields> createState() => _ProfileFieldsState();
}

class _ProfileFieldsState extends State<_ProfileFields> {
  late Map<String, dynamic> profile = widget.profile;
  late String revision = widget.revision;
  late bool canEdit = widget.canEdit;
  bool loading = false;
  String? error;
  bool get personal => widget.labels.containsKey('display_name');
  bool get organization => widget.labels.containsKey('department') && !personal;
  bool visibleField(String key) =>
      widget.labels.containsKey(key) &&
      (key == 'reports_to' ||
          !_extendedProfileFields.contains(key) ||
          profile.containsKey(key));
  Future<void> edit() async {
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => _ProfileEditor(
                title: widget.title,
                labels: widget.labels,
                profile: profile,
                revision: revision,
                repository: widget.repository)));
    if (saved == true && mounted) await reloadProfile();
  }

  Future<void> reloadProfile() async {
    setState(() {
      loading = true;
      error = null;
      canEdit = false;
    });
    try {
      final id = '${profile['id']}';
      final fileRepository = widget.fileRepository;
      final file = await loadPersonnelFile(
          id: id, repository: widget.repository, fileRepository: fileRepository);
      final data = file != null && file.detail.isNotEmpty
          ? file.detail
          : await widget.repository.detail(id);
      if (!mounted) return;
      setState(() {
        profile = Map<String, dynamic>.from(data['profile'] as Map);
        revision = '${data['revision']}';
        canEdit = widget.canEdit && data['can_edit'] == true;
      });
    } catch (_) {
      if (mounted) {
        setState(() => error =
            'اطلاعات ذخیره شد؛ برای دریافت نسخه تازه، صفحه را دوباره باز کنید.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          backgroundColor: _canvas,
          appBar: _personnelHeader(context, widget.title,
              onEdit: !loading && canEdit
                  ? edit : null),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            _ProfileDetailHero(profile: profile, repository: widget.repository),
            const SizedBox(height: 10),
            _ProfileMetricStrip(profile: profile),
            const SizedBox(height: 12),
            if (loading) const LinearProgressIndicator(),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
            if (organization)
              _HrInfoCard(title: 'اطلاعات سازمانی', personal: true, values: {
                'سازمان': capText(profile['organization_label']?.toString()),
                'دفتر کار': capText(profile['office_label']?.toString()),
                'واحد سازمانی': _valueOf(profile, 'department', capEmpty),
                'عنوان شغلی': _valueOf(profile, 'job_title', capEmpty),
                'جایگاه سازمانی': capText(profile['position_label']?.toString()),
                'مدیر مستقیم': capText(profile['reports_to_label']?.toString(),
                    fallback: 'تخصیص نیافته'),
                'روش تعیین مدیر': switch (profile['manager_mode']) {
                  'automatic' => 'خودکار از چارت',
                  'manual' => 'انتخاب دستی',
                  _ => 'ثبت نشده',
                },
                'تاریخ تخصیص': capDate('${profile['assignment_date'] ?? ''}'),
              })
            else for (final group in _profileGroups.entries)
              if (group.value.any(visibleField))
                _HrInfoCard(title: group.key, personal: personal, values: {
                  for (final key in group.value.where(visibleField))
                    widget.labels[key]!: key == 'employee_gender'
                        ? (_genderOptions[profile[key]] ??
                            _valueOf(profile, key))
                        : _valueOf(profile, key, personal ? capEmpty : '—'),
                  if (personal && group.key == 'آدرس و موقعیت')
                    'موقعیت مکانی': profile['latitude'] != null && profile['longitude'] != null
                        ? '${profile['latitude']}, ${profile['longitude']}'
                        : capEmpty,
                }),
            if (organization)
              PersonnelPromotionSlot(
                profileId: '${profile['id']}',
                profile: profile,
                canEdit: canEdit && !loading && profile['needs_employee_details'] != true,
                personnel: widget.repository,
                repository: widget.fileRepository,
                onPromoted: reloadProfile,
              ),
          ])));
}

class _ProfileMetricStrip extends StatelessWidget {
  const _ProfileMetricStrip({required this.profile, this.file});
  final Map<String, dynamic> profile;
  final PersonnelFile? file;
  @override
  Widget build(BuildContext context) {
    final service = profile['service_length'];
    final tenure = service is Map
        ? ServiceLength.fromJson(Map<String, dynamic>.from(service)).label
        : file == null ? capEmpty : serviceLengthLabel(file!);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: _line)),
      child: Row(textDirection: TextDirection.rtl, children: [
        _ProfileMetric(
            icon: Icons.verified_outlined,
            title: _valueOf(profile, 'employment_type', capEmpty),
            subtitle: 'نوع همکاری'),
        _ProfileMetric(
            icon: Icons.calendar_month_outlined,
            title: tenure,
            subtitle: 'سابقه همکاری'),
        _ProfileMetric(
            icon: Icons.badge_outlined,
            title: _valueOf(profile, 'employee_code'),
            subtitle: 'کد پرسنلی'),
      ]));
  }
}

class _PersonnelEditorHeading extends StatelessWidget {
  const _PersonnelEditorHeading(this.profile, this.repository);
  final Map<String, dynamic> profile;
  final PersonnelRepository repository;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(children: [
          _ProfileDetailHero(profile: profile, repository: repository),
          const SizedBox(height: 10),
          _ProfileMetricStrip(profile: profile),
        ]),
      );
}

const _salaryInputs = [
  'base_salary',
  'housing_allowance',
  'transport_allowance',
  'other_allowances',
  'deductions',
];

String _plainAmount(String input) =>
    toLatinDigits(input).replaceAll(RegExp(r'[,٬\s]'), '').replaceAll('٫', '.');

String _salaryDisplay(String raw, bool persian) {
  final display = formatNumber(raw);
  return persian
      ? display
      : toLatinDigits(display).replaceAll('٬', ',').replaceAll('٫', '.');
}

class _PersonnelAmountFormatter extends TextInputFormatter {
  const _PersonnelAmountFormatter(this.persian);
  final bool persian;
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.composing.isValid && !newValue.composing.isCollapsed) {
      return newValue;
    }
    final raw = _plainAmount(newValue.text);
    if (!RegExp(r'^\d{0,16}(\.\d{0,2})?$').hasMatch(raw)) return oldValue;
    final text = _salaryDisplay(raw, persian);
    if (newValue.selection.end == newValue.text.length) {
      return TextEditingValue(
          text: text, selection: TextSelection.collapsed(offset: text.length));
    }
    final end = newValue.selection.end.clamp(0, newValue.text.length);
    final remaining = _plainAmount(newValue.text.substring(end)).length;
    var caret = text.length;
    while (
        caret > 0 && _plainAmount(text.substring(caret)).length < remaining) {
      caret--;
    }
    return TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: caret));
  }
}

class _ProfileEditor extends StatefulWidget {
  const _ProfileEditor(
      {required this.title,
      required this.labels,
      required this.profile,
      required this.revision,
      required this.repository});
  final String title, revision;
  final Map<String, String> labels;
  final Map<String, dynamic> profile;
  final PersonnelRepository repository;
  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<_ProfileEditor> {
  final formKey = GlobalKey<FormState>();
  bool get personal => widget.labels.containsKey('display_name');
  bool get wages => widget.labels.containsKey('net_salary');
  bool get personalOnly => personal && !widget.labels.containsKey('department');
  bool get organizationOnly => !personal && widget.labels.containsKey('department');
  bool get employmentOnly => !personal && !organizationOnly && widget.labels.containsKey('employment_type');
  bool get chartManaged => organizationOnly && widget.profile['chart_managed'] == true;
  bool get confirmDiscard => personalOnly || organizationOnly || employmentOnly;
  bool get needsEmployee =>
      widget.profile['needs_employee_details'] == true &&
      !widget.repository.localDemo;
  bool _hasField(String key) =>
      widget.labels.containsKey(key) &&
      (!chartManaged || (key != 'department' && key != 'job_title')) &&
      (!const {'nationality', 'birth_place', 'residence_country'}.contains(key) ||
          widget.profile.containsKey(key)) &&
      (!needsEmployee ||
          !const {'marital_status', 'blood_group', 'emergency_contact_name',
            'emergency_phone', 'emergency_relation'}.contains(key) ||
          widget.profile.containsKey(key)) &&
      (!needsEmployee || !_extendedProfileFields.contains(key));
  bool persianDigits = true;
  late final nameParts = _valueOf(widget.profile, 'display_name')
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty && part != '—')
      .toList();
  String _initialName(String key) {
    final first = '${widget.profile['first_name'] ?? ''}'.trim();
    final last = '${widget.profile['last_name'] ?? ''}'.trim();
    if (first.isNotEmpty && (last.isNotEmpty || first != nameParts.join(' '))) {
      return key == 'first_name' ? first : last;
    }
    return key == 'first_name'
        ? (nameParts.firstOrNull ?? '')
        : nameParts.skip(1).join(' ');
  }

  late final fields = {
    for (final key in widget.labels.keys)
      if (key != 'display_name')
        key: TextEditingController(
            text: financialPersonnelFields.contains(key)
                ? _salaryDisplay('${widget.profile[key] ?? ''}', true)
                : '${widget.profile[key] ?? ''}'),
    if (personal) ...{
      'first_name': TextEditingController(text: _initialName('first_name')),
      'last_name': TextEditingController(text: _initialName('last_name')),
    },
  };
  late final initial = fields.map((key, value) => MapEntry(key, value.text));
  bool saving = false;
  Map<String, dynamic> linkOptions = {};
  bool loadingOptions = false;

  @override
  void initState() {
    super.initState();
    // Capture the API values before the first keystroke, not on submit.
    for (final key in initial.keys) {
      if (_salaryInputs.contains(key)) fields[key]!.addListener(_refreshNet);
    }
    if (wages) _refreshNet();
    if (!widget.repository.localDemo &&
        ['department', 'job_title', 'employment_type', 'reports_to',
          'employee_gender', 'marital_status', 'blood_group', 'nationality', 'residence_country']
            .any(widget.labels.containsKey)) {
      loadOptions();
    }
  }

  Future<void> loadOptions() async {
    setState(() => loadingOptions = true);
    try {
      final result =
          await widget.repository.profileOptions('${widget.profile['id']}');
      if (mounted) setState(() => linkOptions = result);
    } catch (_) {
      if (mounted) {
        setState(() => error =
            'دریافت فهرست اطلاعات پایه ممکن نشد؛ دوباره فرم را باز کنید.');
      }
    } finally {
      if (mounted) setState(() => loadingOptions = false);
    }
  }

  String? error;
  num get _net => _salaryInputs.indexed.fold<num>(0, (total, item) {
        final amount = num.tryParse(_plainAmount(fields[item.$2]!.text)) ?? 0;
        return total + (item.$1 == 4 ? -amount : amount);
      });

  void _refreshNet() {
    final whole = _net;
    fields['net_salary']!.text = _salaryDisplay(
      _salaryInputs.every((key) => fields[key]!.text.isEmpty)
          ? ''
          : whole == whole.roundToDouble()
              ? whole.toInt().toString()
              : whole.toStringAsFixed(2),
      persianDigits,
    );
  }

  void _digits(bool persian) {
    setState(() {
      persianDigits = persian;
      for (final key in _salaryInputs) {
        fields[key]!.text =
            _salaryDisplay(_plainAmount(fields[key]!.text), persian);
      }
      _refreshNet();
    });
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    if (!formKey.currentState!.validate()) {
      setState(() => error = 'فیلدهای مشخص‌شده در بخش‌های فرم را بررسی کنید.');
      return;
    }
    const emergency = ['emergency_contact_name', 'emergency_phone', 'emergency_relation'];
    String contactValue(String key) => fields[key]?.text.trim() ?? '';
    if (personalOnly &&
        emergency.any((key) => contactValue(key) != (initial[key]?.trim() ?? '')) &&
        emergency.any((key) => contactValue(key).isNotEmpty) &&
        emergency.take(2).any((key) => contactValue(key).isEmpty)) {
      setState(() => error = 'برای تماس اضطراری، نام شخص و شماره تماس را با هم وارد کنید.');
      return;
    }
    if (wages && _net < 0) {
      setState(
          () => error = 'کسورات نباید از مجموع حقوق پایه و مزایا بیشتر باشد.');
      return;
    }
    final birth = DateTime.tryParse(fields['birth_date']?.text ?? '');
    if (birth != null &&
        birth.isAfter(DateTime.now()) &&
        fields['birth_date']?.text != initial['birth_date']) {
      setState(() => error = 'تاریخ تولد نمی‌تواند در آینده باشد.');
      return;
    }
    final changes = <String, dynamic>{};
    for (final entry in fields.entries) {
      if (financialPersonnelFields.contains(entry.key) ||
          entry.key == 'first_name' ||
          entry.key == 'last_name') {
        continue;
      }
      if (entry.value.text.trim() != initial[entry.key]?.trim()) {
        changes[entry.key] = const {
          'national_id',
          'birth_certificate_number',
          'mobile',
          'phone',
          'emergency_phone',
          'postal_code',
          'notice_number_of_days',
        }.contains(entry.key)
            ? toLatinDigits(entry.value.text.trim())
            : entry.value.text.trim();
      }
    }
    if (personal &&
        ['first_name', 'last_name']
            .any((key) => fields[key]!.text.trim() != initial[key]?.trim())) {
      for (final key in ['first_name', 'last_name']) {
        changes[key] = fields[key]!.text.trim();
      }
      changes['display_name'] =
          "${changes['first_name']} ${changes['last_name']}";
    }
    if (wages &&
        _salaryInputs.any((key) =>
            _plainAmount(fields[key]!.text) != _plainAmount(initial[key]!))) {
      for (final key in [..._salaryInputs, 'net_salary']) {
        changes[key] = _plainAmount(fields[key]!.text);
      }
    }
    if (changes.isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final result = await widget.repository
          .update('${widget.profile['id']}', changes, widget.revision);
      if (mounted &&
          (result['offline'] == true || result['pending_sync'] == true)) {
        await showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
                  content: const Text(
                      'ذخیره روی گوشی انجام شد و هنوز به سرور ارسال نشده است'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('باشه')),
                  ],
                ));
      }
      if (mounted) Navigator.pop(context, true);
    } catch (failure) {
      if (mounted) {
        setState(() {
          saving = false;
          error = failureMessage(failure);
        });
      }
    }
  }

  bool _confirmingCancel = false;
  Future<void> _cancelPersonalEdit() async {
    if (saving || _confirmingCancel) return;
    if (fields.entries.any((item) => item.value.text != initial[item.key])) {
      _confirmingCancel = true;
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('خروج بدون ذخیره؟'),
          content: const Text('تغییرات ثبت‌نشده از بین می‌روند.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false),
                child: const Text('ادامه ویرایش')),
            FilledButton(onPressed: () => Navigator.pop(context, true),
                child: const Text('خروج بدون ذخیره')),
          ],
        ),
      );
      _confirmingCancel = false;
      if (discard != true) return;
    }
    if (mounted) Navigator.pop(context);
  }

  List<Widget> _personalFields(Iterable<String> keys, bool compact) {
    final visible = keys.toSet();
    final groups = switch (keys.first) {
      'display_name' => const [
        ['first_name', 'last_name'], ['alias_name'], ['national_id', 'birth_date'],
        ['employee_gender', 'marital_status'], ['father_name', 'birth_certificate_number'],
        ['nationality', 'blood_group'], ['birth_place', 'birth_certificate_issue_place'],
      ],
      'mobile' => const [['mobile', 'phone'], ['email'], ['company_email']],
      'province' => const [['residence_country', 'province'], ['city', 'postal_code'], ['address_line']],
      _ => [for (final key in keys) [key]],
    };
    return [
      for (final group in groups)
        if (group.where((key) => visible.contains(key) ||
            (visible.contains('display_name') && (key == 'first_name' || key == 'last_name'))).toList()
            case final shown when shown.isNotEmpty)
          if (compact || shown.length == 1) ...shown.map(field)
          else Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12,
            children: [for (final key in shown) Expanded(child: field(key))]),
    ];
  }

  Widget field(String key) {
    final label = key == 'first_name'
        ? 'نام'
        : key == 'last_name'
            ? 'نام خانوادگی'
            : widget.labels[key]!;
    if (!widget.repository.localDemo &&
        ['department', 'job_title', 'employment_type', 'reports_to']
            .contains(key)) {
      final current = fields[key]!.text;
      final options = _personnelLinkOptions(linkOptions, key,
          exclude: key == 'reports_to' ? '${widget.profile['employee_code']}' : null);
      if (organizationOnly && key == 'job_title') {
        final units = linkOptions['job_departments'];
        if (units is Map) {
          options.removeWhere((name, _) {
            final departments = units[name];
            return departments is List && departments.isNotEmpty &&
                !departments.contains(fields['department']?.text);
          });
        }
      }
      return _linkSelect(key, label, {
        if (current.isNotEmpty && !organizationOnly) current: current,
        ...options,
      });
    }
    if (financialPersonnelFields.contains(key)) {
      return Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: AppTextField(
              controller: fields[key]!,
              label: label,
              labelOutside: true,
              enabled: !saving,
              readOnly: key == 'net_salary',
              ltr: true,
              inputFormatters: [_PersonnelAmountFormatter(persianDigits)],
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              validator: (value) {
                if (value == null || value.isEmpty) return null;
                final amount = num.tryParse(_plainAmount(value));
                return amount == null ||
                        !amount.isFinite ||
                        amount < 0 ||
                        amount > 1e15
                    ? 'مبلغ معتبر و غیرمنفی وارد کنید.'
                    : null;
              }));
    }
    if (key == 'employee_gender') {
      if (linkOptions[key] is List) {
        return _linkSelect(key, label, {
          for (final option in (linkOptions[key] as List).whereType<Map>())
            '${option['name']}': _genderOptions[option['name']] ??
                '${option['gender'] ?? option['name']}',
        });
      }
      return _linkSelect(key, label, _genderOptions);
    }
    if (key == 'marital_status' || key == 'blood_group') {
      if (linkOptions[key] is List) {
        return _linkSelect(key, label, {
          for (final option in (linkOptions[key] as List).whereType<String>())
            if (option.trim().isNotEmpty) option: key == 'marital_status'
                ? _maritalOptions[option] ?? option : option,
        });
      }
      return _linkSelect(
          key,
          label,
          key == 'marital_status'
              ? _maritalOptions
              : {
                  for (final group in [
                    'A+',
                    'A-',
                    'B+',
                    'B-',
                    'AB+',
                    'AB-',
                    'O+',
                    'O-'
                  ])
                    group: group,
                });
    }
    if (key == 'nationality' || key == 'residence_country') {
      return _linkSelect(key, label, {
        for (final option in (linkOptions['countries'] as List? ?? const []).whereType<Map>())
          '${option['name']}': '${option['country_name'] ?? option['name']}',
      });
    }
    if (key == 'reports_to') {
      return _linkSelect(key, label, _personnelLinkOptions(linkOptions, key));
    }
    if (key == 'notice_number_of_days') {
      return Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: AppTextField(
              controller: fields[key]!,
              label: label,
              labelOutside: true,
              enabled: !saving,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9۰-۹٠-٩]')),
                LengthLimitingTextInputFormatter(5)
              ],
              validator: (value) {
                if (value == null || value.trim().isEmpty) return null;
                final days = int.tryParse(toLatinDigits(value.trim()));
                return days == null || days < 0
                    ? 'تعداد روز معتبر و غیرمنفی وارد کنید.'
                    : null;
              }));
    }
    if (key == 'employment_type') {
      return _linkSelect(key, label, _personnelLinkOptions(linkOptions, key));
    }
    if (key.endsWith('_date') || key == 'date_of_joining') {
      return AsoudFormDateField(
          controller: fields[key]!,
          label: label,
          enabled: !saving,
          labelOutside: true,
          clearable: key != 'date_of_joining',
          errorText: key == 'birth_date' &&
                  (DateTime.tryParse(fields[key]!.text)
                          ?.isAfter(DateTime.now()) ??
                      false)
              ? 'تاریخ تولد نمی‌تواند در آینده باشد.'
              : null);
    }
    final country = fields['residence_country']?.text.trim() ?? '';
    final iranianAddress = country.isEmpty || country == 'Iran';
    final isPhone = const {'mobile', 'phone', 'emergency_phone'}.contains(key);
    final digitLimit = switch (key) {
      'mobile' || 'phone' || 'emergency_phone' => iranianAddress ? 11 : 16,
      'national_id' => 10,
      'postal_code' when iranianAddress => 10,
      'birth_certificate_number' => 20,
      _ => null,
    };
    return Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: AppTextField(
            controller: fields[key]!,
            label: label,
            labelOutside: true,
            required: key == 'first_name' || key == 'last_name',
            enabled: !saving,
            ltr: digitLimit != null || key == 'email' || key == 'company_email',
            inputFormatters: digitLimit == null
                ? null
                : [
                    FilteringTextInputFormatter.allow(
                      RegExp(isPhone && !iranianAddress ? r'[+0-9۰-۹٠-٩]' : r'[0-9۰-۹٠-٩]'),
                    ),
                    LengthLimitingTextInputFormatter(digitLimit),
                  ],
            maxLines: key == 'address_line' ? 3 : 1,
            keyboardType: ['mobile', 'phone', 'emergency_phone'].contains(key)
                ? TextInputType.phone
                : key == 'email' || key == 'company_email'
                    ? TextInputType.emailAddress
                    : digitLimit != null
                        ? TextInputType.number
                        : key == 'address_line'
                            ? TextInputType.multiline
                            : TextInputType.name,
            validator: (v) {
              final value = (v ?? '').trim();
              if (key == 'first_name' || key == 'last_name') {
                final changed = ['first_name', 'last_name'].any((name) =>
                    fields[name]!.text.trim() != initial[name]?.trim());
                if (!changed) return null;
                if (value.isEmpty) return '$label را وارد کنید.';
                if (value.length > 140 ||
                    RegExp(r'[0-9۰-۹٠-٩]').hasMatch(value)) {
                  return '$label را به‌صورت متن معتبر وارد کنید.';
                }
                return null;
              }
              if (value.isEmpty || value == initial[key]?.trim()) return null;
              final digits = toLatinDigits(value);
              if (isPhone && !iranianAddress &&
                  RegExp(r'^\+[1-9][0-9]{6,14}$').hasMatch(digits)) {
                return null;
              }
              return switch (key) {
                'national_id' => IdentityValidators.nationalId(value),
                'mobile' => RegExp(r'^09[0-9]{9}$').hasMatch(digits)
                    ? null
                    : 'موبایل باید ۱۱ رقم و با ۰۹ شروع شود.',
                'phone' => RegExp(r'^0[1-8][0-9]{9}$').hasMatch(digits)
                    ? null
                    : 'تلفن ثابت باید ۱۱ رقم و با پیش‌شمارهٔ ۰ وارد شود.',
                'emergency_phone' =>
                  RegExp(r'^0[1-9][0-9]{9}$').hasMatch(digits)
                      ? null
                      : 'شمارهٔ تماس اضطراری باید ۱۱ رقم و با ۰ شروع شود.',
                'postal_code' when iranianAddress => RegExp(r'^[0-9]{10}$').hasMatch(digits)
                    ? null
                    : 'کد پستی باید ۱۰ رقم باشد.',
                'email' || 'company_email' => IdentityValidators.email(value),
                'emergency_contact_name' ||
                'emergency_relation' =>
                  value.length > 140 || RegExp(r'[0-9۰-۹٠-٩]').hasMatch(value)
                      ? 'متن معتبر و بدون عدد وارد کنید.'
                      : null,
                _ => null,
              };
            }));
  }

  /// A value box in the shared form language ([AppSelectField]) that keeps its
  /// selection in `fields[key]` exactly as [AsoudFormDropdown] did, so the
  /// saved payloads do not change.
  Widget _linkSelect(String key, String label, Map<String, String> options) {
    final current = fields[key]!.text;
    final savedLabel = widget.profile['${key}_label']?.toString().trim() ?? '';
    final displayValue = options[current] ??
        (current.isNotEmpty &&
                current == widget.profile[key]?.toString() &&
                savedLabel.isNotEmpty
            ? savedLabel
            : current);
    return Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: AppSelectField(
          label: label,
          labelOutside: true,
          value: current,
          displayValue: displayValue,
          hint: 'انتخاب کنید',
          enabled: !saving && !loadingOptions,
          onPick: saving || loadingOptions
              ? null
              : () => showAppOptionSheet(context,
                      title: label,
                      current: current,
                      searchable: organizationOnly,
                      options: [
                        if (current.isNotEmpty)
                          const AppOption('', 'بدون مقدار'),
                        for (final entry in options.entries)
                          AppOption(entry.key, entry.value)
                      ]),
          onChanged: (value) => setState(() {
            fields[key]!.text = value;
            if (organizationOnly && key == 'department') {
              final units = linkOptions['job_departments'];
              final selection = fields['job_title']?.text;
              final departments = units is Map ? units[selection] : null;
              if (departments is List && departments.isNotEmpty && !departments.contains(value)) {
                error = 'جایگاه فعلی برای واحد جدید تعریف نشده است؛ جایگاه را بازبینی کنید.';
              }
            }
          }),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title.startsWith('ویرایش')
        ? widget.title
        : 'ویرایش ${widget.title}';
    final form = AsoudFormPage(
        title: title,
        header: _personnelHeader(context, title),
      keepSectionsMounted: true,
        subtitle: _valueOf(widget.profile, 'display_name'),
        formKey: formKey,
        saving: saving,
        error: error,
        onSave: save,
        onCancel: confirmDiscard ? _cancelPersonalEdit : null,
        children: [
          _PersonnelEditorHeading(widget.profile, widget.repository),
          if (organizationOnly)
            _HrInfoCard(title: 'اطلاعات سازمانی', personal: true, values: {
              'سازمان': capText(widget.profile['organization_label']?.toString()),
              'دفتر کار': capText(widget.profile['office_label']?.toString()),
              if (chartManaged) ...{
                'واحد سازمانی': _valueOf(widget.profile, 'department', capEmpty),
                'جایگاه شغلی': _valueOf(widget.profile, 'job_title', capEmpty),
                'تاریخ تخصیص': capDate('${widget.profile['assignment_date'] ?? ''}'),
              },
            }),
          if (chartManaged)
            TextButton(
              onPressed: saving ? null : () async {
                if (fields.entries.any((item) => item.value.text != initial[item.key])) {
                  setState(() => error =
                      'پیش از ورود به ساختار سازمانی، تغییرات این فرم را ذخیره یا لغو کنید.');
                  return;
                }
                await Navigator.push<void>(context, MaterialPageRoute(
                  builder: (_) => OrganizationPage(company: '${widget.profile['company']}'),
                ));
                if (context.mounted) Navigator.pop(context, true);
              },
              child: const Text('مدیریت انتساب در ساختار سازمانی'),
            ),
          if (needsEmployee &&
              widget.labels.keys.any(_extendedProfileFields.contains))
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                  'برای تکمیل پرونده استخدامی، از «تکمیل پرونده پرسنلی» جنسیت، تاریخ تولد و تاریخ شروع همکاری را ثبت کنید.'),
            ),
          if (wages)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(spacing: 8, children: [
                ChoiceChip(
                    label: const Text('اعداد فارسی'),
                    selected: persianDigits,
                    onSelected: saving ? null : (_) => _digits(true)),
                ChoiceChip(
                    label: const Text('اعداد انگلیسی'),
                    selected: !persianDigits,
                    onSelected: saving ? null : (_) => _digits(false)),
              ]),
            ),
          for (final group in _profileGroups.entries)
            if (group.value.any(_hasField))
              AsoudFormSection(
                  title: group.key,
                  collapsible: false,
                  leading: !personalOnly ? null : Icon(
                    _HrInfoCard(title: group.key, values: const {}, personal: true).icon,
                    color: _personalAccent(group.key), size: 20,
                  ),
                  fieldGap: confirmDiscard ? 12 : 4,
                  children: personalOnly
                      ? _personalFields(group.value.where(_hasField),
                          MediaQuery.sizeOf(context).width < 380 ||
                          MediaQuery.textScalerOf(context).scale(12) > 15)
                      : [
                    for (final key in group.value.where(_hasField))
                      if (key == 'display_name')
                        Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: field('first_name')),
                              const SizedBox(width: 8),
                              Expanded(child: field('last_name')),
                            ])
                      else
                        field(key),
                  ]),
        ]);
    return !confirmDiscard ? form : PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancelPersonalEdit();
      },
      child: form,
    );
  }
}

class _RecordsPage extends StatefulWidget {
  const _RecordsPage(
      {required this.personId,
      required this.kind,
      required this.canEdit,
      required this.repository,
      this.readDetail,
      required this.records});
  final String personId, kind;
  final bool canEdit;
  final PersonnelRepository repository;
  final Future<Map<String, dynamic>> Function()? readDetail;
  final List<Map> records;
  @override
  State<_RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<_RecordsPage> {
  late List<Map> rows = [...widget.records];
  late bool canEdit = widget.canEdit;
  String query = '', filter = 'all';
  String? error;
  bool loading = false;
  Future<void> reload() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final value = await (widget.readDetail?.call() ??
          widget.repository.detail(widget.personId));
      if (!mounted) return;
      setState(() {
        rows = (value['records'] as List).cast<Map>();
        canEdit = widget.canEdit && value['can_edit'] == true;
      });
    } catch (_) {
      if (mounted) {
        setState(() => error = 'دریافت سوابق ممکن نشد؛ دوباره تلاش کنید.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> create() async {
    String? kind = widget.kind;
    if (kind == 'all') {
      kind = await showModalBottomSheet<String>(
          context: context,
          builder: (ctx) => Directionality(
              textDirection: TextDirection.rtl,
              child: SafeArea(
                  child: ListView(shrinkWrap: true, children: [
                const ListTile(
                    title: Text('نوع سابقه جدید',
                        style: TextStyle(fontWeight: FontWeight.w900))),
                for (final e in personnelRecordKindLabels.entries)
                  ListTile(
                      leading:
                          Icon(_recordIcon(e.key), color: _recordColor(e.key)),
                      title: Text(e.value),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: () => Navigator.pop(ctx, e.key)),
              ]))));
    }
    if (kind == null || !mounted) return;
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => _RecordForm(
                personId: widget.personId,
                kind: kind!,
                repository: widget.repository)));
    if (saved == true && mounted) await reload();
  }

  @override
  Widget build(BuildContext context) {
    final items = rows
        .where((r) =>
            (widget.kind == 'all' || r['kind'] == widget.kind) &&
            (filter == 'all' || r['kind'] == filter) &&
            '${r['title']} ${r['record_date']}'.contains(query.trim()))
        .toList()
      ..sort((a, b) => '${b['record_date']}'.compareTo('${a['record_date']}'));
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            backgroundColor: _canvas,
            appBar: _personnelHeader(context, _recordTitle(widget.kind)),
            bottomNavigationBar: canEdit
                ? _HrActionBar(
                    label: 'ثبت مورد جدید',
                    icon: Icons.add,
                    onPressed: loading ? null : create)
                : null,
            body: RefreshIndicator(
                onRefresh: reload,
                child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      _HrSummary(
                          title: _recordTitle(widget.kind),
                          subtitle: formatCount(items.length, 'مورد ثبت‌شده'),
                          icon: _recordIcon(widget.kind),
                          color: _recordColor(widget.kind)),
                      TextField(
                          onChanged: (v) => setState(() => query = v),
                          decoration: const InputDecoration(
                              hintText: 'جستجوی عنوان یا تاریخ',
                              prefixIcon: Icon(Icons.search, color: _blue))),
                      const SizedBox(height: 12),
                      if (widget.kind == 'all')
                        SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(children: [
                              for (final e in {
                                'all': 'همه',
                                ...personnelRecordKindLabels
                              }.entries)
                                Padding(
                                    padding: const EdgeInsets.only(left: 6),
                                    child: ChoiceChip(
                                        label: Text(e.value,
                                            style:
                                                const TextStyle(fontSize: 10)),
                                        selected: filter == e.key,
                                        onSelected: (_) =>
                                            setState(() => filter = e.key))),
                            ])),
                      if (loading) const LinearProgressIndicator(),
                      if (error != null)
                        ListTile(
                            title: Text(error!),
                            trailing: IconButton(
                                onPressed: reload,
                                icon: const Icon(Icons.refresh))),
                      if (!loading && items.isEmpty)
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 35),
                            child: Column(children: [
                              Icon(_recordIcon(widget.kind),
                                  size: 50, color: const Color(0xFFAFBEDA)),
                              const SizedBox(height: 12),
                              Text(
                                  query.isEmpty
                                      ? 'هنوز موردی ثبت نشده است.'
                                      : 'سابقه‌ای با این مشخصات پیدا نشد.',
                                  style: const TextStyle(
                                      color: _ink, fontSize: 12)),
                            ])),
                      for (final record in items)
                        Padding(
                            padding: const EdgeInsets.only(top: 9),
                            child: _SummaryTile(
                                title:
                                    '${formatDateJalali(record['record_date'])}${record['pending_sync'] == true ? ' • در انتظار همگام‌سازی' : ''}',
                                value: '${record['title']}',
                                icon: _recordIcon('${record['kind']}'),
                                color: _recordColor('${record['kind']}'),
                                onTap: () async {
                                  final changed = await Navigator.push<bool>(
                                      context,
                                      MaterialPageRoute(
                                          builder: (_) => _RecordDetailPage(
                                              personId: widget.personId,
                                              recordId: '${record['name']}',
                                              canEdit: canEdit,
                                              repository: widget.repository)));
                                  if (changed == true && mounted) {
                                    await reload();
                                  }
                                })),
                    ]))));
  }
}

class _RecordDetailPage extends StatefulWidget {
  const _RecordDetailPage(
      {required this.personId,
      required this.recordId,
      required this.canEdit,
      required this.repository});
  final String personId, recordId;
  final bool canEdit;
  final PersonnelRepository repository;
  @override
  State<_RecordDetailPage> createState() => _RecordDetailPageState();
}

class _RecordDetailPageState extends State<_RecordDetailPage> {
  late Future<Map<String, dynamic>> future =
      widget.repository.record(widget.recordId);
  bool changed = false;
  void reload() => setState(() {
        future = widget.repository.record(widget.recordId);
      });
  Future<void> edit(Map<String, dynamic> value) async {
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => _RecordForm(
                personId: widget.personId,
                kind: '${value['kind']}',
                repository: widget.repository,
                recordId: widget.recordId,
                initial: value)));
    if (saved == true && mounted) {
      changed = true;
      reload();
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
          canPop: !changed,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) {
              setState(() => changed = false);
              Navigator.pop(context, true);
            }
          },
          child: FutureBuilder<Map<String, dynamic>>(
              future: future,
              builder: (context, snapshot) {
                final value = snapshot.data;
                final ready = value != null &&
                    snapshot.connectionState != ConnectionState.waiting;
                return Scaffold(
                    backgroundColor: _canvas,
                    appBar: _personnelHeader(context, 'جزئیات سابقه',
                      editLabel: 'ویرایش سابقه',
                      onEdit: ready &&
                            widget.canEdit &&
                            value['_can_edit'] == true &&
                            value['pending_sync'] != true
                        ? () => edit(value)
                        : null),
                    body: !ready
                        ? Center(
                            child: snapshot.hasError
                                ? TextButton(
                                    onPressed: reload,
                                    child: const Text(
                                        'دریافت سابقه ممکن نشد؛ تلاش دوباره'))
                                : const CircularProgressIndicator())
                        : ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                                _HrSummary(
                                    title: '${value['title']}',
                                    subtitle: _recordTitle('${value['kind']}'),
                                    icon: _recordIcon('${value['kind']}'),
                                    color: _recordColor('${value['kind']}')),
                                if (value['offline'] == true ||
                                    value['pending_sync'] == true)
                                  _SyncNotice(
                                      offline: value['offline'] == true,
                                      pending: value['pending_sync'] == true,
                                      failed: value['sync_failed'] == true),
                                if (value['_legacy'] == true)
                                  const _HrInfoCard(
                                      title: 'سابقه قبلی',
                                      values: {
                                        'وضعیت':
                                            'اطلاعات محفوظ است؛ ویرایش پس از انتقال به منابع انسانی فعال می‌شود.'
                                      }),
                                _HrInfoCard(title: 'اطلاعات سابقه', values: {
                                  for (final key in [
                                    'date',
                                    if (value['kind'] == 'attendance') ...[
                                      'start',
                                      'end'
                                    ],
                                    if (value['kind'] == 'evaluation') ...[
                                      'score',
                                      'appraisal_cycle'
                                    ]
                                  ])
                                    _recordLabels[key]!: _valueOf(value, key)
                                }),
                                if (_valueOf(value, 'notes', '').isNotEmpty)
                                  _HrInfoCard(
                                      title: 'توضیحات',
                                      values: {'شرح': '${value['notes']}'}),
                                if (value['file'] is String)
                                  _RecordAttachment(value: value),
                              ]));
              })));
}

class _RecordAttachment extends StatelessWidget {
  const _RecordAttachment({required this.value});
  final Map<String, dynamic> value;
  @override
  Widget build(BuildContext context) {
    Uint8List bytes;
    try {
      bytes = base64Decode('${value['file']}');
    } catch (_) {
      return const Text('فایل قابل نمایش نیست.');
    }
    final pdf = bytes.length >= 4 &&
        bytes[0] == 37 &&
        bytes[1] == 80 &&
        bytes[2] == 68 &&
        bytes[3] == 70;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!pdf)
        InkWell(
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                        backgroundColor: _canvas,
                        appBar: _personnelHeader(context, 'نمایش تصویر'),
                        body: Center(
                            child: InteractiveViewer(
                                child: Image.memory(bytes,
                                    errorBuilder: (_, e, s) => const Text(
                                        'تصویر قابل نمایش نیست.'))))))),
            child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(bytes,
                    height: 220,
                    fit: BoxFit.contain,
                    errorBuilder: (_, e, s) =>
                        const Text('تصویر قابل نمایش نیست.')))),
      if (pdf)
        _HrSummary(
            title: _valueOf(value, 'filename', 'سند PDF'),
            subtitle: 'سند پیوست',
            icon: Icons.picture_as_pdf_outlined),
      const SizedBox(height: 12),
      OutlinedButton.icon(
          icon: const Icon(Icons.download_outlined),
          label: const Text('ذخیره فایل'),
          onPressed: () async {
            try {
              final filename = _valueOf(
                      value, 'filename', pdf ? 'document.pdf' : 'image.png')
                  .split(RegExp(r'[/\\]'))
                  .last;
              await FilePicker.platform
                  .saveFile(fileName: filename, bytes: bytes);
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('ذخیره فایل انجام نشد؛ دوباره تلاش کنید.')));
              }
            }
          }),
    ]);
  }
}

class _RecordForm extends StatefulWidget {
  const _RecordForm(
      {required this.personId,
      required this.kind,
      required this.repository,
      this.recordId,
      this.initial});
  final String personId, kind;
  final String? recordId;
  final Map<String, dynamic>? initial;
  final PersonnelRepository repository;
  @override
  State<_RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends State<_RecordForm> {
  bool get editing => widget.recordId != null;
  final formKey = GlobalKey<FormState>();
  late final Future<Map<String, dynamic>> profile =
      widget.repository.detail(widget.personId);
  late final fields = {
    for (final key in [
      ..._recordLabels.keys,
      'document_category',
      'document_number',
      'expiry_date'
    ])
      key: TextEditingController(
          text:
              '${widget.initial?[key] ?? (key == 'date' ? DateTime.now().toIso8601String().substring(0, 10) : '')}')
  };
  final requestId = 'record-${DateTime.now().microsecondsSinceEpoch}';
  PlatformFile? file;
  bool saving = false;
  Map<String, String> appraisalCycles = {};
  bool loadingCycles = false;
  String? cycleError;

  @override
  void initState() {
    super.initState();
    if (widget.kind == 'evaluation' && !widget.repository.localDemo) {
      loadCycles();
    }
  }

  Future<void> loadCycles() async {
    setState(() {
      loadingCycles = true;
      cycleError = null;
    });
    try {
      final result = await widget.repository.recordOptions(widget.personId);
      if (!mounted) return;
      setState(() {
        appraisalCycles = {
          for (final row in result['appraisal_cycles'] as List? ?? [])
            '${row['name']}': '${row['name']}'
        };
        if (widget.initial?['appraisal_cycle'] case final String cycle) {
          appraisalCycles.putIfAbsent(cycle, () => cycle);
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => cycleError = 'دریافت دوره‌های ارزیابی ممکن نشد.');
      }
    } finally {
      if (mounted) setState(() => loadingCycles = false);
    }
  }

  String? error;
  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    final value = <String, dynamic>{
      'kind': widget.kind,
      'title': fields['title']!.text.trim(),
      'date': fields['date']!.text.trim(),
      'notes': fields['notes']!.text.trim(),
      if (widget.kind == 'attendance') ...{
        'start': fields['start']!.text.trim(),
        'end': fields['end']!.text.trim()
      },
      if (widget.kind == 'evaluation') ...{
        'score': num.tryParse(fields['score']!.text),
        if (!widget.repository.localDemo)
          'appraisal_cycle': fields['appraisal_cycle']!.text,
      },
      if (widget.kind == 'document')
        for (final key in [
          'document_category',
          'document_number',
          'expiry_date'
        ])
          if (fields[key]!.text.trim().isNotEmpty)
            key: fields[key]!.text.trim(),
      if (file?.bytes != null) ...{
        'file': base64Encode(file!.bytes!),
        'filename': file!.name
      } else if (widget.initial?['file'] != null) ...{
        'file': widget.initial!['file'],
        'filename': widget.initial!['filename']
      },
    };
    try {
      validatePersonnelRecord(value);
    } on FormatException catch (e) {
      setState(() => error = e.message);
      formKey.currentState!.validate();
      return;
    }
    if (!formKey.currentState!.validate()) {
      setState(() => error = 'فیلدهای مشخص‌شده در بخش‌های فرم را بررسی کنید.');
      return;
    }
    if (widget.kind == 'document' &&
        fields['expiry_date']!.text.trim().isNotEmpty &&
        DateTime.parse(fields['expiry_date']!.text.trim())
            .isBefore(DateTime.parse(fields['date']!.text.trim()))) {
      setState(() => error = 'تاریخ انقضا نباید پیش از تاریخ مدرک باشد.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (widget.recordId == null) {
        await widget.repository.add(widget.personId, value, requestId);
      } else {
        await widget.repository.updateRecord(widget.personId, widget.recordId!,
            value, '${widget.initial!['_revision']}', requestId);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = e is StateError
              ? e.message
              : 'ذخیره انجام نشد؛ اتصال یا تغییر هم‌زمان سابقه را بررسی کنید. اطلاعات فرم حفظ شده است.';
        });
      }
    }
  }

  Widget time(String key) => Padding(
      padding: AsoudFormStyle.fieldPadding,
      child: AppTextField(
          controller: fields[key]!,
          label: _recordLabels[key]!,
          enabled: !saving,
          keyboardType: TextInputType.datetime,
          hint: 'HH:mm',
          validator: (v) =>
              !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(v ?? '')
                  ? 'ساعت معتبر وارد کنید.'
                  : null,
          suffixIcon: IconButton(
              tooltip: 'انتخاب ساعت',
              icon: const Icon(Icons.schedule),
              onPressed: saving
                  ? null
                  : () async {
                      final parts = fields[key]!.text.split(':');
                      final hour = int.tryParse(parts.first) ?? 8,
                          minute = parts.length > 1
                              ? int.tryParse(parts[1]) ?? 0
                              : 0;
                      final selected = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay(
                              hour: hour.clamp(0, 23),
                              minute: minute.clamp(0, 59)));
                      if (selected != null) {
                        fields[key]!.text =
                            '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
                      }
                    })));
  @override
  Widget build(BuildContext context) => AsoudFormPage(
          title:
              '${widget.recordId == null ? 'ثبت' : 'ویرایش'} ${_recordTitle(widget.kind)}',
          subtitle: 'پرونده پرسنلی',
          header: editing ? _personnelHeader(context, 'ویرایش ${_recordTitle(widget.kind)}') : null,
          keepSectionsMounted: editing,
          formKey: formKey,
          saving: saving,
          error: error,
          onSave: save,
          children: [
            if (widget.recordId != null)
              FutureBuilder<Map<String, dynamic>>(
                  future: profile,
                  builder: (context, snapshot) {
                    final data = snapshot.data?['profile'];
                    return data is Map
                        ? _PersonnelEditorHeading(
                            Map<String, dynamic>.from(data), widget.repository)
                        : const SizedBox.shrink();
                  }),
            AsoudFormSection(
                title: 'اطلاعات اصلی',
                collapsible: !editing,
                fieldGap: editing ? 5 : 0,
                children: [
                  Padding(
                      padding: AsoudFormStyle.fieldPadding,
                      child: AppTextField(
                          controller: fields['title']!,
                          label: 'عنوان',
                          labelOutside: editing,
                          required: true,
                          enabled: !saving,
                          validator: (v) => v == null ||
                                  v.trim().isEmpty ||
                                  v.trim().length > 140
                              ? 'عنوان بین ۱ تا ۱۴۰ نویسه وارد کنید.'
                              : null)),
                  AsoudFormDateField(
                      controller: fields['date']!,
                      label: editing ? 'تاریخ' : 'تاریخ *',
                      labelOutside: editing,
                      required: true,
                      enabled: !saving),
                ]),
            if (widget.kind == 'attendance')
              AsoudFormSection(
                  title: 'ساعات حضور',
                  collapsible: !editing,
                  children: [
                    Row(children: [
                      Expanded(child: time('start')),
                      const SizedBox(width: 8),
                      Expanded(child: time('end'))
                    ]),
                  ]),
            if (widget.kind == 'document')
              AsoudFormSection(
                  title: 'اطلاعات مدرک',
                  collapsible: !editing,
                  fieldGap: editing ? 5 : 0,
                  children: [
                    Builder(builder: (context) {
                      final current = fields['document_category']!.text;
                      final options = {
                        for (final category in personnelDocumentCategories)
                          category: documentCategoryLabel(category)
                      };
                      return Padding(
                          padding: AsoudFormStyle.fieldPadding,
                          child: AppSelectField(
                            label: 'نوع مدرک',
                            labelOutside: editing,
                            value: current,
                            displayValue: options[current] ?? current,
                            hint: 'انتخاب کنید',
                            enabled: !saving,
                            onPick: saving
                                ? null
                                : () => showAppOptionSheet(context,
                                        title: 'نوع مدرک',
                                        current: options[current] ?? current,
                                        options: [
                                          for (final e in options.entries)
                                            AppOption(e.key, e.value)
                                        ]),
                            onChanged: (value) => setState(() =>
                                fields['document_category']!.text = value),
                          ));
                    }),
                    Padding(
                        padding: AsoudFormStyle.fieldPadding,
                        child: AppTextField(
                            controller: fields['document_number']!,
                            label: 'شماره مدرک',
                            labelOutside: editing,
                            enabled: !saving)),
                    AsoudFormDateField(
                        controller: fields['expiry_date']!,
                        label: 'تاریخ انقضا',
                        labelOutside: editing,
                        enabled: !saving),
                  ]),
            if (widget.kind == 'evaluation')
              AsoudFormSection(
                  title: 'نتیجه ارزیابی',
                  collapsible: !editing,
                  fieldGap: editing ? 5 : 0,
                  children: [
                    if (!widget.repository.localDemo) ...[
                      if (loadingCycles) const LinearProgressIndicator(),
                      if (cycleError != null)
                        TextButton(
                            onPressed: loadCycles, child: Text(cycleError!)),
                      Builder(builder: (context) {
                        final current = fields['appraisal_cycle']!.text;
                        final cyclesEnabled = !saving &&
                            !loadingCycles &&
                            widget.recordId == null;
                        return Padding(
                            padding: AsoudFormStyle.fieldPadding,
                            child: AppSelectField(
                              label: 'دوره ارزیابی',
                              labelOutside: editing,
                              required: true,
                              value: current,
                              displayValue: appraisalCycles[current] ?? current,
                              hint: 'انتخاب کنید',
                              enabled: cyclesEnabled,
                              validator: (v) => !cyclesEnabled
                                  ? null
                                  : v == null || v.isEmpty
                                      ? 'این فیلد الزامی است.'
                                      : null,
                              onPick: !cyclesEnabled
                                  ? null
                                  : () => showAppOptionSheet(context,
                                          title: 'دوره ارزیابی',
                                          current: appraisalCycles[current] ??
                                              current,
                                          options: [
                                            for (final e
                                                in appraisalCycles.entries)
                                              AppOption(e.key, e.value)
                                          ]),
                              onChanged: (value) => setState(() =>
                                  fields['appraisal_cycle']!.text = value),
                            ));
                      }),
                      const Text(
                          'این فرم برای دوره‌های دارای یک معیار با وزن ۱۰۰٪ است. دوره و الگو باید در منابع انسانی تعریف و به پرسنل اختصاص داده شوند.',
                          style: TextStyle(fontSize: 11)),
                      const SizedBox(height: 12),
                    ],
                    Padding(
                        padding: AsoudFormStyle.fieldPadding,
                        child: AppTextField(
                            controller: fields['score']!,
                            label: 'امتیاز هدف از ۱۰۰',
                            labelOutside: editing,
                            required: true,
                            keyboardType: TextInputType.number,
                            enabled: !saving,
                            validator: (v) {
                              final score = num.tryParse(v ?? '');
                              return score == null ||
                                      !score.isFinite ||
                                      score < 0 ||
                                      score > 100
                                  ? 'امتیاز بین صفر و صد وارد کنید.'
                                  : null;
                            })),
                  ]),
            if (widget.kind == 'document' || widget.kind == 'photo')
              AsoudFormSection(
                  title: 'فایل پیوست',
                  collapsible: !editing,
                  children: [
                    if (widget.initial?['file'] != null && file == null)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                              'فایل فعلی: ${widget.initial!['filename'] ?? 'پیوست'}',
                              style: const TextStyle(fontSize: 11))),
                    OutlinedButton.icon(
                        icon: const Icon(Icons.upload_file_outlined),
                        label: Text(file?.name ?? 'انتخاب فایل'),
                        onPressed: saving
                            ? null
                            : () async {
                                try {
                                  final result = await FilePicker.platform
                                      .pickFiles(
                                          withData: true,
                                          type: FileType.custom,
                                          allowedExtensions: widget.kind ==
                                                  'photo'
                                              ? ['jpg', 'jpeg', 'png']
                                              : ['pdf', 'jpg', 'jpeg', 'png']);
                                  if (result == null || !mounted) return;
                                  final selected = result.files.single;
                                  if (selected.bytes == null ||
                                      selected.size > 5 * 1024 * 1024) {
                                    setState(() => error =
                                        'فایل تا ۵ مگابایت انتخاب کنید.');
                                    return;
                                  }
                                  setState(() {
                                    file = selected;
                                    error = null;
                                  });
                                } catch (_) {
                                  if (mounted) {
                                    setState(() => error =
                                        'انتخاب فایل انجام نشد؛ دوباره تلاش کنید.');
                                  }
                                }
                              }),
                    const SizedBox(height: 8),
                    Text(
                        widget.kind == 'photo'
                            ? 'JPG یا PNG، حداکثر ۵ مگابایت'
                            : 'PDF، JPG یا PNG، حداکثر ۵ مگابایت',
                        style: const TextStyle(
                            fontSize: 10, color: Color(0xFF8392B8))),
                  ]),
            AsoudFormSection(title: 'توضیحات', collapsible: !editing, children: [
              Padding(
                  padding: AsoudFormStyle.fieldPadding,
                  child: AppTextField(
                      controller: fields['notes']!,
                      label: 'شرح و توضیحات',
                      labelOutside: editing,
                      maxLines: 4,
                      enabled: !saving,
                      validator: (v) => (v?.length ?? 0) > 5000
                          ? 'حداکثر ۵۰۰۰ نویسه وارد کنید.'
                          : null))
            ]),
          ]);
}

String _fileValue(String? value) =>
    value == null || value.trim().isEmpty ? '—' : value;

String _fileLabel(String value) =>
    const {
      'Male': 'مرد',
      'Female': 'زن',
      'Other': 'سایر',
      'Single': 'مجرد',
      'Married': 'متأهل',
      'Divorced': 'مطلقه',
      'Widowed': 'همسر فوت‌شده',
      'Active': 'فعال',
      'Inactive': 'غیرفعال',
      'Left': 'پایان همکاری',
      'Suspended': 'تعلیق',
      ...employmentTypeLabels,
      'Graduate': 'کارشناسی',
      'Post Graduate': 'کارشناسی ارشد',
      'Under Graduate': 'دانشجو',
      'Casual Leave': 'مرخصی استحقاقی',
      'Sick Leave': 'مرخصی استعلاجی',
      'Privilege Leave': 'مرخصی استحقاقی',
      'Leave Without Pay': 'مرخصی بدون حقوق',
    }[value] ??
    _fileValue(value);

Map<String, String> _personnelLinkOptions(
        Map<String, dynamic> options, String key,
        {String? exclude}) =>
    {
      for (final row in options[key] as List? ?? [])
        if (exclude == null || row is! Map || row['name'] != exclude)
          if (row is Map)
            '${row['name']}': key == 'reports_to'
                ? [row['employee_name'], row['designation'],
                    row['department_label'], row['shared_person_code']]
                    .where((v) => v != null && '$v'.isNotEmpty)
                    .join(' — ')
                : '${row['label'] ?? row['department_name'] ?? row['name']}'
          else
            '$row': _fileLabel('$row'),
    };
