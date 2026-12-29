import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/frappe_client.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/file_name_label.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/widgets/asoud_ui.dart';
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
  String fileType = '', status = 'all';
  Map<String, String> get filters => {'owner': owner.text.trim(),
    'date_from': dateFrom.text.trim(), 'date_to': dateTo.text.trim(),
    'file_type': fileType, 'status': status};
  int offset = 0;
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

  Widget row(Map item) {
    final size = item['size'];
    final name = fileNameLabel(item['filename']?.toString() ?? '');
    final actions = item['allowed_actions'] is List ? item['allowed_actions'] as List : const [];
    final metadata = ListTile(
      onTap: actions.contains('open_request') ? () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => RequestDetailScaffold(
              repository: repository, name: '${item['parent']}'))) : null,
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.attach_file),
      title: Text(name.isEmpty ? 'نام فایل ثبت نشده' : name,
          maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text([
        size is int ? formatFileSize(size) : 'حجم نامشخص',
        formatJalaliIso(item['created'].toString()),
        if (item['author'] != null) item['author'].toString(),
        '${item['parent_title'] ?? 'رکورد مرتبط'}',
        if (item['pending'] == 1) 'در انتظار پیوست',
        if (item['duplicate'] == 1) 'هش یکسان در نتایج؛ نیازمند بررسی',
      ].join(' · ')),
    );
    return Column(children: [metadata,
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
      AsoudSegmentedControl<String>(
        value: module,
        options: const [
          AsoudSegmentedOption(value: 'request', label: 'درخواست‌ها'),
          AsoudSegmentedOption(value: 'communication', label: 'مکاتبات'),
          AsoudSegmentedOption(value: 'form', label: 'فرم‌ها'),
        ],
        onChanged: (value) {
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
              DropdownMenuItem(value: 'attached', child: Text('متصل به رکورد'))],
            onChanged: (value) => setState(() => status = value ?? 'all')),
        TextField(controller: dateFrom, maxLength: 10,
            decoration: const InputDecoration(labelText: 'از تاریخ میلادی (YYYY-MM-DD)')),
        TextField(controller: dateTo, maxLength: 10,
            decoration: const InputDecoration(labelText: 'تا تاریخ میلادی (YYYY-MM-DD)')),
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
          final next = data['next_offset'];
          final items = data['items'] as List;
          return Column(children: [
            Text('${toPersianDigits(data['total'])} فایل مجاز'),
            Text(bytes is int ? 'حجم منطقی ${formatFileSize(bytes)}' : 'حجم کل نامشخص'),
            const Text('حجم فیزیکی و سهمیه از این فهرست محاسبه نمی‌شود.'),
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
