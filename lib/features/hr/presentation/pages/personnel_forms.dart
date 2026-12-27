part of 'personnel_page.dart';

const _extendedProfileFields = {
  'family_background',
  'scheduled_confirmation_date',
  'relieving_date',
  'company_email',
  'permanent_address',
  'branch',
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
  'راه‌های ارتباطی': [
    'mobile',
    'phone',
    'secondary_phone',
    'email',
    'company_email',
    'website'
  ],
  'تماس اضطراری': [
    'emergency_contact_name',
    'emergency_phone',
    'emergency_relation'
  ],
  'اطلاعات خانوادگی': ['marital_status', 'family_background'],
  'آدرس و موقعیت': [
    'residence_country',
    'province',
    'city',
    'region',
    'neighborhood',
    'address_line',
    'permanent_address',
    'plaque',
    'unit',
    'postal_code',
    'latitude',
    'longitude'
  ],
  'اطلاعات سازمانی': [
    'department',
    'job_title',
    'branch',
    'date_of_joining',
    'employment_type',
    'reports_to',
    'scheduled_confirmation_date',
    'final_confirmation_date',
    'relieving_date',
    'contract_end_date',
    'notice_number_of_days',
    'operational_roles',
  ],
};

Map<String, String> _personalSection(List<String> groups) => {
      for (final group in groups)
        for (final key in group == 'اطلاعات خانوادگی'
            ? const ['marital_status', 'family_background'] : _profileGroups[group]!) key: _personal[key]!,
    };
/// The one profile every page of the file shows: the server row, completed by
/// the header and organisation of the file.
Map<String, dynamic> _fileProfile(Map data, PersonnelFile? file) {
  final profile = Map<String, dynamic>.from(data['profile'] as Map);
  final reference = file?.reference;
  if (!profile.containsKey('effective_personnel_number') &&
      reference?.hasEffectivePersonnelNumber == true) {
    profile['effective_personnel_number'] = reference?.displayPersonnelNumber;
  }
  final identityConflict = profile['identity_link_conflict'] == true ||
      data['identity_link_conflict'] == true || reference?.identityLinkConflict == true;
  if (identityConflict) {
    profile['identity_link_conflict'] = true;
    final employeeId = profile['employee_id'] ?? reference?.employeeId;
    for (final key in const ['profile_id', 'party_profile', 'person_id', 'shared_person_code']) {
      profile.remove(key);
    }
    if (employeeId != null) profile['id'] = employeeId;
  }
  if (data['editable_fields'] is List) {
    profile['editable_fields'] = data['editable_fields'];
  }
  if (file == null || file.raw['legacy_source'] == true) return profile;
  final header = file.raw['header'];
  if (header is Map) {
    String text(Object? value) => '${value ?? ''}'.trim();
    for (final key in const [
      'collaboration_status',
      'employment_type_label',
      'shared_person_code',
      'photo_record',
    ]) {
      if (identityConflict && key == 'shared_person_code') continue;
      if (header[key] != null && text(header[key]).isNotEmpty) {
        profile[key] = header[key];
      }
    }
    // Null is an answer here: the server does not know the length.
    if (header.containsKey('service_length')) {
      profile['service_length'] = header['service_length'];
    }
    if (text(header['name']).isNotEmpty) {
      profile['display_name'] = header['name'];
    }
    if (header.containsKey('designation_persian_label')) {
      profile['designation_persian_label'] = header['designation_persian_label'];
    }
    if (header.containsKey('designation_requires_review')) {
      profile['designation_requires_review'] = header['designation_requires_review'];
    }
    if (text(profile['job_title_label']).isEmpty &&
        text(header['designation_label']).isNotEmpty) {
      profile['job_title_label'] = header['designation_label'];
    }
    if (text(profile['department']).isEmpty &&
        text(profile['department_label']).isEmpty &&
        text(header['department_name']).isNotEmpty) {
      profile['department_label'] = header['department_name'];
    }
  }
  final organization = file.raw['organization'];
  if (organization is Map) {
    if (organization.containsKey('manager_assigned_on')) {
      profile['manager_assigned_on'] = organization['manager_assigned_on'];
    }
    final manager = organization['reports_to'];
    profile['manager_missing_reason'] = organization['manager_missing_reason'];
    if (manager is Map &&
        '${profile['reports_to_label'] ?? ''}'.trim().isEmpty) {
      profile['reports_to_label'] = manager['name'];
    }
  }
  return profile;
}

const _genderOptions = {
  'Male': 'مرد',
  'Female': 'زن',
  'Other': 'سایر',
  'Transgender': 'تراجنسیتی',
  'Genderqueer': 'جنسیت نامتعارف',
  'Non-Conforming': 'نامنطبق با جنسیت',
  'Prefer not to say': 'ترجیح می‌دهم نگویم',
};

String _unitOf(Map profile, [String fallback = '—']) =>
    _valueOf(profile, 'department', fallback);

/// The role from Designation. A chart position has its own field and line.
String _jobOf(Map profile, [String fallback = '—']) {
  if (profile['designation_requires_review'] == true) return designationReviewLabel;
  for (final key in const ['designation_persian_label', 'job_title_label', 'job_title']) {
    final title = '${profile[key] ?? ''}'.trim();
    if (title.isNotEmpty) return designationDisplayLabel(title);
  }
  return fallback;
}

String _positionOf(Map profile, [String fallback = '']) {
  final title = '${profile['position_label'] ?? profile['legacy_position_title'] ?? ''}'.trim();
  return title.isEmpty ? fallback : organizationLabel(title);
}

String _typeOf(Map profile) => _valueOf(profile, 'employment_type', capEmpty);

