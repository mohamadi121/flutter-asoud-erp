import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../directives/presentation/widgets/directive_widgets.dart';
import '../../hr/presentation/widgets/hr_document_print.dart';
import '../../workflows/presentation/pages/workflow_instance_detail_page.dart';
import '../data/letter_repository.dart';
import 'letter_editor.dart';
import 'letter_options.dart';

class LetterListPage extends StatefulWidget {
  const LetterListPage(
      {required this.repository,
      required this.title,
      this.filters = const {},
      this.report = false,
      super.key});
  final LetterRepository repository;
  final String title;
  final Map<String, dynamic> filters;
  final bool report;
  @override
  State<LetterListPage> createState() => _LetterListPageState();
}

class _LetterListPageState extends State<LetterListPage> {
  List<Map<String, dynamic>> rows = [];
  Map<String, dynamic> capabilities = {};
  int? next;
  int total = 0, generation = 0;
  int pageStart = 0;
  Map<String, dynamic> appliedFilters = {};
  bool busy = true, revoked = false;
  String search = '';
  DateTime? from, to;
  String state = 'all';
  Object? error;
  StreamSubscription<bool>? scope;
  @override
  void initState() {
    super.initState();
    scope = widget.repository.accessChanges.listen((_) {
      if (mounted) {
        setState(() {
          revoked = true;
          rows = [];
          capabilities = {};
          generation++;
        });
      }
    });
    load();
  }

  @override
  void dispose() {
    scope?.cancel();
    super.dispose();
  }

