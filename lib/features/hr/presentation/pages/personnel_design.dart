part of 'personnel_page.dart';

const _ink = Color(0xFF24266B);
const _blue = Color(0xFF087CFF);
const _canvas = Color(0xFFF8FBFF);
const _line = Color(0xFFE9EEFA);
const _personnelToolbarHeight = 54.0;

AppBar _personnelHeader(BuildContext context, String title,
        {Widget? action, VoidCallback? onEdit, String? editLabel}) {
    final scope = _DossierScope.of(context);
    final identityHeight = _dossierIdentityHeight(context);
    return AppBar(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      foregroundColor: _ink,
      centerTitle: true,
      toolbarHeight: _personnelToolbarHeight,
      automaticallyImplyLeading: false,
      leading: onEdit == null
          ? action
          : IconButton(
              tooltip: editLabel ?? 'ویرایش $title',
              onPressed: onEdit,
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFFE8F2FD),
                foregroundColor: _blue,
                minimumSize: const Size.square(48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
              ),
              icon: const Icon(Icons.edit_outlined, size: 20),
            ),
      title: Text(title,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
      bottom: scope == null ? null : PreferredSize(
        preferredSize: Size.fromHeight(identityHeight),
        child: SizedBox(height: identityHeight, child: _DossierIdentityHeader(
            profile: scope.profile, repository: scope.repository))),
      actions: [
        IconButton(
            tooltip: 'بازگشت',
            onPressed: () => Navigator.maybePop(context),
            icon: const Directionality(
                textDirection: TextDirection.ltr,
                child: Icon(Icons.chevron_left_rounded)))
      ],
    );
}

String _valueOf(Map profile, String key, [String fallback = '—']) {
  if (key == 'employee_code') {
    final reference = PersonnelReference.fromJson(Map<String, dynamic>.from(profile));
    final code = personnelDisplayCode(reference.hasEffectivePersonnelNumber || reference.identityLinkConflict
        ? reference.displayPersonnelNumber : reference.personnelNumber ?? reference.sharedPersonCode);
    return code == null || code.trim().isEmpty ? 'ثبت نشده' : capEmployeeCode(code);
  }
  if (key == 'reports_to') {
    return capText(profile['reports_to_label']?.toString());
  }
  final label = '${profile['${key}_label'] ?? ''}'.trim();
  // A unit is an id without its label; other raw values are readable text.
  final value = label.isNotEmpty
      ? label
      : key == 'department' && profile.containsKey('department_label')
          ? ''
          : '${profile[key] ?? ''}'.trim();
  if (value.isEmpty ||
      isLocalPersonnelId(value) ||
      value.contains('LOCAL-') ||
      value.contains('personnel-import-')) {
    return fallback;
  }
  if (key == 'birth_date' ||
      key == 'date_of_joining' ||
      key == 'date' ||
      key == 'record_date' ||
      key == 'final_confirmation_date' ||
      key == 'contract_end_date' ||
      key.endsWith('_date')) {
    return formatJalaliIso(value);
  }
  if (key == 'marital_status') return _maritalOptions[value] ?? value;
  if (key == 'employee_gender') return _genderOptions[value] ?? value;
  if (key == 'department' || key == 'job_title') return organizationLabel(value);
  if (key == 'employment_type') return label.isNotEmpty ? label : _fileLabel(value);
  // Phone rows are read-only display: Persian digits; the saved payload stays Latin.
  if (const {'mobile', 'phone', 'secondary_phone', 'emergency_phone', 'national_id', 'postal_code'}
      .contains(key)) {
    return toPersianDigits(value);
  }
  return value;
}

class _PersonnelList extends StatelessWidget {
  const _PersonnelList();
  static const _statuses = {
    'all': 'همه',
    'active': 'فعال',
    'inactive': 'غیرفعال',
    'pending': 'نیازمند تکمیل',
  };

  Map<String, String> _departments(PersonnelState state) => {
    ...state.departments,
    for (final row in state.rows)
      if ('${row['department'] ?? ''}'.isNotEmpty)
        '${row['department']}': _valueOf(row, 'department'),
  };

