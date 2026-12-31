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
import '../../../hr/data/hr_contracts_repository.dart';
import '../../../hr/presentation/pages/contracts/hr_contract_print_page.dart';
import '../../../hr/presentation/pages/correspondence_page.dart';
import '../../../hr/presentation/pages/personnel_page.dart';
import '../../../hr/presentation/pages/salary_change_orders_page.dart';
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
  Map<String, String> appliedFilters = const {};
  Set<String> availableModules = const {'request'};
  int offset = 0;
  bool opening = false;
  bool current = true;
  Route<void>? childRoute;
  final pageCursors = <String?>[null];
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
      current = false;
      if (!mounted) return;
      final navigator = Navigator.of(context);
      final child = childRoute;
      if (child != null && child.isActive) navigator.removeRoute(child);
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) navigator.removeRoute(route);
    });
    appliedFilters = filters;
    page = fetchPage(0, null);
  }

  @override
  void dispose() {
    current = false;
    scope.cancel();
    search.dispose();
    owner.dispose();
    dateFrom.dispose();
    dateTo.dispose();
    repository.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> fetchPage(int start, String? cursor) async {
    final result = await repository.attachmentInventory(module, term, cursor == null ? start : 0,
        filters: {...appliedFilters, if (cursor != null) 'cursor': cursor,
          if (cursor != null) 'include_summary': '0'});
    if (mounted && current && result['available_modules'] is List) {
      final modules = (result['available_modules'] as List).whereType<String>().toSet();
      if (modules.contains(module)) setState(() => availableModules = modules);
    }
    return result;
  }

  void load(int start, {bool submit = false, String? nextCursor}) {
    if (!mounted || !current) return;
    setState(() {
      if (submit) { term = search.text.trim(); appliedFilters = filters; }
      if (start == 0) {
        pageCursors
          ..clear()
          ..add(null);
      } else if (nextCursor != null) {
        while (pageCursors.length > start ~/ 25) {
          pageCursors.removeLast();
        }
        pageCursors.add(nextCursor);
      }
      offset = start;
      final cursor = pageCursors.length > start ~/ 25 ? pageCursors[start ~/ 25] : null;
      page = fetchPage(start, cursor);
    });
  }

  Future<void> pushScoped(Widget destination) async {
    if (!mounted || !current) return;
    final route = MaterialPageRoute<void>(builder: (_) => destination);
    childRoute = route;
    try {
      await Navigator.of(context).push(route);
    } finally {
      if (identical(childRoute, route)) childRoute = null;
    }
  }

  Future<void> changeTemporary(Map item, {required bool restore}) async {
    if (opening || !current) return;
    setState(() => opening = true);
    try {
      if (!restore) {
        final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
          title: const Text('انتقال به سطل بازیافت'),
          content: const Text('فایل موقت از فهرست فعال خارج می‌شود؛ محتوای اصلی برای بازیابی محفوظ می‌ماند.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأیید')),
          ],
        ));
        if (confirmed != true || !mounted || !current) return;
      }
      final result = await FormRepository(context.read<FrappeApiClient>(), widget.company)
          .call(restore ? 'restore_temporary_attachment' : 'remove_temporary_attachment',
              {'company': widget.company, 'name': item['name']});
      if (!mounted || !current) return;
      if (result is! Map || result['name'] != item['name']) throw StateError('بازیابی تأیید نشد.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(restore
          ? 'فایل بازیابی شد؛ آن را از فایل‌های موقت در فرم اصلی انتخاب کنید.'
          : 'فایل به سطل بازیافت منتقل شد.')));
      load(0);
    } catch (error) {
      if (mounted && current) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(error))));
    } finally {
      if (mounted && current) setState(() => opening = false);
    }
  }

  Future<void> showUsage() async {
    if (opening || !current) return;
    final future = repository.attachmentUsage();
    final route = DialogRoute<void>(context: context, builder: (context) => AlertDialog(
      title: const Text('مصرف فایل‌های مجاز دفتر'),
      content: FutureBuilder<Map<String, dynamic>>(future: future, builder: (context, snapshot) {
        if (!current) return const SizedBox.shrink();
        if (snapshot.hasError) return Text(failureMessage(snapshot.error));
        final data = snapshot.data;
        if (data == null) return const LinearProgressIndicator();
        String volume(Object? value) => value is int ? formatFileSize(value) : 'نامشخص';
        final modules = data['modules'] as Map;
        const labels = {'request': 'درخواست‌ها', 'communication': 'مکاتبات', 'directive': 'دستورات',
          'form': 'فرم‌ها', 'personnel': 'پرسنلی', 'contract': 'قراردادها', 'task': 'وظایف',
          'temporary': 'موقت', 'salary': 'تخصیص ساختار حقوق'};
        return SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('حجم منطقی: ${volume(data['logical_bytes'])}'),
          Text('حجم فیزیکی: ${volume(data['physical_bytes'])}'),
          Text('سهمیه اطلاع‌رسانی: ${volume(data['quota_bytes'])}'),
          const Text('فقط فایل‌های مجاز شما؛ سهمیه محدودیت بارگذاری نیست.'),
          const Divider(),
          for (final entry in modules.entries)
            if (entry.value is Map)
              Text("${labels[entry.key] ?? entry.key}: ${volume((entry.value as Map)['logical_bytes'])}"),
        ]));
      }),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('بستن'))],
    ));
    childRoute = route;
    try { await Navigator.of(context).push(route); }
    finally { if (identical(childRoute, route)) childRoute = null; }
  }

  Future<void> pickDate(bool start) async {
    final selected = await showAsoudJalaliPicker(context,
        initialDate: start ? from : to, title: start ? 'از تاریخ' : 'تا تاریخ');
    if (!mounted || !current || selected == null) return;
    setState(() {
      if (start) { from = selected; } else { to = selected; }
      (start ? dateFrom : dateTo).text = formatJalaliIso(selected.toIso8601String());
    });
  }

  Future<void> openRecord(Map item) async {
    if (opening || !current) return;
    setState(() => opening = true);
    final client = context.read<FrappeApiClient>();
    final name = '${item['parent']}';
    PersonnelRepository? people;
    try {
      if (module == 'communication' && item['formal_letter'] != true) {
        await openCorrespondenceDetail(context,
            CorrespondenceRepository(client, widget.company), name);
      } else if (module == 'salary') {
        final order = item['salary_order'];
        final employee = item['employee'];
        if (order is! String || order.isEmpty || employee is! String || employee.isEmpty) return;
        await pushScoped(SalaryChangeOrdersPage(company: widget.company,
            employee: employee, initialOrder: order, initialMode: SalaryChangeOrdersMode.preview));
      } else if (module == 'contract') {
        final contracts = ServerHrContractsRepository(client);
        final contract = await contracts.getContract(company: widget.company, id: name);
        if (!mounted || !current) return;
        await pushScoped(HrContractPrintPage(contract: contract,
            loadPayload: () => contracts.getPrintPayload(company: widget.company, id: name)));
      } else {
        if (module == 'personnel') people = PersonnelRepository(client).scopedFor(widget.company);
        final Widget? destination = switch (module) {
          'communication' => LetterDetailPage(repository: LetterRepository(client, widget.company), name: name),
          'request' => RequestDetailScaffold(repository: repository, name: name),
          'directive' => DirectiveDetailPage(id: name, company: widget.company),
          'form' => TrafficRequestDetailsPage(repository: FormRepository(client, widget.company),
              entry: name, genericTitle: '${item['parent_title']}'),
          'task' => WorkflowTaskDetailPage(task: name, recoveryCompany: widget.company),
          'personnel' => PersonnelDetailPage(
              id: name, repository: people!,
              fileRepository: PersonnelFileRepository(client, scopedCompany: widget.company),
              showDocuments: true, showEmployment: false,
              scopeIsCurrent: () => current),
          _ => null,
        };
        if (destination != null) {
          await pushScoped(destination);
        }
      }
      if (mounted && current) load(0);
    } catch (error) {
      if (mounted && current) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(error))));
    } finally {
      people?.dispose();
      if (mounted && current) setState(() => opening = false);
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
      if (actions.contains('restore_temporary')) TextButton(
          onPressed: opening ? null : () => changeTemporary(item, restore: true),
          child: const Text('بازیابی برای استفاده در فرم اصلی')),
      if (actions.contains('remove_temporary')) TextButton(
          onPressed: opening ? null : () => changeTemporary(item, restore: false),
          child: const Text('انتقال به سطل بازیافت')),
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
          DropdownMenuItem(value: 'salary', child: Text('تخصیص ساختار حقوق')),
          DropdownMenuItem(value: 'directive', child: Text('دستورات مدیران')),
          DropdownMenuItem(value: 'task', child: Text('وظایف')),
          DropdownMenuItem(value: 'temporary', child: Text('بارگذاری‌های موقت من')),
        ].where((item) => availableModules.contains(item.value)).toList(),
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
      TextButton.icon(onPressed: opening ? null : showUsage,
          icon: const Icon(Icons.storage_outlined), label: const Text('گزارش مصرف دفتر')),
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
          final next = data['next_cursor'];
          final items = data['items'] as List;
          return Column(children: [
            if (data['summary_complete'] != false) ...[
              Text('${toPersianDigits(data['total'])} فایل مجاز'),
              Text(bytes is int ? 'حجم منطقی ${formatFileSize(bytes)}' : 'حجم کل نامشخص'),
              Text(physical is int ? 'حجم فیزیکی فایل‌های مجاز این فیلتر: ${formatFileSize(physical)}'
                  : measured is int ? 'حجم فیزیکی نامشخص؛ بخش قابل‌اندازه‌گیری: ${formatFileSize(measured)}'
                  : 'حجم فیزیکی نامشخص'),
            ],
            if (items.isEmpty) const Text('پیوستی یافت نشد.'),
            for (final item in items.whereType<Map>()) row(item),
            Wrap(children: [
              if (offset > 0) TextButton(onPressed: () => load(offset - 25),
                  child: const Text('صفحه قبل')),
              if (next is String) TextButton(onPressed: () => load(offset + 25, nextCursor: next),
                  child: const Text('صفحه بعد'))
              else if (data['next_offset'] is int) TextButton(onPressed: () => load(offset + 25),
                  child: const Text('صفحه بعد')),
            ]),
          ]);
        },
      ),
    ]),
  );
}