  Future<void> load({bool more = false, int? offset}) async {
    if (revoked) return;
    final request = ++generation;
    final start = offset ?? (more ? next ?? 0 : 0);
    final filters = <String, dynamic>{
      ...widget.filters,
      'search': search,
      if (state != 'all') 'state': state,
      'date_from': from?.toIso8601String().split('T').first,
      'date_to': to?.toIso8601String().split('T').first
    };
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.repository
          .call(widget.report ? 'get_report' : 'list_letters', {
        'filters': filters,
        'start': start,
      });
      if (!mounted || request != generation) return;
      setState(() {
        rows = letterRows(result['items']);
        pageStart = start;
        appliedFilters = filters;
        total = result['total'] as int;
        next = result['next_start'] as int?;
        capabilities = Map<String, dynamic>.from(result['capabilities'] as Map);
      });
    } catch (e) {
      if (mounted && request == generation) {
        setState(() {
          error = e;
          rows = [];
          capabilities = {};
        });
      }
    } finally {
      if (mounted && request == generation) setState(() => busy = false);
    }
  }

  Future<void> open(String name) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) =>
            LetterDetailPage(repository: widget.repository, name: name)));
    if (mounted) await load();
  }

  Future<void> export() async {
    if (capabilities['correspondence.export'] != true) return;
    if (busy || revoked) return;
    setState(() => busy = true);
    try {
      final result = await widget.repository.call(
          'get_export_page', {'filters': appliedFilters, 'start': pageStart});
      if (!mounted || revoked) return;
      await FilePicker.platform.saveFile(
          fileName: 'correspondence.csv',
          bytes: Uint8List.fromList(utf8.encode(result['csv'] as String)));
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          backgroundColor: AsoudColors.background,
          appBar: AsoudHeader(title: widget.title),
          body: revoked
              ? const Center(child: Text('دفتر یا نشست تغییر کرده است.'))
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    TextField(
                        decoration: InputDecoration(
                            labelText: capabilities['correspondence.read'] == false
                                ? 'جست‌وجوی شماره رسمی'
                                : 'جست‌وجوی شماره، موضوع یا طرف مکاتبه',
                            suffixIcon: const Icon(Icons.search)),
                        onChanged: (v) => search = v,
                        onSubmitted: (_) => load()),
                    TextButton(
                        onPressed: busy ? null : load,
                        child: const Text('جست‌وجو')),
                    ExpansionTile(
                        title: const Text('فیلتر وضعیت و تاریخ ثبت'),
                        children: [
                          DropdownButtonFormField<String>(
                              initialValue: state,
                              isExpanded: true,
                              items: [
                                for (final value in [
                                  'all',
                                  'Draft',
                                  'Review',
                                  'Approved',
                                  'Registered',
                                  'Voided',
                                  'Archived'
                                ])
                                  DropdownMenuItem(
                                      value: value,
                                      child: Text(value == 'all'
                                          ? 'همه وضعیت‌ها'
                                          : letterLabel(value)))
                              ],
                              onChanged: busy
                                  ? null
                                  : (value) => setState(() => state = value!)),
                          DirectiveDateField(
                              label: 'از تاریخ',
                              value: from,
                              firstDate: DateTime(1900),
                              lastDate: DateTime(2200),
                              onChanged: (v) => setState(() => from = v)),
                          DirectiveDateField(
                              label: 'تا تاریخ',
                              value: to,
                              firstDate: DateTime(1900),
                              lastDate: DateTime(2200),
                              onChanged: (v) => setState(() => to = v)),
                          TextButton(
                              onPressed: busy ? null : load,
                              child: const Text('اعمال فیلتر')),
                        ]),
                    if (busy) const LinearProgressIndicator(),
                    if (widget.report && rows.isNotEmpty &&
                        capabilities['correspondence.export'] == true)
                      OutlinedButton(
                          onPressed: busy ? null : export,
                          child: const Text('خروجی CSV همین صفحه')),
                    if (error != null) Text(failureMessage(error!)),
                    if (!busy && error == null)
                      Text('تعداد کل: ${toPersianDigits(total.toString())}'),
                    if (!widget.report)
                      Wrap(spacing: 8, children: [
                        for (final direction in ['Incoming', 'Outgoing'])
                          if (capabilities[direction] == true &&
                              (widget.filters['direction'] == null ||
                                  widget.filters['direction'] == direction))
                            FilledButton(
                                onPressed: busy
                                    ? null
                                    : () async {
                                        final result =
                                            await Navigator.of(context).push<
                                                Map<String,
                                                    dynamic>>(MaterialPageRoute(
                                                builder: (_) => LetterEditor(
                                                    repository:
                                                        widget.repository,
                                                    direction: direction,
                                                    canMarkConfidential: capabilities[
                                                        'correspondence.confidential.read'] == true,
                                                    secretariat: widget.filters[
                                                            'secretariat']
                                                        as String?)));
                                        if (mounted && result != null &&
                                            (result['capabilities'] as Map?)?['correspondence.read'] == true) {
                                          await open(result['id'] as String);
                                        } else if (mounted && result != null) {
                                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('پیش‌نویس ثبت شد.')));
                                        }
                                      },
                                child: Text(
                                    'نامه ${letterLabel(direction)} جدید')),
                      ]),
                    for (final row in rows)
                      Card(
                          child: ListTile(
                              title: Text(row['subject'] as String? ??
                                  'نامه ${letterLabel(row['direction'])}'),
                              subtitle: Text(
                                  '${row['official_number'] ?? 'بدون شماره رسمی'} · ${letterLabel(row['state'])}\n'
                                  '${row['sender'] ?? 'اطلاعات ثبتی'} · ${letterLabel(row['delivery_status'])}'),
                              onTap: capabilities['correspondence.read'] == true && row['id'] is String
                                  ? () => open(row['id'] as String)
                                  : null)),
                    if (!busy && error == null && rows.isEmpty)
                      const Text('نامه‌ای در این محدوده یافت نشد.'),
                    if (pageStart > 0)
                      TextButton(
                          onPressed:
                              busy ? null : () => load(offset: pageStart - 30),
                          child: const Text('صفحه قبل')),
                    if (next != null)
                      TextButton(
                          onPressed: busy ? null : () => load(more: true),
                          child: const Text('بیشتر')),
                  ]))));
}

class LetterDetailPage extends StatefulWidget {
  const LetterDetailPage(
      {required this.repository, required this.name, this.forEdit = false, super.key});
  final LetterRepository repository;
  final String name;
  final bool forEdit;
  @override
  State<LetterDetailPage> createState() => _LetterDetailPageState();
}

class _LetterDetailPageState extends State<LetterDetailPage> {
  Map<String, dynamic>? detail;
  List<Map<String, dynamic>> events = [];
  int? next;
  bool busy = false, revoked = false, picking = false;
  Object? error, historyError;
  String? fingerprint, requestKey;
  StreamSubscription<bool>? scope;
  @override
  void initState() {
    super.initState();
    scope = widget.repository.accessChanges.listen((_) {
      if (mounted) {
        setState(() {
          revoked = true;
          detail = null;
          events = [];
        });
      }
    });
    load();
  }

