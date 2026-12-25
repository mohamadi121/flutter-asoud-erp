part of 'personnel_page.dart';

class _PersonnelOverview extends StatefulWidget {
  const _PersonnelOverview(
      {required this.tab,
      required this.onTab,
      this.imagePicker,
      required this.profile,
      required this.records,
      required this.repository,
      required this.onProfile,
      required this.onCategory,
      required this.onPhotoSaved,
      required this.canEditPhoto,
      required this.canRemovePhoto,
      required this.onRecords,
      required this.onRecord,
      this.canEdit = false,
      this.file,
      this.fileRepository});
  final Map<String, dynamic> profile;
  final int tab;
  final ValueChanged<int> onTab;
  final ImagePicker? imagePicker;
  final List<Map> records;
  final PersonnelRepository repository;
  final PersonnelFile? file;
  final PersonnelFileRepository? fileRepository;
  final bool canEdit;
  final bool canEditPhoto;
  final bool canRemovePhoto;
  final VoidCallback onPhotoSaved;
  final ValueChanged<String> onCategory;
  final void Function(String, Map<String, String>) onProfile;
  final ValueChanged<String> onRecords;
  final ValueChanged<Map> onRecord;
  @override
  State<_PersonnelOverview> createState() => _PersonnelOverviewState();
}

class _PersonnelOverviewState extends State<_PersonnelOverview> {
  int get tab => widget.tab;
  bool showTenure = false;
  String? explained;

  // Older servers, cached copies and the demo have no `cards`.
  bool get _hasServerAttendance =>
      widget.fileRepository != null &&
      widget.file?.raw['legacy_source'] != true &&
      (widget.file?.cards.containsKey('attendance') ?? false);

  Future<void> _openAttendance() async {
    if (!_hasServerAttendance) return widget.onRecords('attendance');
    await Navigator.push<void>(context, MaterialPageRoute(
      builder: (_) => _AttendancePage(
          profileId: '${widget.profile['id']}',
          repository: widget.fileRepository!,
          onManage: () => widget.onRecords('attendance')),
    ));
  }

  void _openActivity() => Navigator.push<void>(context, MaterialPageRoute(
        builder: (_) => _ActivityFeedPage(file: widget.file!),
      ));