  Future<void> _department(BuildContext context, PersonnelState state) async {
    final cubit = context.read<PersonnelCubit>();
    Map<String, String> values;
    try {
      values = await cubit.loadDepartments();
    } catch (failure) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failureMessage(failure))));
      }
      return;
    }
    if (!context.mounted) return;
    final value = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => Directionality(
            textDirection: TextDirection.rtl,
            child: SafeArea(
                child: ListView(shrinkWrap: true, children: [
              ListTile(
                  title: const Text('همه واحدها'),
                  onTap: () => Navigator.pop(ctx, '')),
              for (final d in values.entries)
                ListTile(title: Text(d.value), selected: state.department == d.key,
                    onTap: () => Navigator.pop(ctx, d.key)),
            ]))));
    if (value != null && context.mounted) cubit.filter(department: value);
  }

  Future<void> _statusFilter(BuildContext context, PersonnelState state) async {
    final cubit = context.read<PersonnelCubit>();
    final value = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(child: ListView(shrinkWrap: true, children: [
          const ListTile(title: Text('فیلتر وضعیت پرونده')),
          for (final entry in _statuses.entries)
            ListTile(title: Text(entry.value), selected: state.status == entry.key,
                onTap: () => Navigator.pop(ctx, entry.key)),
        ])),
      ),
    );
    if (value != null && context.mounted) cubit.filter(status: value);
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: FutureBuilder<Capabilities>(
          future: capabilitiesOf(context),
          builder: (context, capsSnap) =>
              BlocBuilder<PersonnelCubit, PersonnelState>(
                  builder: (context, state) {
              final cubit = context.read<PersonnelCubit>();
              final caps = capsSnap.data ?? Capabilities.fromRoles(const []);
              // Keep the create entry point available during a failed list
              // refresh. The repository/server still authorizes persistence;
              // offline saves remain drafts in the existing local outbox.
              final canCreatePersonnel = caps.canCreatePersonnel;
              final visible = state.visible;
              return Scaffold(
          backgroundColor: _canvas,
          appBar: _personnelHeader(context, 'پرسنل',
              action: canCreatePersonnel
                  ? Padding(
                      padding: const EdgeInsets.all(9),
                      child: IconButton.filled(
                          style: IconButton.styleFrom(
                              backgroundColor: _blue,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10))),
                          tooltip: 'افزودن پرسنل',
                          icon: const Icon(Icons.add, size: 21),
                          onPressed: () async {
                            final saved = await Navigator.push<bool>(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => PersonnelCreatePage(
                                        company: cubit.company,
                                        repository: cubit.repository)));
                            if (saved == true && context.mounted) {
                              await cubit.refreshAfterRegistration();
                            }
                          }))
                  : null),
          body: RefreshIndicator(
              onRefresh: cubit.load,
              child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      sliver: SliverList.list(children: [
                    Row(children: [
                      IconButton(
                          tooltip: 'فیلتر وضعیت',
                          onPressed: () => _statusFilter(context, state),
                          style: IconButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: _ink),
                          icon:
                              const Icon(Icons.filter_alt_outlined, size: 22)),
                      const SizedBox(width: 8),
                      Expanded(
                          child: TextField(
                              onChanged: (v) => cubit.filter(query: v),
                              style: const TextStyle(fontSize: 12, color: _ink),
                              decoration: InputDecoration(
                                  hintText:
                                      'جستجو در نام، کد پرسنلی، سمت و واحد...',
                                  hintStyle: const TextStyle(
                                      fontSize: 10, color: Color(0xFF9CA9CB)),
                                  suffixIcon: const Icon(Icons.search,
                                      size: 20, color: Color(0xFF8C9BCC)),
                                  filled: true,
                                  fillColor: Colors.white,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 12),
                                  enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide:
                                          const BorderSide(color: _line)),
                                  border: OutlineInputBorder(
                                      borderRadius:
                                          BorderRadius.circular(10))))),
                    ]),
                    const SizedBox(height: 9),
                    Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        runSpacing: -4,
                        children: [
                          for (final entry in _statuses.entries.where(
                              (entry) => entry.key != 'pending' || state.status == 'pending'))
                            Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: ChoiceChip(
                                    label: Text(
                                        '${entry.value} (${toPersianDigits(state.scopedRows.where((r) => PersonnelState.matchesStatus(r, entry.key)).length)})'),
                                    selected: state.status == entry.key,
                                    showCheckmark: false,
                                    selectedColor: entry.key == 'active'
                                        ? const Color(0xFFDBFFF1)
                                        : _blue,
                                    backgroundColor: Colors.white,
                                    side: const BorderSide(color: _line),
                                    labelStyle: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: state.status == entry.key
                                            ? (entry.key == 'active'
                                                ? const Color(0xFF03B67C)
                                                : Colors.white)
                                            : const Color(0xFF8392BB)),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                    onSelected: (_) =>
                                        cubit.filter(status: entry.key))),
                          ActionChip(
                              label: Text(
                                  state.department.isEmpty
                                      ? 'واحد سازمانی'
                                      : _departments(state)[state.department] ?? 'واحد سازمانی',
                                  style: const TextStyle(
                                      fontSize: 10, color: _ink)),
                              onPressed: () => _department(context, state)),
                          PopupMenuButton<String>(
                            tooltip: 'مرتب‌سازی پرسنل',
                            initialValue: state.orderBy,
                            onSelected: (value) => cubit.filter(orderBy: value),
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'name', child: Text('بر اساس نام')),
                              PopupMenuItem(value: 'number', child: Text('بر اساس شماره پرسنلی')),
                            ],
                            icon: const Icon(Icons.sort),
                          ),
                        ]),
                    const SizedBox(height: 8),
                    if (state.offline || state.pendingSync || state.syncFailed)
                      _SyncNotice(
                          offline: state.offline,
                          pending: state.pendingSync,
                          failed: state.syncFailed),
                    if (state.loading) const LinearProgressIndicator(),
                    if (state.error case final failure?)
                      ErrorState(failure: failure, onRetry: cubit.load),
                    if (!state.loading &&
                        state.error == null &&
                        visible.isEmpty)
                      const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text('پرسنلی با این مشخصات وجود ندارد.')),
                      ]),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                          16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
                      sliver: SliverList.builder(
                        itemCount: visible.length,
                        itemBuilder: (context, index) {
                          final person = visible[index];
                          return _PersonnelRow(
                          profile: person,
                          repository: cubit.repository,
                          onTap: () async {
                            await Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) => PersonnelDetailPage(
                                        id: '${person['id']}',
                                        repository: cubit.repository)));
                            if (context.mounted) await cubit.load();
                          });
                        },
                      ),
                    ),
                  ])),
        );
      })));
}

