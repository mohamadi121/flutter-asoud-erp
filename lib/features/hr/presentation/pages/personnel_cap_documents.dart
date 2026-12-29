part of 'personnel_page.dart';

/// Capability (B): Documents with expiry & Direct manager & Service length.
class PersonnelManagerAndTenureSlot extends StatelessWidget {
  const PersonnelManagerAndTenureSlot({
    required this.file,
    required this.repository,
    this.fileRepository,
    super.key,
  });

  final PersonnelFile? file;
  final PersonnelRepository repository;
  final PersonnelFileRepository? fileRepository;

  void _openManager(BuildContext context, String managerId) {
    if (managerId.isEmpty) return;
    Navigator.push<void>(
        context,
        MaterialPageRoute(
            builder: (_) => PersonnelDetailPage(
                id: managerId,
                readOnly: true,
                repository: repository,
                fileRepository: fileRepository)));
  }

  @override
  Widget build(BuildContext context) {
    if (file == null) return const SizedBox.shrink();
    final manager = file?.organization.reportsTo;
    final hasManagerId = manager != null && manager.employee.isNotEmpty;
    final managerName = capText(manager?.name);
    final serviceLength =
        file != null ? capText(serviceLengthLabel(file!)) : capEmpty;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        Expanded(
            child: _SummaryTile(
                title: 'مدیر مستقیم',
                value: managerName,
                icon: Icons.supervisor_account_outlined,
                color: const Color(0xFF087CFF),
                onTap: hasManagerId
                    ? () => _openManager(context, manager.employee)
                    : null)),
        const SizedBox(width: 10),
        Expanded(
            child: _SummaryTile(
                title: 'سابقه خدمت',
                value: serviceLength,
                icon: Icons.timelapse,
                color: const Color(0xFF04B985),
                onTap: null)),
      ]),
    );
  }
}

class PersonnelDocumentsSlot extends StatefulWidget {
  const PersonnelDocumentsSlot({
    required this.file,
    required this.personnel,
    super.key,
  });

  final PersonnelFile? file;
  final PersonnelRepository personnel;

  @override
  State<PersonnelDocumentsSlot> createState() => _PersonnelDocumentsSlotState();
}

class _PersonnelDocumentsSlotState extends State<PersonnelDocumentsSlot> {
  String selectedCategory = '';
  String expiry = '';
  bool busy = false;