  Future<void> _openBackground(_PersonnelBackground section) async {
    final id = '${widget.profile['id']}';
    if (section == _PersonnelBackground.insurance &&
        !widget.repository.localDemo && !isLocalPersonnelId(id)) {
      await Navigator.push<void>(context, MaterialPageRoute(
        builder: (_) => PersonnelInsurancePage(
          personnelId: id,
          canEdit: widget.canEdit,
          repository: PersonnelInsuranceRepository(widget.repository.client),
        ),
      ));
      return;
    }
    final repository = widget.fileRepository;
    if (section != _PersonnelBackground.insurance && repository != null &&
        widget.file?.raw['background_available'] == true && !widget.repository.localDemo) {
      await Navigator.push<void>(context, MaterialPageRoute(
        builder: (_) => _PersonnelBackgroundEditorPage(
          personnelId: id, section: section, repository: repository, canEdit: widget.canEdit,
          employeeId: widget.file?.reference.employeeId,
          companyId: widget.file?.reference.companyId,
        ),
      ));
      return;
    }
    final openDocuments = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => _PersonnelBackgroundPage(
              section: section,
              file: widget.file,
            )));
    if (mounted && openDocuments == true) selectTab(3);
  }
  void selectTab(int value) => widget.onTab(value);

  Widget _header(Map<String, dynamic> profile) {
    final header = widget.file?.header;
    final photo = widget.file?.detail.isNotEmpty == true
        ? header?.photoRecord
        : header?.photoRecord ?? profile['photo_record'] as String?;
    final id = '${profile['id']}';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F2FD),
        border: Border.all(color: const Color(0xFFBDD9FC)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(children: [
        DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFBDD9FC)),
          ),
          child: _PersonnelPhoto(
            key: const ValueKey('personnel-file-portrait'),
            recordId: photo,
            repository: widget.repository,
            size: 130,
            portrait: true,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFD6F3E8),
              borderRadius: BorderRadius.circular(20),
            ),
            child: _collaborationStatus(profile),
          ),
          const SizedBox(height: 5),
          Text(_valueOf(profile, 'display_name'),
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _ink, fontSize: 17, fontWeight: FontWeight.w800)),
          Text(_jobOf(profile),
              style: const TextStyle(color: _ink, fontSize: 12)),
          Text(_unitOf(profile),
              style: const TextStyle(color: Color(0xFF536B8D), fontSize: 11)),
          capValueText('کد پرسنلی: ${_valueOf(profile, 'employee_code')}',
              maxLines: 2,
              style: const TextStyle(color: Color(0xFF536B8D), fontSize: 10)),
          if (profile['identity_link_conflict'] == true)
            const Text('پیوند هویت این پرونده نیازمند بررسی است.',
                style: TextStyle(color: Color(0xFF536B8D), fontSize: 10)),
          Text('نوع همکاری: ${_typeOf(profile)}',
              style: const TextStyle(color: Color(0xFF536B8D), fontSize: 10)),
          Text('سابقه همکاری: ${_tenureOf(profile, widget.file)}',
              style: const TextStyle(color: Color(0xFF536B8D), fontSize: 10)),
          PersonnelPortraitControls(
            id: id, photo: photo, repository: widget.repository,
            canAdd: widget.canEditPhoto, canRemove: widget.canRemovePhoto,
            onSaved: widget.onPhotoSaved, imagePicker: widget.imagePicker,
          ),
        ])),
      ]),
    );
  }

  /// The text of each card the server described; the others keep the values
  /// derived from the older keys.
  Map<String, String> _serverCards(PersonnelFile file) {
    String? card(String key, String Function(OverviewCard card) text) {
      final value = file.cards[key];
      return value == null ? null : text(value);
    }

    String count(Object? value) =>
        value is num ? toPersianDigits('${value.toInt()}') : capEmpty;
    final texts = <String, String?>{
      'سابقه همکاری': card('tenure', (c) => cardStateText(c,
          zero: 'کمتر از یک ماه',
          ok: (v) => v['value'] is Map
              ? ServiceLength.fromJson(
                  Map<String, dynamic>.from(v['value'] as Map)).label
              : capEmpty)),
      'پایان قرارداد': card('contract_end', (c) => cardStateText(c, ok: (v) {
            final end = '${v['end_date'] ?? ''}';
            if (end.isEmpty) return 'بدون تاریخ پایان';
            return switch (v['contract_state']) {
              'expired' => '${capDate(end)} · منقضی',
              'upcoming' => '${capDate(end)} · آینده',
              _ => capDate(end),
            };
          })),
      'مانده مرخصی': card('leave', (c) => cardStateText(c,
          zero: '۰ روز',
          ok: (v) => file.leave.isNotEmpty
              ? file.leave.map((row) =>
                  '${row.leaveType}: ${_days(row.remainingLeaves)} روز').join('\n')
              : v['remaining'] is num
                  ? '${_days((v['remaining'] as num).toDouble())} روز'
                  : capEmpty)),
      'غیبت و تأخیر': card('attendance', (c) => cardStateText(c,
          zero: 'بدون غیبت و تأخیر',
          ok: (v) => [
                '${count(v['absent'])} غیبت',
                '${count(v['late_entries'])} تأخیر',
                if (v['early_exits'] is num && (v['early_exits'] as num) > 0)
                  '${count(v['early_exits'])} خروج زودهنگام',
              ].join(' · '))),
      'درخواست‌های باز': card('open_requests',
          (c) => cardStateText(c, ok: (v) => count(v['count']))),
      'مدارک نیازمند پیگیری': card('documents_followup', (c) => cardStateText(c,
          notRecorded: 'مدرکی ثبت نشده', ok: (v) => count(v['count']))),
    };
    return {
      for (final entry in texts.entries)
        if (entry.value != null) entry.key: entry.value!,
    };
  }

  static String _days(double value) => toPersianDigits(
      value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), ''));

  Widget _explanation(String title, String text, {VoidCallback? onClose, Widget? action}) =>
      Card(
        color: Colors.white,
        child: ListTile(
          title: Text(title),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text),
            if (action != null) action,
          ]),
          trailing: IconButton(
            tooltip: 'بستن توضیح',
            onPressed: onClose,
            icon: const Icon(Icons.close),
          ),
        ),
      );

  Widget _summary() {
    final file = widget.file;
    final valid = (file?.contracts ?? const <ContractSummary>[])
        .where((row) => row.state == 'active' || row.state == 'expired')
        .toList()..sort((a, b) => b.startDate.compareTo(a.startDate));
    final contract =
        valid.where((row) => row.state == 'active').firstOrNull ?? valid.firstOrNull;
    final leave = file?.leave;
    final attendance = file?.attendance;
    final hasAttendance = attendance != null &&
        (attendance.present + attendance.absent + attendance.onLeave +
            attendance.halfDay + attendance.lateEntries + attendance.earlyExits > 0);
    final documents = file?.documents;
    final followUp = file?.documentFollowupCount ?? ((documents?.isEmpty ?? true)
        ? null
        : documents!.where((row) =>
            ['pending', 'expired', 'expiring'].contains(row.status)).length);
    final requests = file?.openRequests;
    final requestCount = switch (requests?['state']) {
      'ready' => toPersianDigits('${requests!['count']}'),
      'forbidden' => 'دسترسی ندارید',
      'error' => 'دریافت ناموفق',
      _ => capEmpty,
    };
    final urgentDocuments = documents?.any((row) =>
        row.status == 'expired' || row.status == 'expiring') ?? false;
    String sectionValue(String key, String value) =>
        switch (file?.sectionStates[key]) {
          'forbidden' => 'دسترسی ندارید',
          'error' => 'دریافت ناموفق',
          'unavailable' => capEmpty,
          _ => value,
        };
    final leaveValue = leave == null || leave.isEmpty
        ? capEmpty
        : leave.map((row) {
            final days = row.remainingLeaves.toStringAsFixed(2)
                .replaceFirst(RegExp(r'\.?0+$'), '');
            return '${row.leaveType}: ${toPersianDigits(days)} روز';
          }).join('\n');
    final items = <(String, String, IconData, Color, VoidCallback?)>[
      ('سابقه همکاری', file == null ? '—' : serviceLengthLabel(file),
        Icons.calendar_month_outlined, const Color(0xFF176CC4),
        () => setState(() => showTenure = !showTenure)),
      ('پایان قرارداد', file?.contractsVisible == false &&
            widget.profile['needs_employee_details'] != true ? 'دسترسی ندارید' : contract?.state == 'expired'
            ? '${capDate(contract!.endDate)} · منقضی'
            : contract?.state == 'active' && contract!.endDate.isEmpty
                ? 'بدون تاریخ پایان'
                : capDate(contract?.endDate ?? ''),
        contract?.state == 'expired' ? Icons.warning_amber_rounded : Icons.description_outlined,
        const Color(0xFF7752BC),
        () => widget.onCategory('contracts')),
      ('مانده مرخصی', sectionValue('leave', leaveValue), Icons.event_available_outlined,
        const Color(0xFF157950), () => setState(() => explained = 'leave')),
      ('غیبت و تأخیر', sectionValue('attendance', !hasAttendance ? capEmpty :
        '${toPersianDigits(attendance.absent)} غیبت · ${toPersianDigits(attendance.lateEntries)} تأخیر'),
        Icons.schedule, const Color(0xFFA45910), _openAttendance),
      ('درخواست‌های باز', requestCount, Icons.assignment_outlined, const Color(0xFF197C8E),
        () => setState(() => explained = 'requests')),
      ('مدارک نیازمند پیگیری', sectionValue('documents', followUp == null ? capEmpty : toPersianDigits(followUp)),
        urgentDocuments ? Icons.warning_amber_rounded : Icons.folder_open_outlined,
        const Color(0xFFAA4168), () => selectTab(3)),
    ];
    final server = file == null ? const <String, String>{} : _serverCards(file);
    String shown(int index) => server[items[index].$1] ?? items[index].$2;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      capSectionTitle('وضعیت در یک نگاه'),
      for (var i = 0; i < items.length; i += 2)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var j = i; j <= i + 1; j++) ...[
              if (j > i) const SizedBox(width: 8),
              Expanded(child: _PersonnelOverviewMetric(
                title: items[j].$1, value: shown(j), icon: items[j].$3,
                color: items[j].$4, onTap: items[j].$5,
                selected: j == 0 && showTenure,
              )),
            ],
          ])),
        ),
      if (showTenure)
        _explanation('سابقه همکاری', 'سابقه از تاریخ شروع همکاری محاسبه می‌شود.',
            onClose: () => setState(() => showTenure = false),
            action: TextButton(
                onPressed: () => widget.onCategory('employment'),
                child: const Text('اطلاعات استخدامی'))),
      // The file has no list of its own for these two.
      if (explained case final section?)
        _explanation(
            section == 'leave' ? 'مانده مرخصی' : 'درخواست‌های باز',
            section == 'leave'
                ? '${shown(2)}\nمانده از تخصیص مرخصی در منابع انسانی خوانده می‌شود.'
                : '${shown(4)}\nجزئیات و پیگیری درخواست‌ها در کارتابل است.',
            onClose: () => setState(() => explained = null)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _header(p),
      const SizedBox(height: 10),
      Row(spacing: 5, children: [
            for (final (i, label)
                in ['نمای کلی', 'اطلاعات پرسنلی', 'سوابق', 'مدارک'].indexed)
              Expanded(
                  child: Semantics(
                    selected: tab == i,
                    button: true,
                    child: InkWell(
                      onTap: () => selectTab(i),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
                          decoration: BoxDecoration(
                              color: tab == i ? _blue : const Color(0xFFEDF4FF),
                              borderRadius: BorderRadius.circular(10)),
                          child: Text(label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: tab == i
                                      ? Colors.white
                                      : const Color(0xFF536B8D))))))),
          ]),
      const SizedBox(height: 10),
      if (tab == 0) ...[
        _summary(),
        const SizedBox(height: 10),
        PersonnelActivityFeedSlot(
            records: widget.records,
            onRecord: widget.onRecord,
            activity: widget.file?.activity,
            state: widget.file?.cards['activity'],
            onActivity: widget.file == null ? null : _openActivity),
      ],
      if (tab == 1) ...[
        for (final item in [
          ('اطلاعات فردی', Icons.badge_outlined, const Color(0xFF7855C2)),
          ('اطلاعات سازمانی', Icons.apartment_rounded, _blue),
          ('اطلاعات استخدامی', Icons.work_outline, const Color(0xFF087B5A)),
          ('قراردادها', Icons.edit_document, const Color(0xFFA65D17)),
          ('حقوق و مزایا', Icons.account_balance_wallet_outlined, const Color(0xFF217D93)),
          ('حضور و غیاب', Icons.event_available_outlined, const Color(0xFF7855C2)),
          if (!isLocalPersonnelId('${widget.profile['id']}'))
            ('اطلاعات بانکی', Icons.account_balance_outlined, const Color(0xFF217D93)),
        ])
          _PersonnelInfoSection(
            title: item.$1,
            icon: item.$2,
            color: item.$3,
            onTap: () => switch (item.$1) {
              'اطلاعات فردی' => widget.onProfile(item.$1, _personal),
              'اطلاعات سازمانی' => widget.onProfile(item.$1, _organization),
              'اطلاعات استخدامی' => widget.onCategory('employment'),
              'قراردادها' => widget.onCategory('contracts'),
              'حقوق و مزایا' => widget.onCategory('benefits'),
              'اطلاعات بانکی' => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                      builder: (_) => PersonnelBankPage(
                          profileId: '${widget.profile['id']}',
                          personName: _valueOf(widget.profile, 'display_name', ''),
                          repository: widget.repository,
                          canEdit: widget.canEdit))),
              _ => _openAttendance(),
            },
          ),
        for (final (label, icon, groups) in const [
          ('ارتباطی و نشانی', Icons.contact_phone_outlined,
            ['راه‌های ارتباطی', 'آدرس و موقعیت']),
          ('اطلاعات خانوادگی', Icons.family_restroom_outlined, ['اطلاعات خانوادگی']),
          ('تماس اضطراری', Icons.emergency_outlined, ['تماس اضطراری']),
        ])
          _PersonnelInfoSection(
              title: label, icon: icon, color: const Color(0xFF7855C2),
              onTap: () => widget.onProfile(label, _personalSection(groups))),
        for (final section in _PersonnelBackground.values)
          _PersonnelInfoSection(
              title: section.title, icon: section.icon, color: const Color(0xFF217D93),
              onTap: () => _openBackground(section)),
      ],
      if (tab == 2 || tab == 3)
        for (final kind in (tab == 2
            ? ['attendance', 'evaluation', 'history']
            : ['document', 'photo']))
          Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _SummaryTile(
                  title: personnelRecordKindLabel(kind),
                  value:
                      formatCount(widget.records.where((r) => r['kind'] == kind).length, 'مورد ثبت‌شده'),
                  icon: kind == 'photo'
                      ? Icons.photo_outlined
                      : Icons.folder_outlined,
                  color: _blue,
                  onTap: () => widget.onRecords(kind))),
      if (tab == 3)
        PersonnelDocumentsSlot(file: widget.file, personnel: widget.repository),
      if (tab == 2 && _hasServerAttendance)
        TextButton(
          onPressed: _openAttendance,
          child: const Text('جست‌وجوی حضور و غیاب در بازهٔ تاریخ'),
        ),
      if (tab == 2 && widget.file != null) ...[
        _HistorySection(file: widget.file!),
        TextButton(
          onPressed: _openActivity,
          child: const Text('مشاهده همه فعالیت‌ها'),
        ),
      ],
    ]);
  }
}

