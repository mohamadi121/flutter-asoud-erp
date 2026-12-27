part of 'personnel_page.dart';

String attendanceMinutes(dynamic value) {
  if (value is! num) return '—';
  final minutes = value.toInt();
  return toPersianDigits(
      '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}');
}

const _workLabels = {
  'required_minutes': 'ساعات موظفی',
  'actual_minutes': 'کارکرد واقعی',
  'excess_minutes': 'مازاد کارکرد',
  'approved_minutes': 'اضافه‌کاری تأییدشده',
  'unapproved_minutes': 'مازاد تأییدنشده',
  'deficit_minutes': 'کسری کار',
};

class AttendanceWorkSummary extends StatelessWidget {
  const AttendanceWorkSummary(this.values,
      {this.management = false, super.key});
  final Map<String, dynamic> values;
  final bool management;

  @override
  Widget build(BuildContext context) {
    final keys = management
        ? [
            'actual_minutes',
            'excess_minutes',
            'approved_minutes',
            'review_days'
          ]
        : _workLabels.keys.toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        mainAxisExtent: 112 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.8),
        children: [
          for (final key in keys)
            Card(
              margin: EdgeInsets.zero,
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AsoudColors.border)),
              child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                            key == 'review_days'
                                ? toPersianDigits(values[key] ?? '—')
                                : attendanceMinutes(values[key]),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AsoudColors.primary)),
                        const SizedBox(height: 4),
                        Text(
                            key == 'review_days'
                                ? 'روزهای نیازمند بررسی'
                                : '${_workLabels[key]}${values['partial_metrics']?[key] == true ? ' (ناقص)' : ''}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11)),
                      ])),
            )
        ],
      ),
      if (values['partial'] == true)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
                'جمع ناقص است؛ ${toPersianDigits(values['unprocessed_days'] ?? '—')} روز پردازش‌نشده. '
                'مقادیر نامشخص با خط تیره نمایش داده می‌شوند.',
                style: const TextStyle(fontSize: 11))),
    ]);
  }
}

class PersonnelAttendanceManagementPage extends StatefulWidget {
  const PersonnelAttendanceManagementPage(
      {required this.company,
      required this.repository,
      this.photoRepository,
      super.key});
  final String company;
  final PersonnelFileRepository repository;
  final PersonnelRepository? photoRepository;

  @override
  State<PersonnelAttendanceManagementPage> createState() =>
      _PersonnelAttendanceManagementPageState();
}