  Future<void> _add(PersonnelFile file, _PersonnelDetailState page,
      Set<String> used) async {
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => _RecordForm(
                personId: page.widget.id,
                kind: 'document',
                repository: widget.personnel,
                usedCategories: used)));
    if (saved == true && page.mounted) page.reload();
  }

  Future<void> _photo(_PersonnelDetailState page) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final saved = await _pickPersonnelPhoto(
          context, widget.personnel, page.widget.id, page.widget.imagePicker);
      if (saved && page.mounted) page.reload();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// The same edit and portrait gates as the rest of the open file.
  Widget _actions(PersonnelFile file, Set<String> used) {
    final page = context.findAncestorStateOfType<_PersonnelDetailState>();
    if (page == null) return const SizedBox.shrink();
    return FutureBuilder<_PersonnelBundle>(
        future: page.future,
        builder: (context, snapshot) {
          final bundle = snapshot.data;
          if (bundle == null) return const SizedBox.shrink();
          final profile = bundle.data['profile'];
          final linked = profile is Map &&
              profile['needs_employee_details'] != true;
          final hasPhoto = profile is Map && profile['photo_record'] != null;
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (bundle.allowedEdit && linked)
                  FilledButton.icon(
                      icon: const Icon(Icons.note_add_outlined),
                      label: const Text('افزودن مدرک'),
                      onPressed: () => _add(file, page, used)),
                if (bundle.allowedEdit && !linked)
                  const Text(
                      'برای ثبت مدرک، ابتدا پرونده پرسنلی این شخص را تکمیل کنید.'),
                if (bundle.allowedPhotoEdit)
                  OutlinedButton.icon(
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: Text(hasPhoto
                          ? 'تغییر عکس پرسنلی'
                          : 'افزودن عکس پرسنلی'),
                      onPressed: busy ? null : () => _photo(page)),
                const SizedBox(height: 8),
              ]);
        });
  }

  Future<void> _open(PersonnelDocument document, Set<String> used) async {
    final page = context.findAncestorStateOfType<_PersonnelDetailState>();
    var canEdit = false;
    if (page != null) {
      try {
        canEdit = (await page.future).allowedEdit;
      } catch (_) {
        canEdit = false;
      }
    }
    if (!mounted) return;
    final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => PersonnelDocumentDetailsPage(
                document: document,
                personnel: widget.personnel,
                personId: page?.widget.id ?? widget.file!.reference.routeId ?? '',
                usedCategories: used,
                canEdit: canEdit)));
    if (changed == true && page != null && page.mounted) page.reload();
  }

  Widget _chip(String label, bool selected, VoidCallback onSelected) => Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: ChoiceChip(
          label: Text(label),
          selected: selected,
          selectedColor: AsoudColors.primary.withValues(alpha: .15),
          onSelected: (_) => setState(onSelected)));

  @override
  Widget build(BuildContext context) {
    final file = widget.file;
    if (file == null) return const SizedBox.shrink();
    if (file.sectionStates['documents'] == 'forbidden') {
      return const Text('مجوز مشاهدهٔ مدارک پرونده را ندارید.');
    }

    // Already without the «مالی» ones in the own view.
    final all = file.documents;
    final used = {for (final document in all) document.category};
    final categories = _categoryKeys(used);
    final expired = all.where((d) => _expiryState(d) == 'expired').length;
    final near = all.where((d) => _expiryState(d) == 'near_expiry').length;
    final docs = all
        .where((document) =>
            (selectedCategory.isEmpty ||
                document.category.toLowerCase() ==
                    selectedCategory.toLowerCase()) &&
            (expiry.isEmpty || _expiryState(document) == expiry))
        .toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 4),
      _actions(file, used),
      const Text('مدارک پرونده',
          style: TextStyle(
              color: _ink, fontSize: 14, fontWeight: FontWeight.w900)),
      const SizedBox(height: 8),
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final key in ['', ...categories])
              _chip(key.isEmpty ? 'همه' : _categoryLabel(key),
                  selectedCategory == key, () => selectedCategory = key),
          ])),
      if (expired > 0 || near > 0)
        Wrap(children: [
          if (expired > 0)
            _chip('پیگیری منقضی‌ها (${toPersianDigits(expired)})',
                expiry == 'expired',
                () => expiry = expiry == 'expired' ? '' : 'expired'),
          if (near > 0)
            _chip('نزدیک انقضا (${toPersianDigits(near)})',
                expiry == 'near_expiry',
                () => expiry = expiry == 'near_expiry' ? '' : 'near_expiry'),
        ]),
      const SizedBox(height: 12),
      if (docs.isEmpty)
        Text(all.isEmpty ? 'مدرکی ثبت نشده است.' : 'مدرکی با این فیلتر نیست.')
      else
        for (final document in docs)
          _CapDocumentRow(
              document: document, onTap: () => _open(document, used)),
    ]);
  }
}

/// «پزشکی» and «مالی» are only offered where already used.
List<String> _categoryKeys(Set<String> used) => [
      for (final key in personnelDocumentCategories)
        if ((key != 'Medical' && key != 'Financial') || used.contains(key)) key,
    ];

String _categoryLabel(String key) => key == 'Training'
    ? 'آموزشی و گواهینامه‌ها'
    : documentCategoryLabel(key);

bool _readOnly(PersonnelDocument document) =>
    document.readOnly || document.id.startsWith('ref:');

String _expiryState(PersonnelDocument document) =>
    document.expiryState.isNotEmpty
        ? document.expiryState
        : switch (document.status) {
            'expiring' => 'near_expiry',
            final status => status,
          };

class _CapDocumentRow extends StatelessWidget {
  const _CapDocumentRow({required this.document, required this.onTap});
  final PersonnelDocument document;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final docNumber = capText(document.documentNumber);
    return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: InkWell(
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.insert_drive_file_outlined,
                          color: AsoudColors.primary),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(document.title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                            if (docNumber != capEmpty)
                              capValueText(docNumber,
                                  style: const TextStyle(fontSize: 11)),
                            Text('انقضا: ${capDate(document.expiryDate)}',
                                style: const TextStyle(fontSize: 11)),
                            if (_readOnly(document) &&
                                document.sourceLabel.isNotEmpty)
                              Text('منبع: ${document.sourceLabel}',
                                  style: const TextStyle(fontSize: 11)),
                            const SizedBox(height: 6),
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              CapChip(_categoryLabel(document.category)),
                              CapChip(document.statusLabel,
                                  color: documentStatusColor(document)),
                            ]),
                          ])),
                      const Icon(Icons.chevron_left, size: 20),
                    ]))));
  }
}