enum _PersonnelBackground {
  education('تحصیلات', 'education', Icons.school_outlined),
  work('سوابق کاری', 'previous_work', Icons.work_history_outlined),
  insurance('بیمه', '', Icons.health_and_safety_outlined);

  const _PersonnelBackground(this.title, this.key, this.icon);
  final String title, key;
  final IconData icon;
}

class _PersonnelBackgroundPage extends StatelessWidget {
  const _PersonnelBackgroundPage({required this.section, this.file});

  final _PersonnelBackground section;
  final PersonnelFile? file;

  @override
  Widget build(BuildContext context) {
    final education = file?.personal.education ?? const <EducationRow>[];
    final work = file?.personal.previousWork ?? const <PreviousWork>[];
    final unavailable = file == null || !file!.raw.containsKey('personal');
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _canvas,
        appBar: _personnelHeader(context, section.title),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (section == _PersonnelBackground.education)
            if (education.isEmpty)
              Text(unavailable ? 'اطلاعات تحصیلی از پرونده دریافت نشد.'
                  : 'اطلاعات تحصیلی ثبت نشده است.')
            else
              for (final row in education)
                CapRows(values: {
                  'مدرک': capText(row.qualification),
                  'دانشگاه یا مرکز آموزشی': capText(row.school),
                  'رشته': capText(row.major),
                  'سطح تحصیلات': switch (row.level) {
                    'Under Graduate' => 'پیش از کارشناسی',
                    'Graduate' => 'کارشناسی',
                    'Post Graduate' => 'تحصیلات تکمیلی',
                    _ => capText(row.level),
                  },
                  'سال فراغت از تحصیل': row.yearOfPassing == null
                      ? capEmpty : toPersianDigits('${row.yearOfPassing}'),
                }),
          if (section == _PersonnelBackground.work)
            if (work.isEmpty)
              Text(unavailable ? 'سوابق کاری از پرونده دریافت نشد.'
                  : 'سابقهٔ کاری پیشین ثبت نشده است.')
            else
              for (final row in work)
                CapRows(values: {
                  'محل کار': capText(row.company),
                  'عنوان شغلی': capText(row.designation),
                  'مدت همکاری': capText(toPersianDigits(row.experience)),
                }),
          if (section == _PersonnelBackground.insurance) ...[
            const Text('اطلاعات بیمه از پروندهٔ فعلی دریافت نمی‌شود.'),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('مشاهدهٔ مدارک پرونده'),
            ),
          ],
        ]),
      ),
    );
  }
}