class _PersonnelAttendanceManagementPageState
    extends State<PersonnelAttendanceManagementPage> {
  final search = TextEditingController();
  late DateTime first, last;
  late PersonnelRepository photos;
  Map<String, dynamic>? report;
  List<Map<String, dynamic>> rows = [];
  String? department, error;
  bool reviewOnly = false, loading = false;
  int generation = 0;
  DateTime? serverToday;
  bool followCurrentMonth = true;

  @override
  void initState() {
    super.initState();
    photos = widget.photoRepository ??
        PersonnelRepository(widget.repository.client).scopedFor(widget.company);
    _month(0, current: true);
  }

  @override
  void didUpdateWidget(PersonnelAttendanceManagementPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company ||
        oldWidget.repository != widget.repository) {
      department = null;
      serverToday = null;
      search.clear();
      if (oldWidget.photoRepository == null) photos.dispose();
      photos = widget.photoRepository ??
          PersonnelRepository(widget.repository.client)
              .scopedFor(widget.company);
      _load();
    }
  }

  @override
  void dispose() {
    generation++;
    if (widget.photoRepository == null) photos.dispose();
    search.dispose();
    super.dispose();
  }

  void _month(int offset, {bool current = false}) {
    followCurrentMonth = current;
    final base = JalaliDate.fromDateTime(current ? serverToday ?? DateTime.now() : first);
    final index = base.year * 12 + base.month - 1 + offset;
    first = parseJalaliDate('${index ~/ 12}/${index % 12 + 1}/1')!;
    final next =
        parseJalaliDate('${(index + 1) ~/ 12}/${(index + 1) % 12 + 1}/1')!;
    last = next.subtract(const Duration(days: 1));
    _load();
  }

  String _iso(DateTime value) => value.toIso8601String().substring(0, 10);

  Future<void> _load({bool more = false}) async {
    if (more && loading) return;
    final request = ++generation;
    setState(() {
      loading = true;
      error = null;
      if (!more) {
        report = null;
        rows = [];
      }
    });
    try {
      final next = await widget.repository.attendanceDirectory(widget.company,
          fromDate: _iso(first),
          toDate: _iso(last),
          start: more ? rows.length : 0,
          query: toLatinDigits(search.text.trim()),
          department: department,
          reviewOnly: reviewOnly);
      if (!mounted || request != generation) return;
      serverToday = DateTime.tryParse('${next['today'] ?? ''}');
      if (followCurrentMonth && serverToday != null) {
        final month = JalaliDate.fromDateTime(serverToday!);
        final selected = JalaliDate.fromDateTime(first);
        if (month.year != selected.year || month.month != selected.month) {
          _month(0, current: true);
          return;
        }
      }
      setState(() {
        report = {if (more && report != null) ...report!, ...next};
        final incoming = (next['rows'] as List)
            .map((r) => Map<String, dynamic>.from(r as Map));
        rows = [if (more) ...rows, ...incoming];
      });
    } catch (failure) {
      if (mounted && request == generation) {
        setState(() => error = failureMessage(failure));
      }
    } finally {
      if (mounted && request == generation) setState(() => loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> person) async {
    await _openDossierPage<void>(
        context,
        _AttendancePage(
            profileId: '${person['id']}',
            repository: widget.repository,
            initialFrom: _iso(first),
            initialTo: _iso(last)),
        profile: person,
        repository: photos);
    if (mounted) await _load();
  }

  Widget _personCard(Map<String, dynamic> person) => Card(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AsoudColors.border)),
        child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _open(person),
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  ClipOval(
                      child: _PersonnelPhoto(
                          size: 46,
                          recordId: person['photo_record'] as String?,
                          repository: photos)),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text('${person['display_name'] ?? ''}',
                            style:
                                const TextStyle(fontWeight: FontWeight.w800)),
                        Text(
                            [
                              personnelDisplayCode(
                                      person['effective_personnel_number']
                                          as String?) ??
                                  '',
                              _unitOf(person, '')
                            ].where((s) => s.isNotEmpty).join(' · '),
                            style: const TextStyle(
                                fontSize: 11, color: AsoudColors.muted)),
                        if ((person['work_summary']?['review_days'] as num? ??
                                0) >
                            0)
                          const Text('نیازمند بررسی',
                              style: TextStyle(
                                  fontSize: 11, color: AsoudColors.warning)),
                        const SizedBox(height: 8),
                        Row(children: [
                          for (final key in ['actual_minutes', 'excess_minutes', 'approved_minutes'])
                            Expanded(child: Column(children: [
                              Text(_workLabels[key]!, textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 10)),
                              Text(attendanceMinutes(person['work_summary']?[key]),
                                  textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 11)),
                              if (person['work_summary']?['partial_metrics']?[key] == true)
                                const Text('ناقص', style: TextStyle(fontSize: 10, color: AsoudColors.warning)),
                            ])),
                        ]),
                      ])),
                  const Icon(Icons.chevron_left, color: AsoudColors.primary),
                ]))),
      );

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _canvas,
        appBar: _personnelHeader(context, 'حضور و کارکرد پرسنل'),
        body: RefreshIndicator(
            onRefresh: _load,
            child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length + 2,
                itemBuilder: (context, index) {
                  if (index > 0 && index <= rows.length) {
                    return _personCard(rows[index - 1]);
                  }
                  if (index > rows.length) {
                    if (report != null &&
                        rows.length < (report!['total'] as num)) {
                      return TextButton(
                          onPressed: loading ? null : () => _load(more: true),
                          child: const Text('نمایش بیشتر'));
                    }
                    return const SizedBox(height: 16);
                  }
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('دفتر فعال · ${widget.company}',
                            style: const TextStyle(color: AsoudColors.muted)),
                        Row(children: [
                          IconButton(
                              tooltip: 'ماه قبل',
                              onPressed: () => _month(-1),
                              icon: const Icon(Icons.chevron_right)),
                          Expanded(
                              child: TextButton(
                                  onPressed: () => _month(0, current: true),
                                  child: Text(formatJalaliIso(_iso(first)),
                                      textAlign: TextAlign.center))),
                          IconButton(
                              tooltip: 'ماه بعد',
                              onPressed: () => _month(1),
                              icon: const Icon(Icons.chevron_left)),
                        ]),
                        if (report?['work_summary'] is Map)
                          AttendanceWorkSummary(
                              Map<String, dynamic>.from(
                                  report!['work_summary'] as Map),
                              management: true),
                        const SizedBox(height: 12),
                        TextField(
                            controller: search,
                            onSubmitted: (_) => _load(),
                            decoration: InputDecoration(
                                labelText: 'نام یا شماره پرسنلی',
                                suffixIcon: IconButton(
                                    tooltip: 'جست‌وجو',
                                    onPressed: _load,
                                    icon: const Icon(Icons.search)))),
                        const SizedBox(height: 8),
                        if (report != null)
                          DropdownButtonFormField<String>(
                              key: ValueKey('${widget.company}:$department'),
                              initialValue: department,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                  labelText: 'واحد سازمانی'),
                              items: [
                                const DropdownMenuItem(
                                    value: null, child: Text('همه واحدها')),
                                for (final item
                                    in (report?['departments'] as List? ??
                                        const []))
                                  DropdownMenuItem(
                                      value: '${item['name']}',
                                      child: Text('${item['department_name']}',
                                          overflow: TextOverflow.ellipsis))
                              ],
                              onChanged: loading
                                  ? null
                                  : (value) {
                                      department = value;
                                      _load();
                                    }),
                        FilterChip(
                            label: const Text('نیازمند بررسی'),
                            selected: reviewOnly,
                            onSelected: (value) {
                              reviewOnly = value;
                              _load();
                            }),
                        if (loading) const LinearProgressIndicator(),
                        if (error != null)
                          ErrorState(
                              failure: error!,
                              onRetry: () => _load(more: rows.isNotEmpty)),
                        if (!loading && error == null && rows.isEmpty)
                          const Padding(
                              padding: EdgeInsets.all(24),
                              child: Text(
                                  'پرسنلی با این فیلتر و بازهٔ همکاری یافت نشد.',
                                  textAlign: TextAlign.center)),
                      ]);
                })),
      ));
}