String _tenureOf(Map profile, PersonnelFile? file) {
  final service = profile['service_length'];
  if (service is Map) {
    return ServiceLength.fromJson(Map<String, dynamic>.from(service)).label;
  }
  // A null from the server means unknown, never a length of the app's own.
  if (profile.containsKey('service_length') || file == null) return capEmpty;
  return serviceLengthLabel(file);
}

Map<String, String> _managerRows(Map profile) => {
      'مدیر مستقیم': capText(profile['reports_to_label']?.toString(),
          fallback: '${profile['manager_missing_reason'] ?? 'تخصیص نیافته'}'),
      'منبع تعیین مدیر': switch (profile['manager_source']) {
        'chart' => 'ساختار سازمانی',
        'manual' => 'انتخاب دستی',
        _ => switch (profile['manager_mode']) {
            'automatic' => 'خودکار از چارت',
            'manual' => 'انتخاب دستی',
            _ => 'ثبت نشده',
          },
      },
      if ('${profile['manager_assigned_on'] ?? ''}'.isNotEmpty)
        'تاریخ تخصیص مدیر': capDate('${profile['manager_assigned_on']}'),
    };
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

  Future<void> _editCategory(Map<String, dynamic> data, PersonnelFile? file,
      Map<String, String> labels) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(
      builder: (_) => _ProfileEditor(
        title: title, labels: labels,
        profile: _fileProfile(data, file),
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
            preferredSize: Size.fromHeight(_personnelToolbarHeight +
                (_DossierScope.of(context) == null ? 0 : _dossierIdentityHeight(context))),
            child: FutureBuilder<_CategorySnapshot>(
              future: future,
              builder: (context, snapshot) {
                final data = snapshot.data?.detail;
                final labels = _categoryEditLabels(data, snapshot.data?.file);
                return _personnelHeader(context, title,
                    onEdit: labels.isNotEmpty && widget.canEdit &&
                            snapshot.connectionState == ConnectionState.done &&
                            data?['can_edit'] == true
                        ? () => _editCategory(data!, snapshot.data?.file, labels)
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
                final profile = _fileProfile(data, file);
                final linked = profile['needs_employee_details'] != true;
                return ListView(
                    padding: EdgeInsets.fromLTRB(16, 10, 16, 24 + MediaQuery.paddingOf(context).bottom),
                    children: [
                      if (widget.category == 'employment') ...[
                        _EmploymentCategory(profile: profile, file: file),
                        if (!linked && widget.canEdit && data['can_edit'] == true) ...[
                          if (data['can_complete_employment'] == true &&
                              data['offline'] != true)
                            OutlinedButton.icon(
                              onPressed: () async {
                                final saved = await openPersonnelSection(
                                    context, 'employee_link',
                                    profileId: '${profile['id']}',
                                    repository: widget.repository,
                                    fileRepository: widget.fileRepository);
                                if (mounted && saved) _reload();
                              },
                              icon: const Icon(Icons.person_add_alt_1_outlined),
                              label: const Text(_completionTitle),
                            )
                          else if (profile['identity_review_required'] == true)
                            const Text(_identityReviewReason),
                        ],
                        PersonnelPromotionSlot(
                          profileId: '${profile['id']}',
                          canEdit: widget.canEdit && data['can_edit'] == true && profile['needs_employee_details'] != true,
                          personnel: widget.repository, profile: profile,
                          repository: widget.fileRepository, employmentOnly: true,
                          changes: (file?.raw['employment'] as Map?)?['employment_type_changes'] is List
                              ? ((file!.raw['employment'] as Map)['employment_type_changes'] as List)
                                  .whereType<Map>().map(Map<String, dynamic>.from)
                              : null,
                          onPromoted: _reload,
                        ),
                      ],
                      if (widget.category == 'contracts') ...[
                        if ('${profile['contract_end_date'] ?? ''}'.isNotEmpty &&
                            file != null && file.contracts.isEmpty)
                          Text('پایان قرارداد ثبت‌شده در پرونده: ${_valueOf(profile, 'contract_end_date')}'),
                        if (widget.fileRepository != null && file != null && file.raw['legacy_source'] != true)
                          PersonnelContractsSlot(
                              file: file,
                              profileId: '${widget.profile['id']}',
                              profile: profile,
                              personnel: widget.repository,
                              canEdit: widget.canEdit && data['can_edit'] == true &&
                                  profile['needs_employee_details'] != true,
                              repository: widget.fileRepository,
                              onRefresh: () async => _reload())
                        else
                          const Text('اطلاعات قرارداد از سرور در دسترس نیست.'),
                      ],
                      if (widget.category == 'benefits') ...[
                        if (!linked)
                          const Text('برای ثبت حقوق و مزایا، ابتدا اطلاعات استخدامی را تکمیل کنید.')
                        else if (file == null)
                          const Text('اطلاعات حقوق در دسترس نیست.')
                        else ...[
                          _BenefitsCategory(profile: profile, salary: file.salary,
                            repository: widget.repository.localDemo ? null : widget.fileRepository,
                            company: '${profile['company_id'] ?? profile['company'] ?? ''}',
                            employeeId: file.reference.employeeId ?? '', actions: [
                          if (widget.canEdit && data['offline'] != true &&
                              const {'available', 'draft'}.contains(file.salary.initialAssignmentState) &&
                              (file.reference.employeeId ?? '').isNotEmpty &&
                              widget.fileRepository != null)
                            OutlinedButton(
                              onPressed: () async {
                                final saved = await showDialog<bool>(
                                    context: context,
                                    builder: (_) => _InitialSalaryDraft(
                                        repository: widget.fileRepository!,
                                        company: file.header.company,
                                        employee: file.reference.employeeId!));
                                if (mounted && saved == true) _reload();
                              },
                              child: const Text('تخصیص اولیه حقوق'),
                            ),
                            ]),
                          if (data['offline'] != true &&
                              (file.reference.employeeId ?? '').isNotEmpty &&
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
                                    await _openDossierPage<void>(context, SalaryChangeOrdersPage(
                                        company: '${profile['company']}',
                                        employee: file.reference.employeeId,
                                        employeeName: file.header.name,
                                        canIssue: caps!.canIssueSalaryOrders,
                                        canExecutePayroll: caps.canApplySalaryOrders,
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

  Map? _server(String key) {
    final employment = file?.raw['employment'];
    return employment is Map && employment[key] is Map
        ? employment[key] as Map
        : null;
  }

  Map<String, String> get _probation {
    final probation = _server('probation');
    if (probation != null) {
      final notApplicable = probation['applicable'] == false ||
          probation['status'] == 'not_applicable';
      return {
        'وضعیت دوره آزمایشی': notApplicable
            ? _notApplicable
            : capText(probation['label']?.toString()),
        'پایان دوره آزمایشی': notApplicable
            ? _notApplicable
            : capDate('${probation['end_date'] ?? ''}'),
      };
    }
    final scheduled = file?.employment.scheduledConfirmationDate ?? '';
    final confirmed = file?.employment.finalConfirmationDate ?? '';
    return {
      'وضعیت دوره آزمایشی': confirmed.isNotEmpty
          ? 'تاریخ تأیید ثبت شده'
          : scheduled.isNotEmpty ? 'تاریخ برنامه‌ریزی‌شده' : capEmpty,
      'پایان دوره آزمایشی': confirmed.isNotEmpty
          ? capDate(confirmed)
          : scheduled.isNotEmpty
              ? capDate(scheduled)
              : _valueOf(profile, 'final_confirmation_date', capEmpty),
    };
  }

  String get _notice {
    final notice = _server('notice');
    if (notice != null) {
      return switch (notice['state']) {
        'ok' => '${toPersianDigits('${notice['days']}')} روز',
        'not_applicable' => _notApplicable,
        _ => capEmpty,
      };
    }
    final days = '${profile['notice_number_of_days'] ?? ''}'.trim();
    return days.isEmpty ? capEmpty : '${toPersianDigits(days)} روز';
  }

  String get _lastChange {
    final change = _server('last_status_change');
    if (change == null) {
      return capDate(file?.employment.statusChangedAt ?? '');
    }
    final date = '${change['date'] ?? ''}';
    if (change['state'] != 'ok' || date.isEmpty) return capEmpty;
    final from = '${change['from'] ?? ''}', to = '${change['to'] ?? ''}';
    return from.isEmpty || to.isEmpty
        ? capDate(date)
        : '${capDate(date)} · $from ← $to';
  }

  @override
  Widget build(BuildContext context) {
    final employment = file?.employment;
    final status = employment?.status.isNotEmpty == true
        ? employment!.status
        : PersonnelState.collaborationOf(profile);
    final ended = const {'Left', 'Retired'}.contains(status) ||
        (profile['collaboration_status'] as Map?)?['code'] == 'ended';
    return Column(children: [
        _HrInfoCard(
            title: 'اطلاعات استخدامی',
            personal: true,
            values: {
              'نوع همکاری': _typeOf(profile),
              'تاریخ شروع همکاری': _valueOf(profile, 'date_of_joining', capEmpty),
              'سابقه همکاری': _tenureOf(profile, file),
              ..._probation,
              'مهلت اعلام قطع همکاری': _notice,
            }),
        _HrInfoCard(
            title: 'وضعیت همکاری',
            personal: true,
            values: {
              'وضعیت': _statusLabel(profile, status),
              'آخرین تغییر وضعیت': _lastChange,
              'تاریخ برنامه‌ریزی‌شدهٔ پایان': _valueOf(profile, 'planned_end_date', capEmpty),
              if (ended || employment?.relievingDate.isNotEmpty == true)
                'تاریخ پایان واقعی همکاری': capDate(employment?.relievingDate ?? ''),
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

const _notApplicable = 'موضوعیت ندارد';

String _statusLabel(Map profile, String status) {
  final server = profile['collaboration_status'];
  final label = server is Map ? '${server['label'] ?? ''}' : '';
  return label.isNotEmpty ? label : PersonnelState.collaborationLabel(status);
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
  bool get personal => widget.labels.keys.any(_personal.containsKey);
  bool get organization => widget.labels.containsKey('department') && !personal;
  bool visibleField(String key) =>
      widget.labels.containsKey(key) &&
      (key == 'reports_to' ||
          !_extendedProfileFields.contains(key) ||
          profile.containsKey(key)) &&
      // Keys an older server does not send are not shown as empty.
      (!_serverGatedFields.contains(key) ||
          const {'nationality', 'birth_place', 'residence_country'}.contains(key) ||
          profile.containsKey(key));
  Future<void> edit() async {
    final saved = await _openDossierPage<bool>(
        context,
        _ProfileEditor(
                title: widget.title,
                labels: widget.labels,
                profile: profile,
                revision: revision,
                repository: widget.repository), profile: profile, repository: widget.repository);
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
        profile = _fileProfile(data, file);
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
            if (_DossierScope.of(context) == null)
              _DossierIdentityHeader(profile: profile, repository: widget.repository),
            if (loading) const LinearProgressIndicator(),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
            if (organization)
              _HrInfoCard(title: 'اطلاعات سازمانی', personal: true, values: {
                'سازمان': capText(profile['organization_label']?.toString()),
                if (profile['organization_label'] != profile['office_label'] &&
                    '${profile['office_label'] ?? ''}'.trim().isNotEmpty)
                  'دفتر کار': capText(profile['office_label']?.toString()),
                if (visibleField('branch') && '${profile['branch'] ?? ''}'.trim().isNotEmpty)
                  'شعبه': _valueOf(profile, 'branch', capEmpty),
                'واحد سازمانی': _valueOf(profile, 'department', capEmpty),
                'سمت (عنوان شغلی)': _jobOf(profile, capEmpty),
                // The job above is saved on the person; the position comes from the chart.
                'جایگاه سازمانی': capText(profile['position_label']?.toString(),
                    fallback: 'در ساختار سازمانی تخصیص نیافته'),
                ..._managerRows(profile),
                if ('${profile['assignment_date'] ?? ''}'.isNotEmpty)
                  'تاریخ تخصیص جایگاه': capDate('${profile['assignment_date']}'),
                if (profile.containsKey('operational_roles'))
                  'نقش‌های عملیاتی': _rolesOf(profile).isEmpty
                      ? capEmpty
                      : _rolesOf(profile).join('، '),
              })
            else for (final group in _profileGroups.entries)
              if (group.value.any(visibleField)) ...[
                _HrInfoCard(title: group.key, personal: personal, values: {
                  for (final key in group.value.where(visibleField))
                    if (key != 'latitude' && key != 'longitude')
                      widget.labels[key]!: _valueOf(profile, key, personal ? capEmpty : '—'),
                  if (personal && group.key == 'آدرس و موقعیت')
                    'موقعیت مکانی': profile['latitude'] != null && profile['longitude'] != null
                        ? toPersianDigits('${profile['latitude']}, ${profile['longitude']}')
                        : capEmpty,
                }),
                for (final key in group.value.where(visibleField))
                  if (_contactFields.contains(key) && '${profile[key] ?? ''}'.trim().isNotEmpty)
                    _PersonnelContactActions(field: key, label: widget.labels[key]!, value: '${profile[key]}'),
                if (group.key == 'آدرس و موقعیت') ...[
                  for (final key in const ['address_line', 'permanent_address', 'postal_code'].where(visibleField))
                    if ('${profile[key] ?? ''}'.trim().isNotEmpty)
                      _PersonnelContactActions(field: key, label: widget.labels[key]!, value: '${profile[key]}'),
                  if (_residenceMap('${profile['latitude'] ?? ''}', '${profile['longitude'] ?? ''}') case final uri?)
                    _PersonnelContactActions(field: 'map', label: 'موقعیت سکونت', value: '', link: uri),
                ],
              ],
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

class _PersonnelEditorHeading extends StatelessWidget {
  const _PersonnelEditorHeading(this.profile, this.repository);
  final Map<String, dynamic> profile;
  final PersonnelRepository repository;

  @override
  Widget build(BuildContext context) => _DossierScope.of(context) == null
      ? _DossierIdentityHeader(profile: profile, repository: repository)
      : const SizedBox.shrink();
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
      required this.repository,
      this.completion = false});
  final String title, revision;
  final Map<String, String> labels;
  final Map<String, dynamic> profile;
  final PersonnelRepository repository;

  /// Sends gender, birth date and joining date together, changed or not.
  final bool completion;
  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

/// Keys an older server does not return; they are offered only when it does.
const _serverGatedFields = {
  'family_background',
  'scheduled_confirmation_date',
  'planned_end_date',
  'relieving_date',
  'nationality',
  'birth_place',
  'residence_country',
  'secondary_phone',
  'website',
  'region',
  'neighborhood',
  'plaque',
  'unit',
  'latitude',
  'longitude',
  'operational_roles',
};

const _operationalRoleChoices = ['صندوق', 'فروشنده', 'تنخواه‌گردان', 'بازاریاب'];

const _staleProfileMessage =
    'این پرونده پس از باز شدن فرم تغییر کرده است. نسخهٔ تازه را دریافت کنید؛ نوشته‌های شما می‌ماند.';

double? _coordinate(String text) =>
    double.tryParse(toLatinDigits(text).replaceAll('٫', '.').trim());

Set<String> _rolesOf(Map profile) => {
      if (profile['operational_roles'] case final List roles)
        for (final role in roles) '$role'
    };

class _ProfileEditorState extends State<_ProfileEditor> {
  bool _sameResidence = false;
  late Future<List<IranProvince>> _places = GeoRepository(widget.repository.client).provinces();
  final formKey = GlobalKey<FormState>();
  late Map<String, dynamic> profile = widget.profile;
  late String revision = widget.revision;
  bool stale = false;
  bool get completion => widget.completion;
  bool get personal => !completion && widget.labels.keys.any(_personal.containsKey);
  bool get editsNames => widget.labels.containsKey('display_name');
  bool get wages => widget.labels.containsKey('net_salary');
  bool get personalOnly => personal && !widget.labels.containsKey('department');
  bool get organizationOnly => !personal && widget.labels.containsKey('department');
  bool get employmentOnly => !personal && !organizationOnly && widget.labels.containsKey('employment_type');
  bool get chartManaged => organizationOnly && profile['chart_managed'] == true;
  bool get managerReadOnly =>
      organizationOnly && (chartManaged || profile['manager_editable'] == false);
  bool get linked => profile['needs_employee_details'] == false;
  bool get confirmDiscard =>
      completion || personalOnly || organizationOnly || employmentOnly;
  bool get needsEmployee =>
      profile['needs_employee_details'] == true &&
      !widget.repository.localDemo;
  bool _canEditField(String key) {
    if (organizationOnly && key == 'operational_roles') return false;
    final allowed = profile['editable_fields'];
    return allowed is! List || allowed.contains(key);
  }

  bool _hasField(String key) =>
      widget.labels.containsKey(key) &&
      _canEditField(key) &&
      (key != 'employment_type' || !linked || completion) &&
      (!chartManaged || (key != 'department' && key != 'job_title')) &&
      (key != 'reports_to' || !managerReadOnly) &&
      (!_serverGatedFields.contains(key) || profile.containsKey(key)) &&
      (completion ||
          !needsEmployee ||
          !const {'marital_status', 'blood_group', 'emergency_contact_name',
            'emergency_phone', 'emergency_relation'}.contains(key) ||
          profile.containsKey(key)) &&
      (!needsEmployee || !_extendedProfileFields.contains(key));
  bool persianDigits = true;

  String _initialName(String key, Map source) {
    final parts = _valueOf(source, 'display_name')
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty && part != '—')
        .toList();
    final first = '${source['first_name'] ?? ''}'.trim();
    final last = '${source['last_name'] ?? ''}'.trim();
    if (first.isNotEmpty &&
        (source['employee_id'] != null || last.isNotEmpty || first != parts.join(' '))) {
      return key == 'first_name' ? first : last;
    }
    return key == 'first_name'
        ? (parts.firstOrNull ?? '')
        : parts.skip(1).join(' ');
  }

  String _stored(String key, Map source) {
    if (key == 'first_name' || key == 'last_name') {
      return _initialName(key, source);
    }
    if (financialPersonnelFields.contains(key)) {
      return _salaryDisplay('${source[key] ?? ''}', true);
    }
    return '${source[key] ?? ''}';
  }

  late final Map<String, TextEditingController> fields;

  /// [initial] is what the server holds; [opened] what the form showed, which
  /// differs only for the Iran default of an empty residence country.
  final initial = <String, String>{};
  final opened = <String, String>{};
  late Set<String> roles = _rolesOf(profile);
  late Set<String> initialRoles = _rolesOf(profile);
  bool saving = false;
  Map<String, dynamic> linkOptions = {};
  bool loadingOptions = false;
  String? error, positionNote;

  bool get _dirty =>
      fields.entries.any((item) => item.value.text != opened[item.key]) ||
      !setEquals(roles, initialRoles);

  @override
  void initState() {
    super.initState();
    fields = {
      for (final key in [
        ...widget.labels.keys
            .where((key) => key != 'display_name' && key != 'operational_roles'),
        if (editsNames) ...['first_name', 'last_name'],
      ])
        key: TextEditingController(text: _stored(key, profile)),
    };
    // Capture the API values before the first keystroke, not on submit.
    initial.addAll(fields.map((key, value) => MapEntry(key, value.text)));
    final residence = initial['address_line']?.trim();
    _sameResidence = residence != null && residence.isNotEmpty &&
        residence == initial['permanent_address']?.trim();
    if (personal &&
        _hasField('residence_country') &&
        fields['residence_country']!.text.trim().isEmpty) {
      fields['residence_country']!.text = 'Iran';
    }
    opened.addAll(fields.map((key, value) => MapEntry(key, value.text)));
    for (final key in initial.keys) {
      if (_salaryInputs.contains(key)) fields[key]!.addListener(_refreshNet);
    }
    if (wages) _refreshNet();
    if (!widget.repository.localDemo &&
        ['department', 'job_title', 'employment_type', 'reports_to', 'branch',
          'employee_gender', 'marital_status', 'blood_group', 'nationality', 'residence_country']
            .any(widget.labels.containsKey)) {
      loadOptions();
    }
  }

  Future<void> loadOptions() async {
    setState(() => loadingOptions = true);
    try {
      final result =
          await widget.repository.profileOptions('${profile['id']}');
      if (mounted) setState(() => linkOptions = result);
    } catch (failure) {
      if (mounted) {
        setState(() => error = failureIsForbidden(failure)
            ? 'اجازهٔ دریافت واحدها، جایگاه‌ها و فهرست‌های این فرم را ندارید.'
            : 'دریافت فهرست اطلاعات پایه ممکن نشد؛ دوباره فرم را باز کنید.');
      }
    } finally {
      if (mounted) setState(() => loadingOptions = false);
    }
  }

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
    if (_sameResidence && _canEditField('permanent_address')) {
      fields['permanent_address']?.text = fields['address_line']?.text.trim() ?? '';
    }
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
    if (completion && _completionFields.any((key) => contactValue(key).isEmpty)) {
      setState(() => error = 'جنسیت، تاریخ تولد و تاریخ شروع همکاری را هر سه وارد کنید.');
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
      if (!_canEditField(entry.key) || financialPersonnelFields.contains(entry.key) ||
          const {'first_name', 'last_name', 'latitude', 'longitude'}
              .contains(entry.key)) {
        continue;
      }
      final value = entry.value.text.trim();
      final untouchedCountryDefault = entry.key == 'residence_country' &&
          value == opened[entry.key]?.trim();
      if (value != initial[entry.key]?.trim() && !untouchedCountryDefault) {
        changes[entry.key] = const {
          'national_id',
          'birth_certificate_number',
          'mobile',
          'phone',
          'secondary_phone',
          'emergency_phone',
          'postal_code',
          'notice_number_of_days',
        }.contains(entry.key)
            ? toLatinDigits(value)
            : value;
      }
    }
    if (_canEditField('latitude') && _canEditField('longitude') &&
        fields.containsKey('latitude') && fields.containsKey('longitude')) {
      final latitude = _coordinate(fields['latitude']!.text);
      final longitude = _coordinate(fields['longitude']!.text);
      if (latitude != _coordinate(initial['latitude']!) ||
          longitude != _coordinate(initial['longitude']!)) {
        changes['latitude'] = latitude;
        changes['longitude'] = longitude;
      }
    }
    if (_canEditField('operational_roles') && !setEquals(roles, initialRoles)) {
      changes['operational_roles'] = roles.toList();
    }
    if (completion) {
      for (final key in _completionFields) {
        changes[key] = fields[key]!.text.trim();
      }
    }
    if (editsNames &&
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
      final id = '${profile['id']}';
      Map<String, dynamic>? result;
      if (completion) {
        await widget.repository.completeEmployment(id, changes, revision);
      } else {
        result = await widget.repository.update(id, changes, revision);
      }
      if (mounted &&
          (result?['offline'] == true || result?['pending_sync'] == true)) {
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
      final changed = await _changedOnServer(failure);
      if (mounted) {
        setState(() {
          saving = false;
          stale = changed;
          error = changed
              ? _staleProfileMessage
              : failure is StateError
                  ? failure.message
                  : failureMessage(failure);
        });
      }
    }
  }

  /// The server words a stale revision in English, so compare revisions.
  Future<bool> _changedOnServer(Object failure) async {
    if (failure is! ApiException ||
        (failure.kind != ApiFailureKind.validation &&
            failure.kind != ApiFailureKind.conflict)) {
      return false;
    }
    try {
      final latest = await widget.repository.detail('${profile['id']}');
      return '${latest['revision']}' != revision;
    } catch (_) {
      return false;
    }
  }

  /// Takes the new server values for everything the user has not touched.
  Future<void> _reload() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final data = await widget.repository.detail('${profile['id']}');
      final next = _fileProfile(data, null);
      if (!mounted) return;
      setState(() {
        for (final key in fields.keys) {
          final value = _stored(key, next);
          if (fields[key]!.text == opened[key]) {
            final shown = value.isEmpty && key == 'residence_country'
                ? opened[key]!
                : value;
            fields[key]!.text = shown;
            opened[key] = shown;
          }
          initial[key] = value;
        }
        if (setEquals(roles, initialRoles)) roles = _rolesOf(next);
        initialRoles = _rolesOf(next);
        profile = {...profile, ...next}..remove('job_label');
        revision = '${data['revision']}';
        stale = false;
        error = null;
      });
    } catch (failure) {
      if (mounted) setState(() => error = failureMessage(failure));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  bool _confirmingCancel = false;
  Future<void> _cancelPersonalEdit() async {
    if (saving || _confirmingCancel) return;
    if (_dirty) {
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

  List<Widget> _personalFields(
      String title, Iterable<String> keys, bool compact) {
    final visible = {
      ...keys,
      if (keys.contains('display_name')) ...['first_name', 'last_name'],
    }..remove('display_name');
    final groups = switch (title) {
      'اطلاعات اصلی' => const [
        ['first_name', 'last_name'], ['alias_name'], ['national_id'], ['birth_date'],
        ['employee_gender', 'marital_status'], ['father_name', 'birth_certificate_number'],
        ['nationality', 'blood_group'], ['birth_place', 'birth_certificate_issue_place'],
      ],
      'راه‌های ارتباطی' => const [
        ['mobile', 'phone'], ['secondary_phone'], ['email'], ['company_email'], ['website'],
      ],
      'آدرس و موقعیت' => const [
        ['residence_country'], ['province'], ['city'], ['region', 'neighborhood'],
        ['address_line'], ['permanent_address'], ['plaque', 'unit'], ['postal_code'], ['latitude'],
      ],
      _ => [for (final key in visible) [key]],
    };
    final location = visible.contains('province') && visible.contains('city');
    Widget build(String key) {
      if (location && key == 'province') return _provinceCity();
      if (key == 'latitude') {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [CoordinateFields(
            latitude: fields['latitude']!,
            longitude: fields['longitude']!,
            enabled: !saving),
          TextButton.icon(icon: const Icon(Icons.map_outlined), label: const Text('نمایش روی نقشه'),
            onPressed: saving ? null : () {
              final target = _residenceMap(fields['latitude']!.text, fields['longitude']!.text);
              if (target != null) {
                _launchPersonnelUri(context, target).ignore();
              } else {
                setState(() => error = 'ابتدا مختصات معتبر محل سکونت را وارد کنید.');
              }
            }),
        ]);
      }
      if (key == 'permanent_address' && visible.contains('address_line')) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CheckboxListTile(contentPadding: EdgeInsets.zero, value: _sameResidence,
              title: const Text('مطابق نشانی محل سکونت'),
              onChanged: saving ? null : (selected) => setState(() {
                _sameResidence = selected == true;
                if (_sameResidence) fields[key]!.text = fields['address_line']!.text;
              })),
          if (!_sameResidence) field(key),
        ]);
      }
      return field(key);
    }

    return [
      for (final group in groups)
        if (group
                .where((key) =>
                    visible.contains(key) && !(location && key == 'city'))
                .toList()
            case final shown when shown.isNotEmpty)
          if (compact || shown.length == 1) ...shown.map(build)
          else Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12,
            children: [for (final key in shown) Expanded(child: build(key))]),
    ];
  }

  Widget _provinceCity() {
    final country = fields['residence_country']?.text.trim() ?? '';
    return IranProvinceCityFields(
        province: fields['province']!,
        city: fields['city']!,
        iran: country.isEmpty || country == 'Iran',
        enabled: !saving,
        load: () async => GeoRepository(widget.repository.client).provinces());
  }

  /// Designation masters, narrowed by their explicit department associations.
  /// A position title is never a substitute for a Designation identifier.
  Map<String, String>? _unitPositions() {
    final chart = linkOptions['chart_jobs'];
    if (chart is! List) return null;
    final unit = fields['department']?.text ?? '';
    final choices = <String, String>{};
    if (unit.isEmpty) return choices;
    for (final entry in _personnelLinkOptions(linkOptions, 'job_title').entries) {
      final positions = chart.whereType<Map>()
          .where((row) => row['designation'] == entry.key);
      if (positions.isEmpty || positions.any((row) => row['department'] == unit)) {
        choices[entry.key] = designationDisplayLabel(entry.value);
      }
    }
    return choices;
  }

  String? _positionHint(Map<String, String> choices) {
    final chart = linkOptions['chart_jobs'] as List;
    final unit = fields['department']?.text ?? '';
    if (chart.isEmpty) return 'ساختار سازمانی این دفتر هنوز تعریف نشده است.';
    if (unit.isEmpty) return 'ابتدا واحد سازمانی را انتخاب کنید.';
    if (!chart.whereType<Map>().any((row) => row['department'] == unit)) {
      return 'برای این واحد جایگاهی تعریف نشده است.';
    }
    if (choices.isEmpty) {
      return 'جایگاه‌های این واحد عنوان شغلی ندارند؛ انتساب را از «ثبت تغییرات سازمانی» انجام دهید.';
    }
    return null;
  }

  void _unitChanged() {
    final job = fields['job_title'];
    if (job == null || job.text.isEmpty) return;
    final chart = linkOptions['chart_jobs'];
    bool valid;
    if (chart is List) {
      valid = chart.isEmpty || _unitPositions()!.containsKey(job.text);
    } else {
      final units = linkOptions['job_departments'];
      final departments = units is Map ? units[job.text] : null;
      valid = departments is! List ||
          departments.isEmpty ||
          departments.contains(fields['department']!.text);
    }
    if (!valid) {
      job.text = '';
      positionNote = 'سمت قبلی در این واحد تعریف نشده بود و پاک شد.';
    }
  }

  Widget _operationalRoles() {
    final offered = linkOptions['operational_roles'] is List
        ? [for (final role in linkOptions['operational_roles'] as List) '$role']
        : _operationalRoleChoices;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.labels['operational_roles']!,
          style: const TextStyle(fontSize: 14, color: AsoudColors.muted)),
      const Text('این نقش‌ها جایگاه سازمانی یا مجوز دسترسی نیستند.',
          style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
      for (final role in offered)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(role),
          value: roles.contains(role),
          onChanged: saving
              ? null
              : (selected) => setState(() {
                    roles = {...roles};
                    selected == true ? roles.add(role) : roles.remove(role);
                  }),
        ),
    ]);
  }

  Widget field(String key) {
    if (key == 'operational_roles') return _operationalRoles();
    final label = key == 'first_name'
        ? 'نام'
        : key == 'last_name'
            ? 'نام خانوادگی'
            : widget.labels[key]!;
    if (key == 'birth_place' || key == 'birth_certificate_issue_place') {
      return FutureBuilder<List<IranProvince>>(future: _places, builder: (context, snapshot) {
        final options = <String, String>{
          if (fields[key]!.text.isNotEmpty) fields[key]!.text: fields[key]!.text,
          for (final province in snapshot.data ?? const <IranProvince>[])
            for (final city in province.cities) city: '$city · ${province.name}',
        };
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _linkSelect(key, label, options, searchable: true,
              helper: snapshot.connectionState != ConnectionState.done ? 'در حال دریافت شهرها' : null),
          if (snapshot.hasError) TextButton(onPressed: saving ? null : () =>
            setState(() => _places = GeoRepository(widget.repository.client).provinces()),
            child: Text('${failureMessage(snapshot.error!)} · تلاش مجدد')),
        ]);
      });
    }
    if (!widget.repository.localDemo &&
        ['department', 'job_title', 'employment_type', 'reports_to', 'branch']
            .contains(key)) {
      final current = fields[key]!.text;
      var options = _personnelLinkOptions(linkOptions, key,
          exclude: key == 'reports_to' ? '${profile['employee_code']}' : null);
      if (key == 'department' || key == 'job_title') {
        options = options.map(
            (name, title) => MapEntry(name, key == 'job_title'
                ? designationDisplayLabel(title) : organizationLabel(title)));
      }
      String? helper;
      if (organizationOnly && key == 'job_title') {
        final positions = _unitPositions();
        if (positions != null) {
          options = positions;
          helper = positionNote ?? _positionHint(positions);
        } else {
          final units = linkOptions['job_departments'];
          if (units is Map) {
            options.removeWhere((name, _) {
              final departments = units[name];
              return departments is List && departments.isNotEmpty &&
                  !departments.contains(fields['department']?.text);
            });
          }
          helper = positionNote;
        }
      }
      return _linkSelect(key, label, {
        if (current.isNotEmpty && !organizationOnly) current: current,
        ...options,
      }, helper: helper);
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
      final rows = linkOptions[key];
      return _linkSelect(
          key,
          label,
          rows is List
              ? {
                  for (final option in rows.whereType<Map>())
                    '${option['name']}': _genderOptions[option['name']] ??
                        '${option['gender'] ?? option['name']}',
                }
              : _genderOptions,
          clearable: !linked && !completion,
          helper: rows is List && rows.isEmpty
              ? 'فهرست جنسیت روی سرور تعریف نشده است.'
              : null);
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
          '${option['name']}':
              '${option['label'] ?? option['country_name'] ?? option['name']}',
      }, searchable: true);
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
          clearable: key != 'date_of_joining' &&
              !completion &&
              !(linked && key == 'birth_date'),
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
            ltr: digitLimit != null ||
                const {'email', 'company_email', 'website', 'secondary_phone'}
                    .contains(key),
            inputFormatters: digitLimit == null
                ? null
                : [
                    FilteringTextInputFormatter.allow(
                      RegExp(isPhone && !iranianAddress ? r'[+0-9۰-۹٠-٩]' : r'[0-9۰-۹٠-٩]'),
                    ),
                    LengthLimitingTextInputFormatter(digitLimit),
                  ],
            maxLines: const {'address_line', 'permanent_address', 'family_background'}.contains(key) ? 3 : 1,
            keyboardType: isPhone || key == 'secondary_phone'
                ? TextInputType.phone
                : key == 'email' || key == 'company_email'
                    ? TextInputType.emailAddress
                    : key == 'website'
                        ? TextInputType.url
                        : digitLimit != null
                            ? TextInputType.number
                            : key == 'address_line'
                                ? TextInputType.multiline
                                : TextInputType.text,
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
                'secondary_phone' =>
                  RegExp(r'^\+?[0-9][0-9 -]{2,19}$').hasMatch(digits)
                      ? null
                      : 'تلفن دوم معتبر نیست.',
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
  Widget _linkSelect(String key, String label, Map<String, String> options,
      {String? helper, bool clearable = true, bool searchable = false}) {
    final current = fields[key]!.text;
    final savedLabel = profile['${key}_label']?.toString().trim() ?? '';
    final displayValue = options[current] ??
        (current.isNotEmpty &&
                current == profile[key]?.toString() &&
                savedLabel.isNotEmpty
            ? (key == 'department' || key == 'job_title'
                ? (key == 'job_title' ? designationDisplayLabel(savedLabel) : organizationLabel(savedLabel))
                : savedLabel)
            : current);
    return Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: AppSelectField(
          // The stored value can change from outside: a cleared position, a reload.
          key: ValueKey(('select', key, current)),
          label: label,
          labelOutside: true,
          value: current,
          displayValue: displayValue,
          helperText: helper,
          hint: 'انتخاب کنید',
          enabled: !saving && !loadingOptions,
          onPick: saving || loadingOptions
              ? null
              : () => showAppOptionSheet(context,
                      title: label,
                      current: current,
                      searchable: searchable || organizationOnly,
                      options: [
                        if (clearable && current.isNotEmpty)
                          const AppOption('', 'بدون مقدار'),
                        for (final entry in options.entries)
                          AppOption(entry.key, entry.value)
                      ]),
          onChanged: (value) => setState(() {
            final previous = fields[key]!.text;
            fields[key]!.text = value;
            if (key == 'residence_country' && previous != value) {
              fields['province']?.clear();
              fields['city']?.clear();
            }
            if (key == 'job_title') positionNote = null;
            if (organizationOnly && key == 'department' && previous != value) {
              positionNote = null;
              _unitChanged();
            }
          }),
        ));
  }

  Map<String, String> get _organizationRows => {
        if ('${profile['organization_label'] ?? ''}'.trim().isNotEmpty)
          'سازمان': capText(profile['organization_label']?.toString()),
        if ('${profile['office_label'] ?? ''}'.trim().isNotEmpty &&
            profile['office_label'] != profile['organization_label'])
          'دفتر کار': capText(profile['office_label']?.toString()),
        if (chartManaged) ...{
          'واحد سازمانی': _valueOf(profile, 'department', capEmpty),
          'سمت (عنوان شغلی)': _jobOf(profile, capEmpty),
          'جایگاه سازمانی': _positionOf(profile, capEmpty),
          if ('${profile['assignment_date'] ?? ''}'.isNotEmpty)
            'تاریخ تخصیص جایگاه': capDate('${profile['assignment_date']}'),
        },
        if (managerReadOnly && !needsEmployee) ..._managerRows(profile),
      };

  @override
  Widget build(BuildContext context) {
    final title = completion || widget.title.startsWith('ویرایش')
        ? widget.title
        : 'ویرایش ${widget.title}';
    final compact = MediaQuery.sizeOf(context).width < 380 ||
        MediaQuery.textScalerOf(context).scale(12) > 15;
    final form = AsoudFormPage(
        title: title,
        header: _personnelHeader(context, title),
      keepSectionsMounted: true,
        subtitle: _valueOf(profile, 'display_name'),
        formKey: formKey,
        saving: saving,
        error: error,
        saveLabel: stale ? 'دریافت نسخه تازه' : 'ذخیره',
        onSave: stale ? _reload : save,
        onCancel: confirmDiscard ? _cancelPersonalEdit : null,
        children: [
          if (_DossierScope.of(context) == null)
            _DossierIdentityHeader(profile: profile, repository: widget.repository),
          if (organizationOnly)
            _HrInfoCard(
                title: 'اطلاعات سازمانی',
                personal: true,
                values: _organizationRows),
          if (organizationOnly && _jobOf(profile, '') == designationReviewLabel)
            Text(chartManaged
                ? 'عنوان فارسی واقعی را در تنظیمات این جایگاه در چارت تعیین کنید.'
                : 'عنوان فارسی واقعی را از فهرست عنوان‌های شغلی همین شرکت انتخاب کنید.'),
          if (organizationOnly && !needsEmployee && '${profile['employee_id'] ?? profile['employee'] ?? ''}'.isNotEmpty)
            TextButton(
              onPressed: saving ? null : () async {
                if (_dirty) {
                  setState(() => error =
                      'پیش از ورود به ساختار سازمانی، تغییرات این فرم را ذخیره یا لغو کنید.');
                  return;
                }
                final saved = await _openDossierPage<bool>(context, PersonnelOrganizationAssignmentPage(
                  company: '${profile['company_id'] ?? profile['company']}',
                  employeeId: '${profile['employee_id'] ?? profile['employee']}',
                ));
                if (context.mounted && saved == true) Navigator.pop(context, true);
              },
              child: const Text('مدیریت انتساب در ساختار سازمانی'),
            ),
          if (needsEmployee &&
              !completion &&
              widget.labels.keys.any(_extendedProfileFields.contains))
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                  'برای اتصال پرونده به پرسنل، در «اطلاعات استخدامی» گزینهٔ «تکمیل اطلاعات استخدام» را بزنید.'),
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
          if (completion)
            AsoudFormSection(
                title: widget.title,
                collapsible: false,
                fieldGap: 12,
                children: [
                  const Text(
                      'با ثبت هر سه مورد، پرونده به اطلاعات استخدامی متصل می‌شود.',
                      style: TextStyle(fontSize: 12, color: AsoudColors.muted)),
                  for (final key in widget.labels.keys) field(key),
                ])
          else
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
                        ? _personalFields(group.key,
                            group.value.where(_hasField), compact)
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