/// The server's label wins; it is never derived again here.
Widget _collaborationStatus(Map<String, dynamic> profile,
    [CollaborationStatus? server]) {
  final state = PersonnelState.collaborationOf(profile);
  // Pages without the file read the same server value from the profile row.
  final row = profile['collaboration_status'];
  if (server == null && row is Map && '${row['label'] ?? ''}'.isNotEmpty) {
    final code = row['code'];
    return _EmploymentStatus(
      status: code == 'active' ? 'active'
          : code == 'unlinked' || code == 'unknown' ? 'unregistered' : 'inactive',
      label: '${row['label']}',
    );
  }
  return _EmploymentStatus(
    status: server != null
        ? server.code == 'active' ? 'active'
            : server.code == 'unlinked' || server.code == 'unknown' ? 'unregistered' : 'inactive'
        : state == 'Active' ? 'active' : state.isEmpty ? 'unregistered' : 'inactive',
    label: server?.label ?? PersonnelState.collaborationLabel(state),
  );
}

class _PersonnelOverviewMetric extends StatelessWidget {
  const _PersonnelOverviewMetric({
    required this.title, required this.value, required this.icon,
    required this.color, required this.onTap, required this.selected,
  });
  final String title, value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => Material(
    color: Color.alphaBlend(color.withValues(alpha: .10), Colors.white),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(13),
      side: selected ? BorderSide(color: color) : BorderSide.none,
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: onTap, child: Padding(
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: color, size: 17),
          const SizedBox(width: 5),
          Expanded(child: Text(title, style: const TextStyle(color: _ink, fontSize: 11))),
        ]),
        const SizedBox(height: 8),
        Text(value, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w800)),
      ]),
    )),
  );
}

