part of 'personnel_page.dart';

class PersonnelActivityFeedSlot extends StatelessWidget {
  const PersonnelActivityFeedSlot({
    required this.records,
    required this.onRecord,
    this.activity,
    this.onActivity,
    this.state,
    super.key,
  });

  final List<Map> records;
  final ValueChanged<Map> onRecord;
  final List<ActivityItem>? activity;
  final VoidCallback? onActivity;
  final OverviewCard? state;

  String get _emptyText => switch (state?.state) {
        'not_permitted' => 'دسترسی مجاز نیست',
        'not_configured' => 'راه‌اندازی نشده',
        'unavailable' => state!.reason == 'error'
            ? 'دریافت ناموفق'
            : 'اطلاعات در دسترس نیست',
        _ => 'فعالیتی ثبت نشده است',
      };

  @override
  Widget build(BuildContext context) {
    // Only include authorized events that have an actual detail route.
    final recent = records.where((row) =>
        const {'document', 'history', 'evaluation'}.contains(row['kind']) &&
        '${row['name'] ?? ''}'.isNotEmpty &&
        '${row['title'] ?? ''}'.trim().isNotEmpty &&
        DateTime.tryParse('${row['record_date'] ?? ''}') != null).toList()
      ..sort((a, b) => '${b['record_date']}'.compareTo('${a['record_date']}'));
    final events = (activity ?? const <ActivityItem>[]).where((row) =>
        DateTime.tryParse(row.date) != null &&
        row.kind != 'attendance' &&
        row.title.trim().isNotEmpty);
    final shown = events.isEmpty ? recent.take(3) : events.take(3).map((row) => {
          'title': row.title,
          'record_date': row.date,
          'kind': row.kind,
        });
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: const BorderSide(color: _line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.history_rounded, color: _blue, size: 17),
            const SizedBox(width: 6),
            const Expanded(child: Text('آخرین فعالیت‌های مهم',
                style: TextStyle(color: _ink, fontSize: 13, fontWeight: FontWeight.w800))),
            if (shown.isNotEmpty)
              Text('${toPersianDigits(shown.length)} مورد اخیر',
                  style: const TextStyle(color: AsoudColors.muted, fontSize: 10)),
          ]),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_emptyText, style: const TextStyle(fontSize: 11)),
            ),
          for (final record in shown)
            _ActivityRow(
              record: record,
              onTap: events.isEmpty ? () => onRecord(record) : onActivity,
            ),
        ]),
      ),
    );
  }
}

class _CapActivity extends StatelessWidget {
  const _CapActivity({required this.activity});
  final ActivityItem activity;

  @override
  Widget build(BuildContext context) {
    final color = capEventColor(activity.kind);
    final caption = [
      if (activity.details.isNotEmpty) capDetails(activity.details),
      if (activity.by.isNotEmpty) 'توسط ${activity.by}',
    ].join(' · ');

    return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                      color: color.withValues(alpha: .09),
                      borderRadius: BorderRadius.circular(8)),
                  child: Icon(capEventIcon(activity.kind, activity.title),
                      size: 18, color: color)),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(activity.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800)),
                    if (caption.isNotEmpty)
                      Text(caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11)),
                  ])),
              const SizedBox(width: 6),
              capValueText(formatJalaliDateTimeIso(activity.date),
                  maxLines: 1,
                  style:
                      const TextStyle(fontSize: 10, color: AsoudColors.muted)),
            ])));
  }
}

class _ActivityFeedPage extends StatelessWidget {
  const _ActivityFeedPage({required this.file});
  final PersonnelFile file;

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          backgroundColor: _canvas,
          appBar: _personnelHeader(context, 'آخرین فعالیت‌ها'),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (file.activity.isEmpty) const Text('هنوز فعالیتی ثبت نشده است.'),
            for (final activity in file.activity)
              _CapActivity(activity: activity),
          ])));
}

