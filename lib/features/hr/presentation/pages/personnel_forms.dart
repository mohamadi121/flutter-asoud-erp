part of 'personnel_page.dart';

const _extendedProfileFields = {
  'marital_status',
  'blood_group',
  'company_email',
  'emergency_contact_name',
  'emergency_phone',
  'emergency_relation',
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
    'blood_group'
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
  'آدرس و موقعیت': ['province', 'city', 'address_line', 'postal_code'],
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
  const _HrInfoCard({required this.title, required this.values});
  final String title;
  final Map<String, String> values;
  IconData get icon => switch (title) {
        'اطلاعات اصلی' || 'اطلاعات فردی' => Icons.person_outline_rounded,
        'راه‌های ارتباطی' => Icons.call_outlined,
        'آدرس و موقعیت' => Icons.location_on_outlined,
        'اطلاعات سازمانی' || 'جایگاه سازمانی' => Icons.apartment_outlined,
        'اطلاعات تکمیلی' => Icons.info_outline_rounded,
        _ => Icons.description_outlined,
      };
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
          Icon(icon, color: _blue, size: 21),
          const SizedBox(width: 8),
          Text(title,
              style: const TextStyle(
                  color: _ink, fontWeight: FontWeight.w900, fontSize: 12)),
        ]),
        const SizedBox(height: 8),
        for (final entry in values.entries.indexed)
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

class _ProfileDetailHero extends StatelessWidget {
  const _ProfileDetailHero({required this.profile, required this.repository});
  final Map<String, dynamic> profile;
  final PersonnelRepository repository;
  @override
  Widget build(BuildContext context) => Container(
      height: 156,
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
                    child: _EmploymentStatus(status: PersonnelState.statusOf(profile)),
                  )),
              const SizedBox(height: 10),
              Text(_valueOf(profile, 'display_name'),
                  maxLines: 1,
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
      this.onCompleteProfile,
      this.fileRepository});
  final String category;
  final Map<String, dynamic> profile;
  final PersonnelRepository repository;
  final PersonnelFileRepository? fileRepository;
  final Future<void> Function(Map<String, dynamic>)? onCompleteProfile;
  final bool canEdit;
  @override
  State<_PersonnelCategoryPage> createState() => _PersonnelCategoryPageState();
}

class _PersonnelCategoryPageState extends State<_PersonnelCategoryPage> {
  late Future<Map<String, dynamic>> future =
      widget.repository.detail('${widget.profile['id']}');
  PersonnelFile? file;
  bool loadingFile = false;
  String? fileError;

  @override
  void initState() {
    super.initState();
    if (widget.fileRepository != null) _loadFile();
  }

  Future<void> _loadFile() async {
    final repository = widget.fileRepository;
    if (repository == null) return;
    setState(() {
      loadingFile = true;
      fileError = null;
    });
    try {
      PersonnelFile value;
      try {
        value = await repository.file('${widget.profile['id']}');
      } catch (error) {
        final detail =
            await widget.repository.detail('${widget.profile['id']}');
        if (!canUseLegacyPersonnelFile(error) &&
            !isLocalPersonnelId('${widget.profile['id']}') &&
            detail['offline'] != true &&
            !_localDemo) {
          rethrow;
        }
        value = personnelFileFromLegacy(detail);
      }
      if (mounted) setState(() => file = value);
    } catch (error) {
      if (mounted) setState(() => fileError = capError(error));
    } finally {
      if (mounted) setState(() => loadingFile = false);
    }
  }

  bool get _localDemo {
    try {
      return widget.repository.localDemo;
    } catch (_) {
      return false;
    }
  }

  String get title => switch (widget.category) {
        'employment' => 'اطلاعات استخدامی',
        'contracts' => 'قراردادها',
        _ => 'حقوق و مزایا',
      };

