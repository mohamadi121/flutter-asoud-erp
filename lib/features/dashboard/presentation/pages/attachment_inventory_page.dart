import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/frappe_client.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/file_name_label.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/asoud_jalali_picker.dart';
import '../../../directives/presentation/directive_pages.dart';
import '../../../form_builder/form_repository.dart';
import '../../../form_builder/form_runtime/traffic_request_details.dart';
import '../../../hr/data/correspondence_repository.dart';
import '../../../hr/data/personnel_repository.dart';
import '../../../hr/data/personnel_file_repository.dart';
import '../../../hr/presentation/pages/correspondence_page.dart';
import '../../../hr/presentation/pages/personnel_page.dart';
import '../../../workflows/presentation/pages/workflow_task_detail_page.dart';
import '../../../secretariats/data/letter_repository.dart';
import '../../../secretariats/presentation/letter_pages.dart';
import '../../../workflows/data/generic_request_repository.dart';
import '../../../workflows/presentation/widgets/request_attachments.dart';
import '../../../workflows/presentation/widgets/request_detail_scaffold.dart';
import '../../../workflows/domain/entities/request_models.dart';

class AttachmentInventoryPage extends StatefulWidget {
  const AttachmentInventoryPage({required this.company, super.key});
  final String company;

  @override
  State<AttachmentInventoryPage> createState() => _AttachmentInventoryState();
}

class _AttachmentInventoryState extends State<AttachmentInventoryPage> {
  late final GenericRequestRepository repository;
  late final StreamSubscription<void> scope;
  final search = TextEditingController();
  String module = 'request';
  String term = '';
  final owner = TextEditingController();
  final dateFrom = TextEditingController();
  final dateTo = TextEditingController();
  DateTime? from, to;
  String fileType = '', status = 'all';
  Map<String, String> get filters => {'owner': owner.text.trim(),
    'date_from': from?.toIso8601String().substring(0, 10) ?? '',
    'date_to': to?.toIso8601String().substring(0, 10) ?? '',
    'file_type': fileType, 'status': status};
  int offset = 0;
  bool opening = false;
  late Future<Map<String, dynamic>> page;