const _historyKinds = {
  'joining': 'استخدام',
  'period': 'دوره همکاری',
  'status': 'وضعیت همکاری',
  'unit': 'واحد',
  'position': 'جایگاه',
  'manager': 'مدیر',
  'employment_type': 'نوع همکاری',
  'internal': 'سابقه سازمانی',
  'promotion': 'ارتقا',
  'transfer': 'انتقال',
  'contract': 'قرارداد',
  'contract_change': 'تغییر قرارداد',
  'salary': 'حقوق',
  'bank': 'اطلاعات بانکی',
  'core': 'اطلاعات اصلی',
  'planned_exit': 'پایان برنامه‌ریزی‌شده',
  'relieving': 'پایان همکاری',
};

/// The history carries the stored country name, not its label.
String _historyValue(String field, String value) =>
    value == 'Iran' && const {'nationality', 'residence_country'}.contains(field)
        ? 'ایران'
        : _historyText(capText(value));

String _historyText(String value) => toPersianDigits(value.replaceAllMapped(
    RegExp(r'\d{4}-\d{2}-\d{2}'), (match) => capDate(match[0]!)));

List<String> _historyLines(HistoryEvent event) {
  if (event.changes.isEmpty) {
    // A bank entry never falls back to free text, which could hold a number.
    return event.kind == 'bank' || event.details.isEmpty
        ? const []
        : [_historyText(capDetails(event.details))];
  }
  return [
    for (final change in event.changes)
      // Only the bank's own name is shown; account and card numbers never are.
      if (event.kind == 'bank' && change.field != 'bank_name')
        '${change.label} تغییر کرد'
      else if (change.oldValue.isEmpty && change.newValue.isEmpty)
        change.label
      else
        '${change.label}: ${_historyValue(change.field, change.oldValue)} ← '
            '${_historyValue(change.field, change.newValue)}',
  ];
}

/// Recorded changes of the file, newest first, grouped by Jalali year.
class _HistorySection extends StatefulWidget {
  const _HistorySection({required this.file});
  final PersonnelFile file;
  @override
  State<_HistorySection> createState() => _HistorySectionState();
}

class _HistorySectionState extends State<_HistorySection> {
  static const _step = 20;
  String kind = '';
  int limit = _step;

  @override
  Widget build(BuildContext context) {
    final events = widget.file.history;
    final state = widget.file.sectionStates['history'];
    final kinds = {for (final event in events) event.kind};
    final filtered = [
      for (final event in events)
        if (kind.isEmpty || event.kind == kind) event
    ];
    String? year;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      capSectionTitle('تاریخچه تغییرات'),
      if (state == 'forbidden')
        const Text('دسترسی مجاز نیست')
      else if (state == 'error' || state == 'unavailable')
        const Text('اطلاعات تاریخچه در دسترس نیست')
      else if (events.isEmpty)
        const Text('هنوز تغییری ثبت نشده است'),
      if (state == 'partial')
        const Text('بخشی از تاریخچه برای شما قابل مشاهده نیست.',
            style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
      if (kinds.length > 1)
        Wrap(spacing: 6, children: [
          for (final entry in {
            '': 'همه',
            for (final key in kinds) key: _historyKinds[key] ?? 'سایر',
          }.entries)
            ChoiceChip(
                label: Text(entry.value, style: const TextStyle(fontSize: 10)),
                selected: kind == entry.key,
                onSelected: (_) => setState(() {
                      kind = entry.key;
                      limit = _step;
                    })),
        ]),
      for (final event in filtered.take(limit)) ...[
        if (_yearOf(event.date) case final next when next != year)
          Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Text(year = next,
                  style: const TextStyle(
                      color: _ink, fontWeight: FontWeight.w800, fontSize: 12))),
        Card(
          color: Colors.white,
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(event.title,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              for (final line in _historyLines(event))
                Text(line, style: const TextStyle(fontSize: 11)),
              const SizedBox(height: 4),
              Text(
                  [
                    capDate(event.date),
                    if (event.by.isNotEmpty) 'توسط ${event.by}',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 10, color: AsoudColors.muted)),
            ]),
          ),
        ),
      ],
      if (filtered.length > limit)
        TextButton(
            onPressed: () => setState(() => limit += _step),
            child: const Text('نمایش بیشتر')),
      if (widget.file.historyTruncated)
        const Text('فقط تغییرات اخیر نمایش داده می‌شود.',
            style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
    ]);
  }

  String _yearOf(String date) {
    final shown = formatJalaliIso(date);
    return shown.length < 4 ? 'بدون تاریخ' : 'سال ${shown.substring(0, 4)}';
  }
}