class PersonnelDocumentDetailsPage extends StatefulWidget {
  const PersonnelDocumentDetailsPage({
    required PersonnelDocument this.document,
    required PersonnelRepository this.personnel,
    this.personId = '',
    this.usedCategories = const {},
    this.canEdit = false,
    this.printDocument,
    super.key,
  }) : load = null, download = null, preview = null;
  const PersonnelDocumentDetailsPage.workspace({
    required Future<Map<String, dynamic>> Function() this.load,
    required Future<({String filename, String contentBase64})> Function() this.download,
    required void Function(BuildContext, String) this.preview,
    super.key,
  }) : document = null, personnel = null, personId = '',
       usedCategories = const {}, canEdit = false, printDocument = null;

  final PersonnelDocument? document;
  final PersonnelRepository? personnel;
  final String personId;
  final Set<String> usedCategories;
  final bool canEdit;
  final Future<void> Function(String html)? printDocument;
  final Future<Map<String, dynamic>> Function()? load;
  final Future<({String filename, String contentBase64})> Function()? download;
  final void Function(BuildContext, String)? preview;

  @override
  State<PersonnelDocumentDetailsPage> createState() =>
      _PersonnelDocumentDetailsState();
}

class _PersonnelDocumentDetailsState
    extends State<PersonnelDocumentDetailsPage> {
  bool busy = false;

  Future<void> _guard(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      final financial =
          isFinancialDocument(widget.document?.category ?? '');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(financial && failureIsForbidden(error)
              ? 'برای مشاهدهٔ مدارک مالی مجوز ندارید.'
              : error is FormatException
                  ? error.message
                  : error is ApiException
                      ? failureDetail(error)
                      : 'دریافت فایل ممکن نشد.')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _edit(bool replace) => _guard(() async {
        final value = await widget.personnel!.record(widget.document!.id);
        if (!mounted) return;
        if (value['_can_edit'] != true || value['pending_sync'] == true) {
          throw const FormatException('ویرایش این مدرک اکنون ممکن نیست.');
        }
        final saved = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
                builder: (_) => _RecordForm(
                    personId: widget.personId,
                    kind: 'document',
                    repository: widget.personnel!,
                    recordId: widget.document!.id,
                    initial: value,
                    pickFileOnOpen: replace,
                    usedCategories: widget.usedCategories)));
        if (saved == true && mounted) Navigator.pop(context, true);
      });

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          backgroundColor: _canvas,
          appBar: _personnelHeader(context, document == null ? 'جزئیات سند' : 'جزئیات مدرک'),
          body: document == null
            ? _PersonalDocumentBody(load: widget.load!, download: widget.download!, preview: widget.preview!)
            : _body(context, document)));
  }

  Widget _body(BuildContext context, PersonnelDocument document) {
    final readOnly = _readOnly(document);
    final source = document.download;
    // Only an older server sends neither `source` nor `download`; its ids are
    // record ids.
    final download = source != null
        ? (method: source.method, args: source.args)
        : document.source.isEmpty && !readOnly
            ? (
                method: _getRecord,
                args: <String, dynamic>{'name': document.id}
              )
            : null;
    String day(String value) => capDate(value.split(' ').first);
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (document.title.isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(document.title,
                style: const TextStyle(
                    color: _ink, fontSize: 16, fontWeight: FontWeight.w900))),
      CapRows(values: {
        'دسته‌بندی': _categoryLabel(document.category),
        if (document.documentType.isNotEmpty)
          'نوع مدرک': document.documentType,
        'شماره': capText(document.documentNumber),
        'تاریخ صدور': capDate(document.issueDate),
        'تاریخ انقضا': capDate(document.expiryDate),
        'وضعیت': document.statusLabel,
        'فایل': capText(document.filename),
        if (document.created.isNotEmpty) 'تاریخ ثبت': day(document.created),
        if (document.uploadedBy.isNotEmpty) 'ثبت‌کننده': document.uploadedBy,
        if (document.accessLevel.isNotEmpty)
          'سطح دسترسی': document.accessLevel == 'financial'
              ? 'محدود به مجوز مالی'
              : 'عادی',
        if (document.sourceLabel.isNotEmpty) 'منبع': document.sourceLabel,
      }),
      if (document.notes.isNotEmpty)
        _HrInfoCard(title: 'توضیحات', values: {'شرح': document.notes}),
      if (readOnly)
        const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
                'این سند از بخش دیگری آمده است و فقط همان‌جا تغییر می‌کند.',
                style: TextStyle(fontSize: 11, color: AsoudColors.muted))),
      if (download == null)
        const Text('برای این سند فایلی در دسترس نیست.')
      else
        OutlinedButton.icon(
            icon: const Icon(Icons.download_outlined),
            label: const Text('مشاهده/دانلود فایل'),
            onPressed: busy
                ? null
                : () => _guard(() => _openDocumentFile(
                    context, widget.personnel!, download,
                    filename: document.filename,
                    printDocument: widget.printDocument))),
      if (widget.canEdit && !readOnly) ...[
        OutlinedButton.icon(
            icon: const Icon(Icons.edit_outlined),
            label: const Text('ویرایش مشخصات'),
            onPressed: busy ? null : () => _edit(false)),
        OutlinedButton.icon(
            icon: const Icon(Icons.upload_file_outlined),
            label: const Text('جایگزینی فایل (نسخهٔ تازه)'),
            onPressed: busy ? null : () => _edit(true)),
      ],
      _DocumentVersions(
          versions: document.versions,
          onOpen: busy
              ? null
              : (version) => _guard(() => _openDocumentFile(
                  context,
                  widget.personnel!,
                  (method: _getRecord, args: {'name': version.id}),
                  filename: version.filename))),
    ]);
  }
}

