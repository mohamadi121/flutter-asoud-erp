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

  @override
  Widget build(BuildContext context) {
    final file = widget.file;
    if (file == null) return const SizedBox.shrink();
    if (file.sectionStates['documents'] == 'forbidden') {
      return const Text('مجوز مشاهدهٔ مدارک پرونده را ندارید.');
    }

    final docs = file.documents
        .where((doc) =>
            selectedCategory.isEmpty ||
            doc.category.toLowerCase() == selectedCategory.toLowerCase())
        .toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 4),
      const Text('مدارک پرونده',
          style: TextStyle(
              color: _ink, fontSize: 14, fontWeight: FontWeight.w900)),
      const SizedBox(height: 8),
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final key in ['', ...personnelDocumentCategories]
                .where((key) => !(file.financialHidden && key == 'Financial')))
              Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                      label: Text(
                          key.isEmpty ? 'همه' : documentCategoryLabel(key)),
                      selected: selectedCategory == key,
                      selectedColor: AsoudColors.primary.withValues(alpha: .15),
                      onSelected: (_) =>
                          setState(() => selectedCategory = key))),
          ])),
      const SizedBox(height: 12),
      if (docs.isEmpty)
        const Text('مدرکی ثبت نشده است.')
      else
        for (final document in docs)
          _CapDocumentRow(
              document: document,
              onTap: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                      builder: (_) => PersonnelDocumentDetailsPage(
                          document: document,
                          personnel: widget.personnel)))),
    ]);
  }
}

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
                            const SizedBox(height: 6),
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              CapChip(document.categoryLabel),
                              CapChip(document.statusLabel,
                                  color: documentStatusColor(document)),
                            ]),
                          ])),
                      const Icon(Icons.chevron_left, size: 20),
                    ]))));
  }
}

class PersonnelDocumentDetailsPage extends StatelessWidget {
  const PersonnelDocumentDetailsPage({
    required PersonnelDocument this.document,
    required PersonnelRepository this.personnel,
    super.key,
  }) : load = null, download = null, preview = null;
  const PersonnelDocumentDetailsPage.workspace({
    required Future<Map<String, dynamic>> Function() this.load,
    required Future<({String filename, String contentBase64})> Function() this.download,
    required void Function(BuildContext, String) this.preview,
    super.key,
  }) : document = null, personnel = null;

  final PersonnelDocument? document;
  final PersonnelRepository? personnel;
  final Future<Map<String, dynamic>> Function()? load;
  final Future<({String filename, String contentBase64})> Function()? download;
  final void Function(BuildContext, String)? preview;

  @override
  Widget build(BuildContext context) {
    final document = this.document;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          backgroundColor: _canvas,
          appBar: _personnelHeader(context, document == null ? 'جزئیات سند' : 'جزئیات مدرک'),
          body: document == null
            ? _PersonalDocumentBody(load: load!, download: download!, preview: preview!)
            : ListView(padding: const EdgeInsets.all(16), children: [
            CapRows(values: {
              'نوع': document.categoryLabel,
              'شماره': capText(document.documentNumber),
              'تاریخ صدور': capDate(document.issueDate),
              'تاریخ انقضا': capDate(document.expiryDate),
              'وضعیت': document.statusLabel,
              'فایل': capText(document.filename),
            }),
            OutlinedButton.icon(
                icon: const Icon(Icons.download_outlined),
                label: const Text('مشاهده/دانلود فایل'),
                onPressed: () => savePersonnelFileAttachment(context, () async {
                      final result = await personnel!.record(document.id);
                      return (
                        filename: '${result['filename'] ?? document.filename}',
                        contentBase64: '${result['file'] ?? ''}'
                      );
                    })),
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
          if (value('filename').isNotEmpty)
            OutlinedButton.icon(
              icon: const Icon(Icons.download_outlined),
              label: const Text('دریافت فایل اصلی'),
              onPressed: () => savePersonnelFileAttachment(context, widget.download),
            ),
          if (value('filename').toLowerCase().endsWith('.pdf'))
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
            if (value('creation').isNotEmpty) 'ثبت سند': date('creation'),
            if (value('issued_on').isNotEmpty) 'صدور سند': date('issued_on'),
            if (value('signed_on').isNotEmpty) 'ثبت امضا': date('signed_on'),
          }),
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