  @override
  void initState() {
    super.initState();
    final client = context.read<FrappeApiClient>();
    repository = GenericRequestRepository(client, widget.company);
    final changes = client is FrappeClient
        ? client.fileScopeChanges
        : client.authenticationChanges.map<void>((_) {});
    scope = changes.listen((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) Navigator.of(context).removeRoute(route);
    });
    page = repository.attachmentInventory(module, term, offset, filters: filters);
  }

  @override
  void dispose() {
    scope.cancel();
    search.dispose();
    owner.dispose();
    dateFrom.dispose();
    dateTo.dispose();
    repository.dispose();
    super.dispose();
  }

  void load(int start, {bool submit = false}) {
    setState(() {
      if (submit) term = search.text.trim();
      offset = start;
      page = repository.attachmentInventory(module, term, offset, filters: filters);
    });
  }

  Future<void> pickDate(bool start) async {
    final selected = await showAsoudJalaliPicker(context,
        initialDate: start ? from : to, title: start ? 'از تاریخ' : 'تا تاریخ');
    if (!mounted || selected == null) return;
    setState(() {
      if (start) { from = selected; } else { to = selected; }
      (start ? dateFrom : dateTo).text = formatJalaliIso(selected.toIso8601String());
    });
  }

  Future<void> openRecord(Map item) async {
    if (opening) return;
    setState(() => opening = true);
    final client = context.read<FrappeApiClient>();
    final name = '${item['parent']}';
    PersonnelRepository? people;
    try {
      if (module == 'communication' && item['formal_letter'] != true) {
        await openCorrespondenceDetail(context,
            CorrespondenceRepository(client, widget.company), name);
      } else {
        if (module == 'personnel') people = PersonnelRepository(client).scopedFor(widget.company);
        final Widget? destination = switch (module) {
          'communication' => LetterDetailPage(repository: LetterRepository(client, widget.company), name: name),
          'request' => RequestDetailScaffold(repository: repository, name: name),
          'directive' => DirectiveDetailPage(id: name, company: widget.company),
          'form' => TrafficRequestDetailsPage(repository: FormRepository(client, widget.company),
              entry: name, genericTitle: '${item['parent_title']}'),
          'task' => WorkflowTaskDetailPage(task: name, recoveryCompany: widget.company),
          'personnel' => PersonnelDetailPage(id: name, repository: people!,
              fileRepository: PersonnelFileRepository(client, scopedCompany: widget.company),
              showDocuments: true),
          _ => null,
        };
        if (destination != null) {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => destination));
        }
      }
      if (mounted) load(offset);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(error))));
    } finally {
      people?.dispose();
      if (mounted) setState(() => opening = false);
    }
  }

  Widget row(Map item) {
    final size = item['size'];
    final name = fileNameLabel(item['filename']?.toString() ?? '');
    final actions = item['allowed_actions'] is List ? item['allowed_actions'] as List : const [];
    final metadata = ListTile(
      onTap: actions.contains('open_request') || actions.contains('open_record')
          ? () => openRecord(item) : null,
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.attach_file),
      title: Text(name.isEmpty ? 'نام فایل ثبت نشده' : name,
          maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text([
        size is int ? formatFileSize(size) : 'حجم نامشخص',
        formatJalaliIso(item['created'].toString()),
        if (item['author'] != null) item['author'].toString(),
        '${item['parent_title'] ?? 'رکورد مرتبط'}',
        switch (item['state']) {
          'review' => 'نیازمند بررسی؛ محتوای اصلی محفوظ است',
          'deleted' => 'حذف‌شده',
          'pending' => 'در انتظار پیوست',
          _ => 'متصل به رکورد',
        },
      ].join(' · ')),
    );
    return Column(children: [metadata,
      if (actions.contains('restore_in_record')) TextButton(
          onPressed: () => openRecord(item), child: const Text('بررسی و بازیابی در رکورد اصلی')),
      if (actions.contains('download')) RequestAttachmentTile(
          attachment: RequestAttachment.fromMap(item), repository: repository,
          entryName: module == 'form' ? '${item['parent']}' : null),
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AsoudHeader(title: 'پیوست‌های دفتر', subtitle: widget.company,
        action: IconButton(icon: const Icon(Icons.refresh), onPressed: () => load(0))),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      DropdownButtonFormField<String>(
        initialValue: module,
        decoration: const InputDecoration(labelText: 'ماژول'),
        items: const [
          DropdownMenuItem(value: 'request', child: Text('درخواست‌ها')),
          DropdownMenuItem(value: 'communication', child: Text('مکاتبات')),
          DropdownMenuItem(value: 'form', child: Text('فرم‌ها')),
          DropdownMenuItem(value: 'personnel', child: Text('پرونده پرسنلی')),
          DropdownMenuItem(value: 'contract', child: Text('قراردادهای پرسنلی')),
          DropdownMenuItem(value: 'directive', child: Text('دستورات مدیران')),
          DropdownMenuItem(value: 'task', child: Text('وظایف')),
          DropdownMenuItem(value: 'temporary', child: Text('بارگذاری‌های موقت من')),
        ],
        onChanged: (value) {
          if (value == null) return;
          module = value;
          load(0, submit: true);
        },
      ),
      TextField(
        controller: search,
        maxLength: 140,
        onSubmitted: (_) => load(0, submit: true),
        decoration: InputDecoration(labelText: 'نام فایل یا رکورد مرتبط',
          counterText: '', suffixIcon: IconButton(icon: const Icon(Icons.search),
              onPressed: () => load(0, submit: true))),
      ),
      ExpansionTile(title: const Text('فیلترهای بیشتر'), children: [
        TextField(controller: owner, maxLength: 140,
            decoration: const InputDecoration(labelText: 'نام بارگذار', counterText: '')),
        DropdownButtonFormField<String>(initialValue: fileType,
            decoration: const InputDecoration(labelText: 'نوع فایل'),
            items: [const DropdownMenuItem(value: '', child: Text('همه انواع')),
              for (final type in const ['pdf', 'png', 'jpg', 'jpeg', 'doc', 'docx', 'xls', 'xlsx', 'csv'])
                DropdownMenuItem(value: type, child: Text(type.toUpperCase()))],
            onChanged: (value) => setState(() => fileType = value ?? '')),
        DropdownButtonFormField<String>(initialValue: status,
            decoration: const InputDecoration(labelText: 'وضعیت اتصال'),
            items: const [DropdownMenuItem(value: 'all', child: Text('همه')),
              DropdownMenuItem(value: 'pending', child: Text('در انتظار پیوست')),
              DropdownMenuItem(value: 'deleted', child: Text('سطل بازیافت')),
              DropdownMenuItem(value: 'review', child: Text('نیازمند بررسی')),
              DropdownMenuItem(value: 'attached', child: Text('متصل به رکورد'))],
            onChanged: (value) => setState(() => status = value ?? 'all')),
        TextField(controller: dateFrom, readOnly: true, onTap: () => pickDate(true),
            decoration: InputDecoration(labelText: 'از تاریخ شمسی', suffixIcon: IconButton(
              tooltip: 'پاک کردن تاریخ', icon: const Icon(Icons.clear),
              onPressed: () => setState(() { from = null; dateFrom.clear(); })))),
        TextField(controller: dateTo, readOnly: true, onTap: () => pickDate(false),
            decoration: InputDecoration(labelText: 'تا تاریخ شمسی', suffixIcon: IconButton(
              tooltip: 'پاک کردن تاریخ', icon: const Icon(Icons.clear),
              onPressed: () => setState(() { to = null; dateTo.clear(); })))),
        TextButton(onPressed: () => load(0, submit: true), child: const Text('اعمال فیلترها')),
      ]),
      const SizedBox(height: 12),
      FutureBuilder<Map<String, dynamic>>(
        key: ObjectKey(page),
        future: page,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Column(children: [
              Text(failureMessage(snapshot.error)),
              TextButton(onPressed: () => load(offset), child: const Text('تلاش دوباره')),
            ]);
          }
          final data = snapshot.data;
          if (data == null) return const LinearProgressIndicator();
          final bytes = data['logical_bytes'];
          final physical = data['physical_bytes'];
          final measured = data['known_physical_bytes'];
          final next = data['next_offset'];
          final items = data['items'] as List;
          return Column(children: [
            Text('${toPersianDigits(data['total'])} فایل مجاز'),
            Text(bytes is int ? 'حجم منطقی ${formatFileSize(bytes)}' : 'حجم کل نامشخص'),
            Text(physical is int ? 'حجم فیزیکی فایل‌های مجاز این فیلتر: ${formatFileSize(physical)}'
                : measured is int ? 'حجم فیزیکی نامشخص؛ بخش قابل‌اندازه‌گیری: ${formatFileSize(measured)}'
                : 'حجم فیزیکی نامشخص'),
            const Text('این ارقام مصرف کل سرور نیستند. سهمیه مشخص نشده است.'),
            if (items.isEmpty) const Text('پیوستی یافت نشد.'),
            for (final item in items.whereType<Map>()) row(item),
            Wrap(children: [
              if (offset > 0) TextButton(onPressed: () => load(offset - 25),
                  child: const Text('صفحه قبل')),
              if (next is int) TextButton(onPressed: () => load(next),
                  child: const Text('صفحه بعد')),
            ]),
          ]);
        },
      ),
    ]),
  );
}