class _DocumentVersions extends StatelessWidget {
  const _DocumentVersions({required this.versions, required this.onOpen});
  final List<DocumentVersion> versions;
  final void Function(DocumentVersion)? onOpen;

  @override
  Widget build(BuildContext context) {
    if (versions.isEmpty) return const SizedBox.shrink();
    String day(String value) => capDate(value.split(' ').first);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      capSectionTitle('نسخه‌های پیشین'),
      for (final version in versions)
        Card(
            child: ListTile(
          title: capValueText(capText(version.filename)),
          subtitle: Text([
            'ثبت: ${day(version.uploadedOn)} ${version.uploadedBy}',
            'جایگزینی: ${day(version.replacedOn)} ${version.replacedBy}',
          ].join('\n')),
          trailing: IconButton(
              tooltip: 'دریافت نسخهٔ پیشین',
              icon: const Icon(Icons.download_outlined),
              onPressed: onOpen == null ? null : () => onOpen!(version)),
        )),
    ]);
  }
}

const _getRecord = 'asoud_erp.api.v1.personnel.get_record';
const _downloadPdf = 'frappe.utils.print_format.download_pdf';

/// Opens what the source endpoint of a document answers: base64 content, print
/// HTML, the payslip figures or, for the generic print endpoint, a PDF.
Future<void> _openDocumentFile(
  BuildContext context,
  PersonnelRepository personnel,
  ({String method, Map<String, dynamic> args}) download, {
  required String filename,
  Future<void> Function(String html)? printDocument,
}) async {
  final method = download.method;
  final args = Map<String, dynamic>.of(download.args);
  const noFile = FormatException('برای این سند فایلی در دسترس نیست.');
  if (method == _downloadPdf) {
    final client = personnel.client;
    if (client is! FrappeBinaryDownload) throw noFile;
    final bytes = await (client as FrappeBinaryDownload)
        .downloadBytes(method, args);
    if (context.mounted) {
      await _showFile(context, bytes, '${args['name'] ?? 'document'}.pdf');
    }
    return;
  }
  final Map<String, dynamic> result;
  if (method == _getRecord) {
    result = await personnel.record('${args['name']}');
  } else {
    // Only reads: a download must never be queued as a write.
    if (!method.startsWith('asoud_erp.api.v1.') ||
        !FrappeClient.isReadOnlyMethod(method)) {
      throw noFile;
    }
    final value = await personnel.client.callAsoudMethod(method, data: args);
    if (value is! Map) throw const ApiException.protocol();
    result = Map<String, dynamic>.from(value);
  }
  if (!context.mounted) return;
  final content = '${result['file'] ?? result['content_base64'] ?? ''}';
  final html = '${result['print_html'] ?? result['html'] ?? ''}';
  if (content.isNotEmpty) {
    await _showFile(context, base64Decode(content),
        '${result['filename'] ?? filename}');
  } else if (html.trim().isNotEmpty) {
    await (printDocument ?? printHrDocument)(html);
  } else if (result['earnings'] is List) {
    await Navigator.push<void>(context,
        MaterialPageRoute(builder: (_) => _PayslipView(slip: result)));
  } else {
    throw noFile;
  }
}