/// Attendance and check-ins from `get_attendance`, for a date range.
class _AttendancePage extends StatefulWidget {
  const _AttendancePage(
      {required this.profileId, required this.repository, this.initialFrom, this.initialTo});
  final String profileId;
  final PersonnelFileRepository repository;
  final String? initialFrom, initialTo;
  @override
  State<_AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<_AttendancePage> {
  final from = TextEditingController(), to = TextEditingController();
  final search = TextEditingController();
  AttendancePage? page;
  List<AttendanceDay> rows = const [];
  String? error;
  bool loading = false;
  int generation = 0;
  String dayFilter = 'all';
  String? selectedDay;
  // The range of the rows on screen; the fields may have been edited since.
  String? loadedFrom, loadedTo, loadedQuery;

  @override
  void didUpdateWidget(_AttendancePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.profileId != oldWidget.profileId || widget.repository != oldWidget.repository) {
      generation++;
      page = null; rows = const []; loading = false; selectedDay = null;
      from.text = widget.initialFrom ?? ''; to.text = widget.initialTo ?? '';
      _load();
    }
  }

  @override
  void initState() {
    super.initState();
    from.text = widget.initialFrom ?? '';
    to.text = widget.initialTo ?? '';
    from.addListener(_clearSelectedDay);
    to.addListener(_clearSelectedDay);
    search.addListener(_clearSelectedDay);
    _load();
  }

  void _clearSelectedDay() {
    if (selectedDay != null) setState(() => selectedDay = null);
  }

  @override
  void dispose() {
    generation++;
    from.dispose();
    to.dispose();
    search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (loading) return;
    final request = ++generation;
    final requestedQuery = more ? loadedQuery : toLatinDigits(search.text.trim());
    setState(() {
      loading = true;
      error = null;
      if (!more) selectedDay = null;
    });
    try {
      final next = await widget.repository.attendance(widget.profileId,
          fromDate: more ? loadedFrom : from.text.isEmpty ? null : from.text,
          toDate: more ? loadedTo : to.text.isEmpty ? null : to.text,
          query: requestedQuery,
          dayFilter: dayFilter,
          start: more ? rows.length : 0);
      if (!mounted || request != generation) return;
      setState(() {
        page = next;
        rows = more ? [...rows, ...next.rows] : next.rows;
        loadedFrom = next.fromDate.isEmpty ? null : next.fromDate;
        loadedTo = next.toDate.isEmpty ? null : next.toDate;
        if (!more) loadedQuery = requestedQuery;
        if (!more) {
          from.text = next.fromDate;
          to.text = next.toDate;
        }
      });
    } catch (failure) {
      if (mounted && request == generation) {
        setState(() {
          error = failureMessage(failure);
          if (!more) {
            page = null;
            rows = const [];
          }
        });
      }
    } finally {
      if (mounted && request == generation) setState(() => loading = false);
    }
  }

  Future<void> _selectMonth(int increment, {bool current = false}) async {
    final today = page?.today ?? DateTime.now();
    selectedDay = null;
    final base = JalaliDate.fromDateTime(current
        ? today : DateTime.tryParse(from.text) ?? today);
    final index = base.year * 12 + base.month - 1 + increment;
    final first = parseJalaliDate('${index ~/ 12}/${index % 12 + 1}/1');
    final next = parseJalaliDate('${(index + 1) ~/ 12}/${(index + 1) % 12 + 1}/1');
    if (first == null || next == null) return;
    final end = DateTime(next.year, next.month, next.day - 1);
    from.text = first.toIso8601String().substring(0, 10);
    to.text = (current && today.isBefore(end) ? today : end).toIso8601String().substring(0, 10);
    await _load();
  }

