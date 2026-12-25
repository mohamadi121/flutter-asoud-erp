part of 'personnel_page.dart';

class _RecordsPage extends StatefulWidget {
  const _RecordsPage(
      {required this.personId,
      required this.kind,
      required this.canEdit,
      required this.canAdd,
      required this.repository,
      this.readDetail,
      required this.records});
  final String personId, kind;
  final bool canEdit, canAdd;
  final PersonnelRepository repository;
  final Future<Map<String, dynamic>> Function()? readDetail;
  final List<Map> records;
  @override
  State<_RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<_RecordsPage> {
  late List<Map> rows = [...widget.records];
  late bool canEdit = widget.canEdit;
  late bool canAdd = widget.canAdd;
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
        canAdd = canEdit && (value['can_add_records'] as bool? ?? widget.canAdd);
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
            bottomNavigationBar: canAdd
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
                                      ? widget.kind == 'attendance'
                                          ? 'هنوز سابقه‌ای ثبت نشده است'
                                          : 'هنوز موردی ثبت نشده است.'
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
                                    _recordLabels[key]!: key == 'score'
                                        ? personnelScoreLabel(value['score'])
                                        : _valueOf(value, key)
                                }),
                                if (value['kind'] == 'document')
                                  ..._documentFacts(value),
                                if (_valueOf(value, 'notes', '').isNotEmpty)
                                  _HrInfoCard(
                                      title: 'توضیحات',
                                      values: {'شرح': '${value['notes']}'}),
                                if (value['file'] is String)
                                  _RecordAttachment(value: value),
                              ]));
              })));
}