bool _startsWith(List<int> bytes, List<int> header) =>
    bytes.length >= header.length &&
    List.generate(header.length, (i) => bytes[i] == header[i]).every((v) => v);
bool _isPdf(List<int> bytes) => _startsWith(bytes, const [37, 80, 68, 70]);
bool _isImage(List<int> bytes) =>
    _startsWith(bytes, const [255, 216, 255]) ||
    _startsWith(bytes, const [137, 80, 78, 71, 13, 10, 26, 10]);

/// Images open in the app, PDFs offer the system preview; both can be saved.
Future<void> _showFile(
    BuildContext context, Uint8List bytes, String filename) async {
  if (bytes.isEmpty) throw const FormatException('فایل خالی است.');
  final name = filename.split(RegExp(r'[/\\]')).last;
  Future<void> save() async {
    await FilePicker.platform.saveFile(fileName: name, bytes: bytes);
  }

  if (_isImage(bytes)) {
    await Navigator.push<void>(
        context,
        MaterialPageRoute(
            builder: (_) => Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                    backgroundColor: _canvas,
                    appBar: _personnelHeader(context, 'نمایش تصویر'),
                    bottomNavigationBar: _HrActionBar(
                        label: 'ذخیره فایل',
                        icon: Icons.download_outlined,
                        onPressed: save),
                    body: Center(
                        child: InteractiveViewer(
                            child: Image.memory(bytes,
                                errorBuilder: (_, e, s) => const Text(
                                    'تصویر قابل نمایش نیست.'))))))));
    return;
  }
  if (!_isPdf(bytes)) return save();
  final view = await showModalBottomSheet<bool>(
      context: context,
      builder: (sheet) => Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: const Text('پیش‌نمایش و چاپ'),
                onTap: () => Navigator.pop(sheet, true)),
            ListTile(
                leading: const Icon(Icons.download_outlined),
                title: const Text('ذخیره فایل'),
                onTap: () => Navigator.pop(sheet, false)),
          ]))));
  if (view == null) return;
  if (view) {
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: name);
  } else {
    await save();
  }
}

class _PayslipView extends StatelessWidget {
  const _PayslipView({required this.slip});
  final Map<String, dynamic> slip;

  @override
  Widget build(BuildContext context) {
    String amount(Object? value) => value == null
        ? capEmpty
        : '${formatNumber(value)} ${slip['currency'] ?? ''}'.trim();
    Map<String, String> lines(String key) => {
          for (final row in slip[key] as List? ?? const [])
            if (row is Map)
              '${row['component'] ?? row['abbr']}': amount(row['amount']),
        };
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            backgroundColor: _canvas,
            appBar: _personnelHeader(context, 'فیش حقوقی'),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              CapRows(values: {
                'دوره':
                    '${capDate('${slip['start_date'] ?? ''}')} تا ${capDate('${slip['end_date'] ?? ''}')}',
                'جمع مزایا': amount(slip['gross_pay']),
                'جمع کسورات': amount(slip['total_deduction']),
                'خالص پرداختی': amount(slip['net_pay']),
              }),
              if (lines('earnings').isNotEmpty) ...[
                capSectionTitle('مزایا'),
                CapRows(values: lines('earnings')),
              ],
              if (lines('deductions').isNotEmpty) ...[
                capSectionTitle('کسورات'),
                CapRows(values: lines('deductions')),
              ],
            ])));
  }
}

class _PersonalDocumentBody extends StatefulWidget {
  const _PersonalDocumentBody({required this.load, required this.download, required this.preview});
  final Future<Map<String, dynamic>> Function() load;
  final Future<({String filename, String contentBase64})> Function() download;
  final void Function(BuildContext, String) preview;

  @override
  State<_PersonalDocumentBody> createState() => _PersonalDocumentBodyState();
}