  Future<void> openRecords() async {
    final data = await future;
    if (!mounted) return;
    await Navigator.push<void>(
        context,
        MaterialPageRoute(
            builder: (_) => _RecordsPage(
                personId: '${widget.profile['id']}',
                kind: 'document',
                canEdit: data['can_edit'] == true,
                repository: widget.repository,
                records: (data['records'] as List)
                    .where((record) => record['kind'] == 'document')
                    .cast<Map>()
                    .toList())));
    if (mounted) {
      setState(() {
        future = widget.repository.detail('${widget.profile['id']}');
      });
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          backgroundColor: _canvas,
          appBar: _personnelHeader(context, title),
          bottomNavigationBar: widget.category == 'contracts' ? null : _PersonnelNavigation(
              company: '${widget.profile['company'] ?? ''}'),
          body: FutureBuilder<Map<String, dynamic>>(
              future: future,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                      child: TextButton(
                          onPressed: () => setState(() {
                                future = widget.repository
                                    .detail('${widget.profile['id']}');
                              }),
                          child: const Text(
                              'دریافت اطلاعات ناموفق؛ تلاش دوباره')));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final data = snapshot.data!;
                final profile =
                    Map<String, dynamic>.from(data['profile'] as Map);
                final records = (data['records'] as List)
                    .cast<Map>()
                    .where((record) => record['kind'] == 'document')
                    .toList();
                return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                    children: [
                      _ProfileDetailHero(
                          profile: profile, repository: widget.repository),
                      const SizedBox(height: 10),
                      _ProfileMetricStrip(profile: profile),
                      const SizedBox(height: 12),
                      if (widget.category == 'employment') ...[
                        _EmploymentCategory(profile: profile),
                        PersonnelPromotionSlot(
                            profileId: '${widget.profile['id']}',
                            profile: profile,
                            canEdit: data['can_edit'] == true,
                            personnel: widget.repository,
                            repository: widget.fileRepository,
                            onPromoted: () {
                              setState(() {
                                future = widget.repository
                                    .detail('${widget.profile['id']}');
                              });
                            }),
                      ],
                      if (widget.category == 'contracts') ...[
                        if (profile['needs_employee_details'] == true &&
                            data['can_edit'] == true) ...[
                          const Text('برای افزودن قرارداد، ابتدا پرونده پرسنلی را تکمیل کنید.'),
                          if (widget.onCompleteProfile != null)
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: OutlinedButton(
                                onPressed: () async {
                                  await widget.onCompleteProfile!(profile);
                                  if (!mounted) return;
                                  setState(() {
                                    future = widget.repository.detail('${profile['id']}');
                                  });
                                  await _loadFile();
                                },
                                child: const Text('تکمیل پرونده پرسنلی'),
                              ),
                            ),
                        ],
                        if (loadingFile) const LinearProgressIndicator(),
                        if (fileError != null) ...[
                          Text(fileError!),
                          TextButton(
                              onPressed: _loadFile,
                              child: const Text('تلاش دوباره')),
                        ],
                        if (widget.fileRepository != null && file != null)
                          PersonnelContractsSlot(
                              file: file,
                              profileId: '${widget.profile['id']}',
                              profile: profile,
                              personnel: widget.repository,
                              canEdit: data['can_edit'] == true &&
                                  profile['needs_employee_details'] != true,
                              repository: widget.fileRepository,
                              onRefresh: () async {
                                await _loadFile();
                                if (mounted) {
                                  setState(() {
                                    future = widget.repository
                                        .detail('${widget.profile['id']}');
                                  });
                                }
                              })
                        else
                          _ContractsCategory(
                              records: records,
                              canEdit: data['can_edit'] == true,
                              onRecords: openRecords),
                      ],
                      if (widget.category == 'benefits')
                        _BenefitsCategory(
                            profile: profile,
                            canEdit: data['can_edit'] == true,
                            onEdit: () async {
                              await Navigator.push<bool>(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => _ProfileEditor(
                                          title: 'حقوق و مزایا',
                                          labels: _benefits,
                                          profile: profile,
                                          revision: '${data['revision']}',
                                          repository: widget.repository)));
                              if (mounted) {
                                setState(() {
                                  future = widget.repository
                                      .detail('${widget.profile['id']}');
                                });
                              }
                            }),
                    ]);
              })));
}

class _EmploymentCategory extends StatelessWidget {
  const _EmploymentCategory({required this.profile});
  final Map<String, dynamic> profile;
  @override
  Widget build(BuildContext context) => Column(children: [
        _CategoryCard(
            title: 'اطلاعات استخدامی',
            icon: Icons.work_outline_rounded,
            color: const Color(0xFF04B985),
            values: {
              'نوع همکاری': _valueOf(profile, 'employment_type'),
              'تاریخ شروع همکاری': _valueOf(profile, 'date_of_joining'),
              'سمت شغلی': _valueOf(profile, 'job_title'),
              'واحد سازمانی': _valueOf(profile, 'department'),
              'کد پرسنلی': _valueOf(profile, 'employee_code'),
            }),
        const SizedBox(height: 10),
        _CategoryCard(
            title: 'وضعیت همکاری',
            icon: Icons.verified_outlined,
            color: const Color(0xFF087CFF),
            values: {
              'وضعیت': _PersonnelList._statuses[PersonnelState.statusOf(profile)]!,
              'نوع استخدام': _valueOf(profile, 'employment_type'),
            }),
      ]);
}