List<Widget> _documentFacts(Map<String, dynamic> value) {
  String text(String key) => '${value[key] ?? ''}';
  return [
    _HrInfoCard(title: 'مشخصات مدرک', values: {
      'دسته‌بندی': _categoryLabel(text('document_category')),
      'نوع مدرک': capText(text('document_type')),
      'شماره مدرک': capText(text('document_number')),
      'تاریخ انقضا': capDate(text('expiry_date')),
      if (text('uploaded_by').isNotEmpty) 'ثبت‌کننده': text('uploaded_by'),
      if (text('created').isNotEmpty)
        'تاریخ ثبت': capDate(text('created').split(' ').first),
    }),
  ];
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
      this.initial,
      this.usedCategories = const {},
      this.pickFileOnOpen = false});

  /// Categories this person already has; «پزشکی» and «مالی» are only offered then.
  final Set<String> usedCategories;
  final bool pickFileOnOpen;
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
  bool get document => widget.kind == 'document';

  /// What the form showed when the stored record was last read.
  late Map<String, dynamic>? base = widget.initial;
  String _stored(Map<String, dynamic>? value, String key) => document &&
          key == 'date'
      // A document's date is its issue date, and a new one is not guessed.
      ? '${value?['issue_date'] ?? value?['date'] ?? ''}'
      : '${value?[key] ?? (key == 'date' ? DateTime.now().toIso8601String().substring(0, 10) : '')}';
  late final fields = {
    for (final key in [
      ..._recordLabels.keys,
      'document_category',
      'document_type',
      'document_number',
      'expiry_date'
    ])
      key: TextEditingController(text: _stored(widget.initial, key))
  };
  bool stale = false;
  final requestId = 'record-${DateTime.now().microsecondsSinceEpoch}';
  // A corrected edit is a new request; a retried create stays the same one.
  int attempt = 0;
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
    if (widget.pickFileOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => pickFile());
    }
  }

  Future<void> pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
          withData: true,
          type: FileType.custom,
          allowedExtensions: widget.kind == 'photo'
              ? ['jpg', 'jpeg', 'png']
              : ['pdf', 'jpg', 'jpeg', 'png']);
      if (result == null || !mounted) return;
      final selected = result.files.single;
      final bytes = selected.bytes;
      // The server's limits, checked before anything is sent.
      final problem = bytes == null || bytes.isEmpty
          ? 'فایل خالی است یا خوانده نشد.'
          : bytes.length > 5 * 1024 * 1024
              ? 'فایل تا ۵ مگابایت انتخاب کنید.'
              : !_isImage(bytes) && !(document && _isPdf(bytes))
                  ? widget.kind == 'photo'
                      ? 'فقط تصویر JPG یا PNG پذیرفته می‌شود.'
                      : 'فقط فایل JPG، PNG یا PDF پذیرفته می‌شود.'
                  : null;
      setState(() {
        if (problem == null) file = selected;
        error = problem;
      });
    } catch (_) {
      if (mounted) {
        setState(() => error = 'انتخاب فایل انجام نشد؛ دوباره تلاش کنید.');
      }
    }
  }

  /// After a rejected save: take the new revision, keep every typed value.
  Future<void> reloadRecord() async {
    try {
      final value = await widget.repository.record(widget.recordId!);
      if (!mounted) return;
      setState(() {
        for (final entry in fields.entries) {
          if (entry.value.text == _stored(base, entry.key)) {
            entry.value.text = _stored(value, entry.key);
          }
        }
        base = value;
        stale = false;
        error = 'نسخهٔ تازه دریافت شد؛ مقادیر واردشده را بررسی و دوباره ذخیره کنید.';
      });
    } catch (failure) {
      if (mounted) setState(() => error = failureMessage(failure));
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
    bool changed(String key) =>
        !editing || fields[key]!.text.trim() != _stored(base, key);
    if (document && !editing && file == null) {
      setState(() => error = 'فایل مدرک را انتخاب کنید.');
      return;
    }
    if (document && fields['date']!.text.trim().isEmpty) {
      setState(() => error = 'تاریخ صدور را وارد کنید.');
      return;
    }
    final value = <String, dynamic>{
      'kind': widget.kind,
      'title': fields['title']!.text.trim(),
      'date': document && !changed('date')
          ? '${base?['date'] ?? fields['date']!.text.trim()}'
          : fields['date']!.text.trim(),
      if (document && changed('date'))
        'issue_date': fields['date']!.text.trim(),
      if (document &&
          changed('document_type') &&
          (editing || fields['document_type']!.text.trim().isNotEmpty))
        'document_type': fields['document_type']!.text.trim(),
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
      } else if (base?['file'] != null &&
          // A document's file is only sent when replaced; the local preview
          // store has no other copy of it.
          (!document || widget.repository.localDemo)) ...{
        'file': base!['file'],
        'filename': base!['filename']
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
      setState(() => error = 'تاریخ انقضا نباید پیش از تاریخ صدور باشد.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
      stale = false;
    });
    try {
      if (widget.recordId == null) {
        await widget.repository.add(widget.personId, value, requestId);
      } else {
        await widget.repository.updateRecord(widget.personId, widget.recordId!,
            value, '${base!['_revision']}', '$requestId-${attempt++}');
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = e is StateError
              ? e.message
              : e is ApiException
                  ? '${failureDetail(e)} اطلاعات فرم حفظ شده است.'
                  : 'ذخیره انجام نشد؛ اتصال یا تغییر هم‌زمان سابقه را بررسی کنید. اطلاعات فرم حفظ شده است.';
          // The server's words for a rejected revision.
          stale = editing && e is ApiException && e.message.contains('تغییر کرده');
        });
      }
    }
  }

  List<Widget> _documentKind() {
    final current = fields['document_category']!.text;
    final options = {
      for (final category
          in _categoryKeys({current, ...widget.usedCategories}))
        category: _categoryLabel(category)
    };
    return [
      Padding(
          padding: AsoudFormStyle.fieldPadding,
          child: AppSelectField(
            label: 'دسته‌بندی',
            labelOutside: editing,
            value: current,
            displayValue: options[current] ?? current,
            hint: 'انتخاب کنید',
            enabled: !saving,
            onPick: saving
                ? null
                : () => showAppOptionSheet(context,
                        title: 'دسته‌بندی',
                        current: options[current] ?? current,
                        options: [
                          for (final e in options.entries)
                            AppOption(e.key, e.value)
                        ]),
            onChanged: (value) =>
                setState(() => fields['document_category']!.text = value),
          )),
      Padding(
          padding: AsoudFormStyle.fieldPadding,
          child: AppTextField(
              controller: fields['document_type']!,
              label: 'نوع مدرک',
              labelOutside: editing,
              maxLength: 140,
              counterText: '',
              enabled: !saving)),
    ];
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
            if (stale)
              OutlinedButton.icon(
                  icon: const Icon(Icons.refresh),
                  label: const Text('بارگذاری نسخهٔ تازه'),
                  onPressed: reloadRecord),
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
                  if (document) ..._documentKind(),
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
                      // Outside labels get their mark from the field itself.
                      label: editing
                          ? (document ? 'تاریخ صدور' : 'تاریخ')
                          : (document ? 'تاریخ صدور *' : 'تاریخ *'),
                      labelOutside: editing,
                      required: true,
                      enabled: !saving),
                  if (document) ...[
                    AsoudFormDateField(
                        controller: fields['expiry_date']!,
                        label: 'تاریخ انقضا',
                        labelOutside: editing,
                        clearable: true,
                        enabled: !saving),
                    Padding(
                        padding: AsoudFormStyle.fieldPadding,
                        child: AppTextField(
                            controller: fields['document_number']!,
                            label: 'شماره مدرک',
                            labelOutside: editing,
                            enabled: !saving)),
                  ],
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
                        onPressed: saving ? null : pickFile),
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