  @override
  void dispose() {
    scope?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final value =
          await widget.repository.call('get_letter', {
            'name': widget.name, if (widget.forEdit) 'for_edit': 1,
          });
      if (mounted && !revoked) {
        setState(() {
          detail = value;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          detail = null;
          error = e;
        });
      }
    }
  }

  Future<void> history({bool more = false}) async {
    try {
      final value = await widget.repository
          .call('get_history', {'name': widget.name, 'start': more ? next : 0});
      if (mounted && !revoked) {
        setState(() {
          events = [
            ...(more ? events : <Map<String, dynamic>>[]),
            ...letterRows(value['items'])
          ];
          next = value['next_start'] as int?;
          historyError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => historyError = e);
    }
  }

  bool can(String action) => (detail?['capabilities'] as Map?)?[action] == true;
  Future<void> mutate(String method,
      [Map<String, dynamic> extra = const {}]) async {
    if (busy || revoked || detail == null) return;
    final data = {
      'name': widget.name,
      'revision': detail!['revision'],
      ...extra
    };
    if (method == 'upload_attachment') data.remove('revision');
    final encoded = jsonEncode([method, data]);
    if (fingerprint != encoded) {
      fingerprint = encoded;
      requestKey = directiveRequestKey();
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final value = await widget.repository
          .call(method, {...data, 'request_key': requestKey});
      if (mounted && !revoked) {
        setState(() {
          detail = value;
          fingerprint = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e;
          if (failureIsForbidden(e)) {
            detail = null;
            events = [];
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> act(String method) async {
    if (busy || revoked) return;
    if (method == 'submit_letter') {
      final choice =
          await pickLetterOption(context, widget.repository, 'گردش کار', {
        'kind': 'workflows',
        'direction': detail!['letter_direction'],
      });
      if (choice != null && mounted) {
        await mutate(method, {'workflow_name': choice['id']});
      }
      return;
    }
    final extra = await showDialog<Map<String, dynamic>>(
        context: context, builder: (_) => _LetterAction(method: method));
    if (extra != null && mounted) await mutate(method, extra);
  }

  Future<void> upload() async {
    if (busy || picking || revoked) return;
    setState(() => picking = true);
    try {
      final file = await openFile();
      if (file == null || !mounted || revoked) return;
      if (await file.length() > 10 * 1024 * 1024) {
        throw StateError('حجم فایل بیش از ده مگابایت است.');
      }
      await mutate('upload_attachment', {
        'filename': file.name,
        'purpose':
            detail?['letter_state'] == 'Registered' ? 'delivery' : 'attachment',
        if (detail?['letter_state'] == 'Registered')
          'delivery_kind': detail?['letter_direction'] == 'Incoming' ? 'Received' : 'Sent',
        'content_base64': base64Encode(await file.readAsBytes())
      });
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> download(String id) async {
    try {
      final value = await widget.repository
          .call('download_attachment', {'name': widget.name, 'attachment': id});
      if (!mounted || revoked) return;
      await FilePicker.platform.saveFile(
          fileName: value['filename'] as String,
          bytes: base64Decode(value['content_base64'] as String));
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final draft = d?['letter_state'] == 'Draft';
    final registered = d?['letter_state'] == 'Registered';
    if (widget.forEdit && d != null && !revoked) {
      if (!draft || !can('draft.update')) {
        return const Scaffold(body: Center(child: Text('این پیش‌نویس قابل ویرایش نیست.')));
      }
      return LetterEditor(repository: widget.repository,
          direction: d['letter_direction'] as String,
          canMarkConfidential: can('correspondence.confidential.read'), draft: d);
    }
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            backgroundColor: AsoudColors.background,
            appBar: const AsoudHeader(title: 'جزئیات نامه'),
            body: revoked
                ? const Center(child: Text('دسترسی تغییر کرده است.'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    if (error != null) Text(failureMessage(error!)),
                    TextButton(
                        onPressed: busy ? null : load,
                        child: const Text('تازه‌سازی')),
                    if (d != null) ...[
                      if (can('correspondence.print'))
                        HrDocumentPrintButton(loadHtml: () async {
                          final value = await widget.repository
                              .call('get_print_html', {'name': widget.name});
                          return value['html'] as String;
                        }),
                      DirectiveSection(
                          title: '${d['subject']}',
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                    '${d['official_number'] ?? 'بدون شماره رسمی'} · ${letterLabel(d['letter_state'])}'),
                                if (d['confidential'] == true)
                                  const Text('محرمانه'),
                                SelectableText('${d['content_text'] ?? ''}'),
                                Text('طرف مکاتبه: ${d['party_title'] ?? '—'}'),
                                Text(
                                    'شماره مرجع: ${d['reference_number'] ?? '—'}'),
                                Text(
                                    'تحویل: ${letterLabel(d['delivery_status'])}'),
                                for (final r in letterRows(d['recipients']))
                                  Text(
                                      '${r['title']} · ${r['kind'] == 'CC' ? 'رونوشت' : 'گیرنده'}'),
                              ])),
                      if (busy) const LinearProgressIndicator(),
                      if (d['workflow_instance'] is String &&
                          (d['workflow_instance'] as String).isNotEmpty)
                        OutlinedButton(
                            onPressed: () async {
                              await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                      builder: (_) =>
                                          WorkflowInstanceDetailPage(
                                              instance: d['workflow_instance']
                                                  as String)));
                              if (mounted) await load();
                            },
                            child:
                                const Text('گردش کار، ارجاع و اقدامات نامه')),
                      if (d['letter_direction'] == 'Incoming' &&
                          d['can_reply'] == true)
                        OutlinedButton(
                            onPressed: busy
                                ? null
                                : () async {
                                    await Navigator.of(context).push(
                                        MaterialPageRoute<Map<String, dynamic>>(
                                            builder: (_) => LetterEditor(
                                                repository: widget.repository,
                                                direction: 'Outgoing',
                                                canMarkConfidential: can('correspondence.confidential.read'),
                                                secretariat:
                                                    d['secretariat'] as String?,
                                                replyTo: widget.name)));
                                    if (mounted) await load();
                                  },
                            child: const Text('تنظیم پاسخ صادره مرتبط')),
                      if (draft && can('draft.update'))
                        OutlinedButton(
                            onPressed: busy
                                ? null
                                : () async {
                                    final result = await Navigator.of(context)
                                        .push<Map<String, dynamic>>(
                                            MaterialPageRoute(
                                                builder: (_) => LetterDetailPage(
                                                    repository:
                                                        widget.repository,
                                                    name: widget.name,
                                                    forEdit: true)));
                                    if (mounted && result != null) {
                                      await load();
                                    }
                                  },
                            child: const Text('ویرایش پیش‌نویس')),
                      if (can('registration.${('${d['letter_direction']}').toLowerCase()}') &&
                          (draft && d['letter_direction'] == 'Incoming' ||
                              d['letter_state'] == 'Approved'))
                        FilledButton(
                            onPressed:
                                busy ? null : () => act('register_letter'),
                            child: const Text('ثبت قطعی و تخصیص شماره')),
                      if (can('correspondence.route') &&
                          (registered ||
                              draft && d['letter_direction'] == 'Outgoing'))
                        OutlinedButton(
                            onPressed: busy ? null : () => act('submit_letter'),
                            child: const Text('ارجاع به گردش کار')),
                      if (registered &&
                          (can('delivery.send') || can('delivery.receive')))
                        OutlinedButton(
                            onPressed: busy
                                ? null
                                : () async {
                                    final extra = await showDialog<
                                            Map<String, dynamic>>(
                                        context: context,
                                        builder: (_) => _LetterAction(
                                            method: 'record_delivery',
                                            canSend: d['letter_direction'] == 'Outgoing' && can('delivery.send'),
                                            canReceive: d['letter_direction'] == 'Incoming' && can('delivery.receive'),
                                            files:
                                                letterRows(d['attachments'])));
                                    if (extra != null && mounted) {
                                      await mutate('record_delivery', extra);
                                    }
                                  },
                            child: const Text('ثبت دریافت یا ارسال')),
                      if (registered && can('registration.void'))
                        OutlinedButton(
                            onPressed: busy ? null : () => act('void_letter'),
                            child: const Text('ابطال با حفظ شماره و سوابق')),
                      if ((registered || d['letter_state'] == 'Voided') &&
                          can('correspondence.archive'))
                        OutlinedButton(
                            onPressed:
                                busy ? null : () => act('archive_letter'),
                            child: const Text('بایگانی')),
                      if (can('attachments.read'))
                        DirectiveSection(
                          title: 'پیوست‌های خصوصی',
                          child: Column(children: [
                            for (final file in letterRows(d['attachments']))
                              ListTile(
                                  title: Text('${file['file_name']}'),
                                  subtitle: Text('${file['file_size']} بایت'),
                                  trailing: can('attachments.download')
                                      ? IconButton(
                                          onPressed: busy ? null : () =>
                                              download(file['name'] as String),
                                          icon: const Icon(Icons.download))
                                      : null),
                            if (can('attachments.upload') &&
                                (draft &&
                                        can('draft.update') ||
                                    registered &&
                                        (can('delivery.send') ||
                                            can('delivery.receive'))))
                              TextButton(
                                  onPressed: busy || picking ? null : upload,
                                  child: Text(registered
                                      ? 'افزودن مدرک تحویل'
                                      : 'افزودن پیوست')),
                          ])),
                      if (can('correspondence.history.read')) ...[
                        TextButton(
                            onPressed: history,
                            child: const Text('سوابق نامه')),
                        if (historyError != null)
                          Text(failureMessage(historyError!)),
                        for (final event in events)
                          ListTile(
                              leading: const Icon(Icons.history),
                              title: Text('${event['text']}'),
                              subtitle: Text(
                                  '${event['actor']} · ${formatJalaliDateTimeIso('${event['at']}')}')),
                        if (next != null)
                          TextButton(
                              onPressed: () => history(more: true),
                              child: const Text('سوابق بیشتر')),
                      ],
                    ],
                  ])));
  }
}

class _LetterAction extends StatefulWidget {
  const _LetterAction(
      {required this.method,
      this.canSend = false,
      this.canReceive = false,
      this.files = const []});
  final String method;
  final bool canSend, canReceive;
  final List<Map<String, dynamic>> files;
  @override
  State<_LetterAction> createState() => _LetterActionState();
}

class _LetterActionState extends State<_LetterAction> {
  final note = TextEditingController(), channel = TextEditingController();
  late String kind = widget.canSend ? 'Sent' : 'Received';
  String? proof;
  @override
  void dispose() {
    note.dispose();
    channel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('تأیید اقدام'),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (widget.method == 'record_delivery') ...[
              DropdownButtonFormField<String>(
                  initialValue: kind,
                  isExpanded: true,
                  items: [
                    if (widget.canSend)
                      const DropdownMenuItem(
                          value: 'Sent', child: Text('ارسال')),
                    if (widget.canSend)
                      const DropdownMenuItem(
                          value: 'Failed', child: Text('عدم تحویل')),
                    if (widget.canReceive)
                      const DropdownMenuItem(
                          value: 'Received', child: Text('دریافت')),
                  ],
                  onChanged: (v) => setState(() => kind = v!)),
              TextField(
                  controller: channel,
                  decoration: const InputDecoration(
                      labelText: 'روش دریافت یا ارسال *')),
              DropdownButtonFormField<String>(
                  initialValue: proof,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'مدرک تحویل (اختیاری)'),
                  items: [
                    for (final file in widget.files)
                      DropdownMenuItem(
                          value: file['name'] as String,
                          child: Text('${file['file_name']}',
                              overflow: TextOverflow.ellipsis))
                  ],
                  onChanged: (v) => setState(() => proof = v)),
            ],
            if (widget.method == 'void_letter' ||
                widget.method == 'record_delivery')
              TextField(
                  controller: note,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'دلیل / توضیح')),
            if (widget.method == 'register_letter')
              const Text(
                  'شماره رسمی در سرور تخصیص می‌یابد؛ متن پس از ثبت قابل تغییر نیست.'),
            if (widget.method == 'archive_letter')
              const Text('نامه بدون حذف سوابق بایگانی می‌شود.'),
          ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('انصراف')),
            FilledButton(
                onPressed: () => Navigator.pop(context, <String, dynamic>{
                      if (widget.method == 'void_letter')
                        'reason': note.text.trim(),
                      if (widget.method == 'record_delivery') ...{
                        'kind': kind,
                        'method': channel.text.trim(),
                        'note': note.text.trim(),
                        'occurred_at': DateTime.now().toUtc().toIso8601String(),
                        'proof_file': proof,
                      },
                    }),
                child: const Text('ثبت')),
          ]);
}