class _ProfileMetric extends StatelessWidget {
  const _ProfileMetric(
      {required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Expanded(
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Row(children: [
            Icon(icon, size: 20, color: _blue),
            const SizedBox(width: 5),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 10,
                          color: _ink,
                          fontWeight: FontWeight.w800)),
                  Text(subtitle,
                      style: const TextStyle(
                          fontSize: 8, color: Color(0xFF8493B9))),
                ])),
          ])));
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile(
      {required this.title,
      required this.value,
      required this.icon,
      required this.color,
      this.onTap});
  final String title, value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
      color: color.withValues(alpha: .055),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: color.withValues(alpha: .13))),
              child: Row(textDirection: TextDirection.ltr, children: [
                Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                        color: color.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(9)),
                    child: Icon(icon, color: color, size: 21)),
                const SizedBox(width: 9),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                      Tooltip(
                        message: value,
                        child: Text(value,
                            maxLines: 2,
                            softWrap: true,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: _ink,
                                fontSize: 10,
                                fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(height: 3),
                      Tooltip(
                        message: title,
                        child: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Color(0xFF8192B9), fontSize: 9)),
                      ),
                    ])),
              ]))));
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.record, required this.onTap});
  final Map record;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(
      onTap: onTap,
      child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 5),
          decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _line))),
          child: Row(children: [
            Icon(capEventIcon('${record['kind']}', '${record['title']}'),
                size: 17, color: capEventColor('${record['kind']}')),
            const SizedBox(width: 9),
            Expanded(
                child: Text('${record['title']}',
                    style: const TextStyle(fontSize: 11, color: _ink))),
            capValueText(capDate('${record['record_date'] ?? ''}'),
                style: const TextStyle(fontSize: 10, color: Color(0xFF8392B8))),
            const Icon(Icons.chevron_left_rounded, size: 15, color: AsoudColors.muted),
          ])));
}