class _PersonalDocumentBodyState extends State<_PersonalDocumentBody> {
  late Future<Map<String, dynamic>> _document = widget.load();
  int _tab = 0;

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _document,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return ErrorState(failure: snapshot.error!,
          onRetry: () => setState(() => _document = widget.load()));
      }
      final row = snapshot.requireData;
      String value(String key) => '${row[key] ?? ''}';
      String date(String key) => capDate(value(key).split(' ').first);
      final stages = (row['stages'] as List? ?? const []).whereType<Map>();
      final hasPrint = row['has_print'] == true;
      return ListView(padding: const EdgeInsets.all(16), children: [
        Text(value('subject'), style: const TextStyle(
          color: AsoudColors.text, fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        AsoudSegmentedControl<int>(
          value: _tab,
          options: const [
            AsoudSegmentedOption(value: 0, label: 'جزئیات'),
            AsoudSegmentedOption(value: 1, label: 'گردش‌کار'),
            AsoudSegmentedOption(value: 2, label: 'سوابق'),
          ],
          onChanged: (value) => setState(() => _tab = value),
        ),
        const SizedBox(height: 12),
        if (_tab == 0) ...[
          CapRows(values: {
            'نوع سند': value('request_type'),
            'شماره سند': capText(toPersianDigits(value('display_number'))),
            'ذی‌نفع': capText(value('beneficiary')),
            'کد پرسنلی': capText(toPersianDigits(value('personnel_code'))),
            'ماژول': value('module_label'),
            'تاریخ ثبت': date('creation'),
            if (value('issued_on').isNotEmpty) 'تاریخ صدور': date('issued_on'),
            if (value('valid_from').isNotEmpty) 'شروع اعتبار': date('valid_from'),
            if (value('valid_to').isNotEmpty) 'پایان اعتبار': date('valid_to'),
            'وضعیت': value('status_label'),
            if (value('contract_type').isNotEmpty) 'نوع قرارداد': value('contract_type'),
            if (value('terms').isNotEmpty) 'شرایط قرارداد': value('terms'),
            'فایل اصلی': value('filename').isEmpty ? 'فایلی برای نمایش در دسترس نیست' : value('filename'),
          }),
          if (value('filename').isNotEmpty || hasPrint)
            OutlinedButton.icon(
              icon: const Icon(Icons.download_outlined),
              label: Text(hasPrint ? 'دریافت نسخهٔ چاپی' : 'دریافت فایل اصلی'),
              onPressed: () => savePersonnelFileAttachment(context, widget.download),
            ),
          if (hasPrint || value('filename').toLowerCase().endsWith('.pdf'))
            OutlinedButton.icon(
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('پیش‌نمایش و چاپ فایل'),
              onPressed: () => widget.preview(context, value('filename')),
            ),
        ] else if (_tab == 1) ...[
          if (stages.isEmpty) const Text('اطلاعات گردش‌کار این سند در دسترس نیست.'),
          for (final stage in stages)
            CapRows(values: {
              'مرحله': '${stage['title'] ?? ''}',
              'وضعیت': switch (stage['status']) {
                'active' => 'در حال رسیدگی', 'done' => 'انجام‌شده',
                'rejected' => 'رد شده', 'returned' => 'بازگشت برای اصلاح', _ => 'هنوز آغاز نشده',
              },
              if ((stage['assignee_names'] as List? ?? const []).isNotEmpty)
                'مسئولان': (stage['assignee_names'] as List).join('، '),
            }),
        ] else ...[
          CapRows(values: {
            if (value('template_version').isNotEmpty) 'نسخه قالب سند': toPersianDigits(value('template_version')),
            if (value('document_revision').isNotEmpty) 'نسخه ثبت سند': toPersianDigits(value('document_revision')),
            if (value('creation').isNotEmpty) 'ثبت سند': date('creation'),
            if (value('issued_on').isNotEmpty) 'صدور سند': date('issued_on'),
            if (value('signed_on').isNotEmpty) 'ثبت امضا': date('signed_on'),
            if (value('last_modified').isNotEmpty) 'آخرین تغییر ثبت‌شده': date('last_modified'),
          }),
          if (value('workflow_instance').isNotEmpty)
            OutlinedButton.icon(
              icon: const Icon(Icons.history),
              label: const Text('مشاهدهٔ سوابق کامل گردش‌کار'),
              onPressed: () => Navigator.push<void>(context, MaterialPageRoute(
                builder: (_) => WorkflowInstanceDetailPage(instance: value('workflow_instance')))),
            ),
          for (final stage in stages.where((stage) => '${stage['completed_on'] ?? ''}'.isNotEmpty))
            CapRows(values: {
              'مرحله': '${stage['title'] ?? ''}',
              'تاریخ تصمیم': capDate('${stage['completed_on']}'.split(' ').first),
            }),
        ],
      ]);
    },
  );
}