  Future<void> _manual() async {
    final current = page;
    if (current == null || current.manualReasons.isEmpty) return;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ManualAttendanceDialog(
        profileId: widget.profileId, repository: widget.repository, page: current,
        initialDate: selectedDay,
      ),
    );
    if (!mounted || saved != true) return;
    await _load();
  }

  Future<void> _openRequest(String name) async {
    final repository = GenericRequestRepository(widget.repository.client, page!.company);
    try {
      await RequestScreenRegistry.openDetail(context, repository, name);
    } finally {
      repository.dispose();
    }
  }

  Widget _requestLink(Map<String, dynamic> request) {
    final workflow = request['doctype'] == null || request['doctype'] == 'ASOUD Workflow Request';
    if (!workflow) return Text('${request['label'] ?? ''}', style: const TextStyle(fontSize: 11));
    return TextButton(
      onPressed: request['name'] is String && page?.company.isNotEmpty == true
          ? () => _openRequest(request['name'] as String) : null,
      child: Text('${request['label'] ?? ''}', style: const TextStyle(fontSize: 11)),
    );
  }

  static const _summaryLabels = {
    'present': 'حاضر',
    'absent': 'غیبت',
    'late_entries': 'تأخیر',
    'early_exits': 'خروج زودهنگام',
    'on_leave': 'مرخصی',
    'half_day': 'نیم‌روز',
    'unprocessed_days': 'روز پردازش‌نشده',
  };

  String _clock(String value) =>
      toPersianDigits(RegExp(r'\d{1,2}:\d{2}').firstMatch(value)?.group(0) ?? value);

  String? get _stateText => switch (page?.state) {
        null || 'ok' => null,
        'not_recorded' => 'هنوز سابقه‌ای ثبت نشده است',
        'not_permitted' => 'دسترسی مجاز نیست',
        'not_configured' => 'حضور و غیاب راه‌اندازی نشده است',
        _ => 'اطلاعات حضور و غیاب در دسترس نیست',
      };

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          backgroundColor: _canvas,
          appBar: const AsoudHeader(title: 'حضور و غیاب و کارکرد'),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (_DossierScope.of(context) case final scope?)
              _DossierIdentityHeader(profile: page?.person.isNotEmpty == true ? page!.person : scope.profile,
                repository: scope.repository, circularPhoto: true),
            Wrap(spacing: 4, children: [
              TextButton(onPressed: loading ? null : () => _selectMonth(-1), child: const Text('ماه قبل')),
              TextButton(onPressed: loading ? null : () => _selectMonth(0, current: true),
                  child: const Text('ماه جاری')),
              TextButton(onPressed: loading ? null : () => _selectMonth(1), child: const Text('ماه بعد')),
            ]),
            AsoudFormDateField(controller: from, label: 'از تاریخ'),
            const SizedBox(height: 8),
            AsoudFormDateField(controller: to, label: 'تا تاریخ'),
            const SizedBox(height: 8),
            TextField(controller: search, maxLength: 120,
                decoration: const InputDecoration(labelText: 'جست‌وجوی روز، وضعیت، شیفت یا تردد'),
                onSubmitted: (_) => _load()),
            FilledButton.icon(
                onPressed: loading ? null : _load,
                icon: const Icon(Icons.search),
                label: const Text('اعمال بازه و جست‌وجو')),
            if (page?.manualReasons.isNotEmpty == true)
              TextButton.icon(
                onPressed: loading ? null : _manual, icon: const Icon(Icons.add),
                label: const Text('ثبت دستی تردد'),
              ),
            if (page?.company.isNotEmpty == true)
              TextButton.icon(
                onPressed: loading || page?.canRequest != true || selectedDay == null ? null : () => Navigator.push<void>(context, MaterialPageRoute(
                  builder: (_) => VersionedFormsPage(company: page!.company, manage: false, fixedKind: true,
                    attendanceDate: selectedDay),
                )),
                icon: const Icon(Icons.assignment_outlined),
                label: const Text('درخواست اصلاح تردد، مرخصی، مأموریت یا اضافه‌کاری'),
              ),
            if (page?.canRequest == true && selectedDay == null)
              const Text('برای درخواست، روز موردنظر را باز کنید.', style: TextStyle(fontSize: 11)),
            if (page?.canRequest == false)
              const Text('فرم‌های درخواست فعلی به نام کاربر واردشده ثبت می‌شوند؛ ثبت درخواست به نام این پرسنل مجاز نیست.',
                style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
            if (loading) const LinearProgressIndicator(),
            if (error != null) ...[
              Text(error!),
              TextButton(
                  onPressed: loading ? null : _load,
                  child: const Text('تلاش دوباره')),
            ],
            if (_stateText case final text?)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(text, textAlign: TextAlign.center)),
            if (!loading && page?.state == 'ok' && rows.isEmpty)
              const Text('نتیجه‌ای برای این جست‌وجو پیدا نشد.'),
            for (final warning in page?.requestWarnings ?? const <Map<String, dynamic>>[])
              _requestLink(warning),
            if (page?.summary case final summary?)
              CapRows(values: {
                for (final entry in _summaryLabels.entries)
                  if (summary.containsKey(entry.key))
                    entry.value: toPersianDigits(summary[entry.key]!),
              }),
            if (page?.workSummary.isNotEmpty == true) ...[
              AttendanceWorkSummary(page!.workSummary),
              const Text('اضافه‌کاری تأییدشده به معنای پرداخت قطعی نیست.', style: TextStyle(fontSize: 11)),
              Wrap(spacing: 6, children: [
                for (final entry in {'all': 'همه روزها', 'excess': 'دارای مازاد',
                  'deficit': 'دارای کسری', 'review': 'نیازمند بررسی'}.entries)
                  ChoiceChip(label: Text(entry.value), selected: dayFilter == entry.key,
                    onSelected: loading ? null : (_) {
                      setState(() { dayFilter = entry.key; selectedDay = null; });
                      _load();
                    }),
              ]),
              const Row(children: [
                Expanded(flex: 2, child: Text('تاریخ و وضعیت', style: TextStyle(fontSize: 11))),
                Expanded(child: Text('کارکرد واقعی', textAlign: TextAlign.center, style: TextStyle(fontSize: 10))),
                Expanded(child: Text('مازاد', textAlign: TextAlign.center, style: TextStyle(fontSize: 10))),
                Expanded(child: Text('اضافه‌کاری تأییدشده', textAlign: TextAlign.center, style: TextStyle(fontSize: 10))),
              ]),
            ],
            if (page?.shifts.isNotEmpty == true)
              ExpansionTile(
                title: const Text('شیفت‌ها و محل‌های تخصیص‌یافته'),
                children: [
                  for (final shift in page!.shifts)
                    ListTile(title: Text(shift.name), subtitle: Text([
                      if (shift.location.isNotEmpty) shift.location,
                      'از ${capDate(shift.fromDate)}',
                      if (shift.toDate.isNotEmpty) 'تا ${capDate(shift.toDate)}',
                    ].join('   '))),
                ],
              ),
            if (page?.overtimeState == 'not_configured')
              const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('اضافه‌کاری: راه‌اندازی نشده',
                      style: TextStyle(fontSize: 11, color: AsoudColors.muted))),
            for (final day in rows)
              Card(
                color: Colors.white,
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    ExpansionTile(
                      key: ValueKey('${widget.profileId}:${loadedFrom}:${loadedTo}:$loadedQuery:$dayFilter:${day.date}'),
                      onExpansionChanged: (open) => setState(() {
                        if (open) { selectedDay = day.date; }
                        else if (selectedDay == day.date) { selectedDay = null; }
                      }),
                      tilePadding: EdgeInsets.zero,
                      title: day.work.containsKey('actual_minutes') ? Row(children: [
                        Expanded(flex: 2, child: Text('${capDate(day.date)}\n${day.statusLabel}', style: const TextStyle(fontSize: 11))),
                        for (final key in ['actual_minutes', 'excess_minutes', 'approved_minutes'])
                          Expanded(child: Text(attendanceMinutes(day.work[key]), textAlign: TextAlign.center,
                            textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 11))),
                      ]) : Text('${capDate(day.date)} · ${day.statusLabel}'),
                      subtitle: Text([
                        if (day.lateEntry) 'تأخیر در ورود',
                        if (day.earlyExit) 'خروج زودهنگام',
                        'ترددهای ثبت‌شده · ${toPersianDigits(day.checkins.length)}',
                      ].join('   ')),
                      children: [
                        if (day.work.containsKey('required_minutes')) CapRows(values: {
                          'شیفت': '${day.work['shift'] ?? 'مشخص نشده'}',
                          'موظفی': attendanceMinutes(day.work['required_minutes']),
                          'استراحت و خروج موقت': attendanceMinutes(day.work['break_minutes']),
                          'کسری کار': attendanceMinutes(day.work['deficit_minutes']),
                          'مازاد تأییدنشده': attendanceMinutes(day.work['unapproved_minutes']),
                        }),
                        for (final issue in day.work['issues'] as List? ?? const [])
                          Text('$issue', style: const TextStyle(color: AsoudColors.warning, fontSize: 11)),
                        for (final request in day.work['requests'] as List? ?? const [])
                          _requestLink(Map<String, dynamic>.from(request as Map)),
                        if (day.inTime.isNotEmpty) Text('ورود پردازش‌شده · ${_clock(day.inTime)}'),
                        if (day.outTime.isNotEmpty) Text('خروج پردازش‌شده · ${_clock(day.outTime)}'),
                        if (day.workingHours case final hours?)
                          Text('کارکرد ثبت‌شده · ${toPersianDigits(hours)} ساعت'),
                        for (final checkin in day.checkins)
                          ListTile(
                            title: Text('${checkin.label} · ${_clock(checkin.time)}'),
                            subtitle: Text([
                              if (checkin.shift.isNotEmpty) 'شیفت · ${checkin.shift}',
                              if (checkin.source.isNotEmpty) checkin.source,
                              if (checkin.actor.isNotEmpty) 'ثبت‌کننده · ${checkin.actor}',
                              if (checkin.reason.isNotEmpty) checkin.reason,
                              if (checkin.notes.isNotEmpty) checkin.notes,
                              if (checkin.recordedAt.isNotEmpty)
                                'زمان ثبت · ${formatJalaliDateTimeIso(checkin.recordedAt)}',
                            ].join('\n')),
                          ),
                      ],
                    ),
                  ]),
                ),
              ),
            if (page != null && rows.length < page!.total)
              TextButton(
                  onPressed: loading ? null : () => _load(more: true),
                  child: const Text('نمایش بیشتر')),
          ])));
}