class _ContractsCategory extends StatelessWidget {
  const _ContractsCategory(
      {required this.records, required this.canEdit, required this.onRecords});
  final List<Map> records;
  final bool canEdit;
  final VoidCallback onRecords;
  @override
  Widget build(BuildContext context) => Column(children: [
        _CategoryCard(
            title: 'مدارک مرتبط با قرارداد',
            icon: Icons.description_outlined,
            color: const Color(0xFF04B985),
            values: {
              'وضعیت قرارداد': 'از روی مدارک قابل تعیین نیست',
              'آخرین سند': records.isEmpty
                  ? 'هنوز قراردادی ثبت نشده است'
                  : '${records.first['title']}',
              if (records.isNotEmpty)
                'تاریخ ثبت': '${records.first['record_date']}',
            }),
        const SizedBox(height: 10),
        for (final record in records.take(3))
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _CategoryRow(
                  title: '${record['title']}',
                  subtitle: '${record['record_date']}',
                  icon: Icons.description_outlined,
                  color: const Color(0xFFFF8B1F))),
        const SizedBox(height: 4),
        FilledButton.icon(
            onPressed: onRecords,
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: Text(
                canEdit ? 'مشاهده و مدیریت قراردادها' : 'مشاهده قراردادها')),
      ]);
}

class _BenefitsCategory extends StatelessWidget {
  const _BenefitsCategory(
      {required this.profile, required this.canEdit, required this.onEdit});
  final Map<String, dynamic> profile;
  final bool canEdit;
  final VoidCallback onEdit;
  @override
  Widget build(BuildContext context) => Column(children: [
        _CategoryCard(
            title: 'حقوق و مزایا',
            icon: Icons.account_balance_wallet_outlined,
            color: const Color(0xFFF2485B),
            values: const {
              'وضعیت': 'ثبت موقت اطلاعات مالی',
              'سطح دسترسی': 'فقط مدیر منابع انسانی',
            }),
        const SizedBox(height: 10),
        _CategoryCard(
            title: 'جزئیات پرداخت',
            icon: Icons.payments_outlined,
            color: const Color(0xFFF2485B),
            values: {
              for (final entry in _benefits.entries)
                entry.value: _valueOf(profile, entry.key),
            }),
        if (canEdit) ...[
          const SizedBox(height: 10),
          FilledButton.icon(
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('ثبت و ویرایش حقوق و مزایا')),
        ],
      ]);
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

class _CategoryRow extends StatelessWidget {
  const _CategoryRow(
      {required this.title,
      required this.subtitle,
      required this.icon,
      required this.color});
  final String title, subtitle;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _line)),
      child: Row(children: [
        Icon(icon, color: color, size: 21),
        const SizedBox(width: 9),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(
                  color: _ink, fontSize: 11, fontWeight: FontWeight.w800)),
          Text(subtitle,
              style: const TextStyle(color: Color(0xFF8392B8), fontSize: 10)),
        ])),
        const Icon(Icons.chevron_left_rounded, color: _blue),
      ]));
}

class _ProfileFields extends StatefulWidget {
  const _ProfileFields(
      {required this.title,
      required this.labels,
      required this.profile,
      required this.canEdit,
      required this.revision,
      required this.repository});
  final String title, revision;
  final Map<String, String> labels;
  final Map<String, dynamic> profile;
  final bool canEdit;
  final PersonnelRepository repository;
  @override
  State<_ProfileFields> createState() => _ProfileFieldsState();
}