class _PersonnelRow extends StatelessWidget {
  const _PersonnelRow(
      {required this.profile,
      required this.repository,
      required this.onTap});
  final Map<String, dynamic> profile;
  final PersonnelRepository repository;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(13),
            child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                    border: Border.all(color: _line),
                    borderRadius: BorderRadius.circular(13)),
                child: Row(
                    textDirection: TextDirection.ltr,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _PersonnelPhoto(
                          recordId: profile['photo_record'] as String?,
                          repository: repository,
                          size: 56),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Column(
                              textDirection: TextDirection.ltr,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(_valueOf(profile, 'display_name'),
                                maxLines: 2,
                                style: const TextStyle(
                                    color: _ink,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w900)),
                            const SizedBox(height: 3),
                            Text(_jobOf(profile),
                                style:
                                    const TextStyle(color: _ink, fontSize: 10)),
                            Text(_unitOf(profile),
                                style: const TextStyle(
                                    color: Color(0xFF7A8DBB), fontSize: 10)),
                            capValueText(
                                _valueOf(profile, 'employee_code'),
                                maxLines: 1,
                                style: const TextStyle(
                                    color: Color(0xFF7A8DBB), fontSize: 10)),
                            if (profile['identity_review_required'] == true)
                              const Text('هویت نیازمند بررسی',
                                  style: TextStyle(
                                      color: AsoudColors.warning, fontSize: 10)),
                          ])),
                      const SizedBox(width: 5),
                      _EmploymentStatus(
                          status: PersonnelState.statusOf(profile),
                          label: (profile['collaboration_status'] as Map?)?['label']
                              ?.toString()),
                    ])),
          )));
}

class _EmploymentStatus extends StatelessWidget {
  const _EmploymentStatus({required this.status, this.label});
  final String status;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'pending' => AsoudColors.warning,
      'inactive' => const Color(0xFFEE5370),
      'unregistered' => const Color(0xFF536B8D),
      _ => const Color(0xFF04B985),
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
      const SizedBox(width: 5),
      Flexible(child: Text(label ?? _PersonnelList._statuses[status]!,
          style: TextStyle(
              fontSize: 10, color: color, fontWeight: FontWeight.w800))),
    ]);
  }
}