class _ManualAttendanceDialog extends StatefulWidget {
  const _ManualAttendanceDialog({
    required this.profileId, required this.repository, required this.page,
    this.initialDate,
  });
  final String profileId;
  final PersonnelFileRepository repository;
  final AttendancePage page;
  final String? initialDate;

  @override
  State<_ManualAttendanceDialog> createState() => _ManualAttendanceDialogState();
}

class _ManualAttendanceDialogState extends State<_ManualAttendanceDialog> {
  final _form = GlobalKey<FormState>();
  final _day = TextEditingController(text: DateTime.now().toIso8601String().substring(0, 10));
  final _in = TextEditingController(), _out = TextEditingController(), _notes = TextEditingController();
  String _direction = 'both';
  String? _reason, _error, _requestId;
  Map<String, dynamic>? _previous;
  bool _overnight = false, _saving = false;
  String _shiftDate = '';
  Future<List<AttendanceShift>>? _dayShifts;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialDate ?? widget.page.today?.toIso8601String().substring(0, 10);
    if (initial != null) _day.text = initial;
    _day.addListener(_loadShifts);
    _loadShifts();
  }

  void _loadShifts() {
    final date = _day.text;
    if (date == _shiftDate || DateTime.tryParse(date) == null) return;
    final page = widget.page;
    final covered = date.compareTo(page.fromDate) >= 0 && date.compareTo(page.toDate) <= 0;
    final request = covered
        ? Future.value(page.shifts)
        : widget.repository.attendance(widget.profileId, fromDate: date, toDate: date)
            .then((result) => result.shifts);
    request.ignore();
    setState(() {
      _shiftDate = date;
      _dayShifts = request;
    });
  }

  @override
  void dispose() {
    _day.removeListener(_loadShifts);
    for (final controller in [_day, _in, _out, _notes]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final values = <String, dynamic>{
      'date': _day.text, 'direction': _direction, 'reason': _reason,
      if (_direction != 'out') 'in_time': _in.text,
      if (_direction != 'in') 'out_time': _out.text,
      'next_day': _direction == 'both' && _overnight,
      'notes': _notes.text.trim(),
    };
    if (jsonEncode(values) != jsonEncode(_previous)) _requestId = newIdentityRequestId();
    _previous = values;
    setState(() { _saving = true; _error = null; });
    try {
      await widget.repository.createManualCheckins(widget.profileId, values: values, requestId: _requestId!);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('ثبت دستی تردد'),
      content: SingleChildScrollView(child: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('محل خدمت · ${widget.page.workplace}'),
          if (widget.page.defaultShift.isNotEmpty) Text('شیفت پیش‌فرض · ${widget.page.defaultShift}'),
          DropdownButtonFormField<String>(
            initialValue: _direction, decoration: const InputDecoration(labelText: 'نوع تردد'),
            items: const [
              DropdownMenuItem(value: 'both', child: Text('ورود و خروج')),
              DropdownMenuItem(value: 'in', child: Text('فقط ورود')),
              DropdownMenuItem(value: 'out', child: Text('فقط خروج')),
            ],
            onChanged: _saving ? null : (value) => setState(() => _direction = value ?? 'both'),
          ),
          AsoudFormDateField(controller: _day, label: 'تاریخ تردد', required: true, enabled: !_saving),
          FutureBuilder<List<AttendanceShift>>(
            future: _dayShifts,
            builder: (context, snapshot) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (snapshot.connectionState == ConnectionState.waiting)
                const LinearProgressIndicator()
              else if (snapshot.hasError)
                const Text('دریافت شیفت این روز ممکن نشد.')
              else
                for (final shift in snapshot.data ?? const <AttendanceShift>[])
                  if (shift.fromDate.compareTo(_shiftDate) <= 0 &&
                      (shift.toDate.isEmpty || _shiftDate.compareTo(shift.toDate) <= 0))
                    Text(['شیفت تخصیص‌یافته · ${shift.name}', if (shift.location.isNotEmpty) shift.location]
                        .join('   ')),
            ]),
          ),
          if (_direction != 'out')
            AsoudFormTimeField(controller: _in, label: 'ساعت ورود', required: true, enabled: !_saving),
          if (_direction != 'in')
            AsoudFormTimeField(controller: _out, label: 'ساعت خروج', required: true, enabled: !_saving),
          if (_direction == 'both')
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('خروج در روز بعد'),
              value: _overnight, onChanged: _saving ? null : (value) => setState(() => _overnight = value ?? false),
            ),
          DropdownButtonFormField<String>(
            initialValue: _reason, decoration: const InputDecoration(labelText: 'دلیل ثبت دستی'),
            items: [for (final entry in widget.page.manualReasons.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value))],
            onChanged: _saving ? null : (value) => setState(() => _reason = value),
            validator: (value) => value == null ? 'دلیل را انتخاب کنید.' : null,
          ),
          TextFormField(controller: _notes, enabled: !_saving, maxLength: 400,
              decoration: const InputDecoration(labelText: 'توضیحات'), maxLines: 2,
              validator: (value) => _reason == 'other' && (value ?? '').trim().isEmpty
                  ? 'برای سایر موارد توضیح بنویسید.' : null),
          if (_saving) const LinearProgressIndicator(),
          if (_error case final message?)
            Text(message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ]),
      )),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('انصراف')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('ثبت تردد')),
      ],
    ),
  );
}