class _ProfileFieldsState extends State<_ProfileFields> {
  late Map<String, dynamic> profile = widget.profile;
  late String revision = widget.revision;
  late bool canEdit = widget.canEdit;
  bool loading = false;
  String? error;
  bool visibleField(String key) =>
      widget.labels.containsKey(key) &&
      (!_extendedProfileFields.contains(key) || profile.containsKey(key));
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
    if (saved != true || !mounted) return;
    setState(() {
      loading = true;
      error = null;
      canEdit = false;
    });
    try {
      final data = await widget.repository.detail('${profile['id']}');
      if (!mounted) return;
      setState(() {
        profile = Map<String, dynamic>.from(data['profile'] as Map);
        revision = '${data['revision']}';
        canEdit = data['can_edit'] == true;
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
          appBar: _personnelHeader(context, widget.title),
          bottomNavigationBar:
              Column(mainAxisSize: MainAxisSize.min, children: [
            if (canEdit)
              _HrActionBar(
                  label: 'ویرایش اطلاعات',
                  icon: Icons.edit_outlined,
                  onPressed: loading ? null : edit),
            _PersonnelNavigation(company: '${profile['company'] ?? ''}'),
          ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            _ProfileDetailHero(profile: profile, repository: widget.repository),
            const SizedBox(height: 10),
            _ProfileMetricStrip(profile: profile),
            const SizedBox(height: 12),
            if (loading) const LinearProgressIndicator(),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
            for (final group in _profileGroups.entries)
              if (group.value.any(visibleField))
                _HrInfoCard(title: group.key, values: {
                  for (final key in group.value.where(visibleField))
                    widget.labels[key]!: key == 'employee_gender'
                        ? (_genderOptions[profile[key]] ??
                            _valueOf(profile, key))
                        : _valueOf(profile, key),
                }),
          ])));
}

class _ProfileMetricStrip extends StatelessWidget {
  const _ProfileMetricStrip({required this.profile});
  final Map<String, dynamic> profile;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: _line)),
      child: Row(children: [
        _ProfileMetric(
            icon: Icons.verified_outlined,
            title: _valueOf(profile, 'employment_type'),
            subtitle: 'نوع همکاری'),
        _ProfileMetric(
            icon: Icons.apartment_rounded,
            title: _valueOf(profile, 'department'),
            subtitle: 'واحد سازمانی'),
        _ProfileMetric(
            icon: Icons.badge_outlined,
            title: _valueOf(profile, 'employee_code'),
            subtitle: 'کد پرسنلی'),
      ]));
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
  bool get needsEmployee =>
      widget.profile['needs_employee_details'] == true &&
      !widget.repository.localDemo;
  bool _hasField(String key) =>
      widget.labels.containsKey(key) &&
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
        ['department', 'job_title', 'employment_type', 'reports_to']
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
            'دریافت فهرست اطلاعات سازمانی ممکن نشد؛ دوباره فرم را باز کنید.');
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
      return _linkSelect(key, label, {
        if (current.isNotEmpty) current: current,
        ..._personnelLinkOptions(linkOptions, key,
            exclude: key == 'reports_to'
                ? '${widget.profile['employee_code']}'
                : null),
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
      return _linkSelect(key, label, _genderOptions);
    }
    if (key == 'marital_status' || key == 'blood_group') {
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
      return _linkSelect(key, label, const {
        'تمام وقت': 'تمام وقت',
        'پاره وقت': 'پاره وقت',
        'قراردادی': 'قراردادی',
        'کارآموز': 'کارآموز'
      });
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
    final digitLimit = switch (key) {
      'mobile' || 'phone' || 'emergency_phone' => 11,
      'national_id' || 'postal_code' => 10,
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
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9۰-۹٠-٩]')),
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
                'postal_code' => RegExp(r'^[0-9]{10}$').hasMatch(digits)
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
    return Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: AppSelectField(
          label: label,
          labelOutside: true,
          value: current,
          displayValue: options[current] ?? current,
          hint: 'انتخاب کنید',
          enabled: !saving && !loadingOptions,
          onPick: saving || loadingOptions
              ? null
              : () => showAppOptionSheet(context,
                      title: label,
                      current: options[current] ?? current,
                      options: [
                        if (current.isNotEmpty)
                          const AppOption('', 'بدون مقدار'),
                        for (final entry in options.entries)
                          AppOption(entry.key, entry.value)
                      ]),
          onChanged: (value) => setState(() => fields[key]!.text = value),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title.startsWith('ویرایش')
        ? widget.title
        : 'ویرایش ${widget.title}';
    return AsoudFormPage(
        title: title,
        header: _personnelHeader(context, title),
      keepSectionsMounted: true,
        subtitle: _valueOf(widget.profile, 'display_name'),
        formKey: formKey,
        saving: saving,
        error: error,
        onSave: save,
        children: [
          _PersonnelEditorHeading(widget.profile, widget.repository),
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
                  fieldGap: 4,
                  children: [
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
  }
}

class _RecordsPage extends StatefulWidget {
  const _RecordsPage(
      {required this.personId,
      required this.kind,
      required this.canEdit,
      required this.repository,
      required this.records});
  final String personId, kind;
  final bool canEdit;
  final PersonnelRepository repository;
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
      final value = await widget.repository.detail(widget.personId);
      if (!mounted) return;
      setState(() {
        rows = (value['records'] as List).cast<Map>();
        canEdit = value['can_edit'] == true;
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
                    appBar: _personnelHeader(context, 'جزئیات سابقه'),
                    bottomNavigationBar: ready &&
                            widget.canEdit &&
                            value['_can_edit'] == true &&
                            value['pending_sync'] != true
                        ? _HrActionBar(
                            label: 'ویرایش سابقه',
                            icon: Icons.edit_outlined,
                            onPressed: () => edit(value))
                        : null,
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
      'Full-time': 'تمام وقت',
      'Part-time': 'پاره وقت',
      'Contract': 'قراردادی',
      'Intern': 'کارآموز',
      'Internship': 'کارآموزی',
      'Temporary': 'موقت',
      'Permanent': 'دائم',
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
                ? [row['employee_name'], row['designation']]
                    .where((v) => v != null && '$v'.isNotEmpty)
                    .join(' — ')
                : '${row['label'] ?? row['department_name'] ?? row['name']}'
          else
            '$row': _fileLabel('$row'),
    };
