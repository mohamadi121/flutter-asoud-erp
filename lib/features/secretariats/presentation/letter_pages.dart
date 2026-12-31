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
      this.performance = false,
      super.key});
  final LetterRepository repository;
  final String title;
  final Map<String, dynamic> filters;
  final bool report, performance;
  @override
  State<LetterListPage> createState() => _LetterListPageState();
}

class _LetterListPageState extends State<LetterListPage> {
  List<Map<String, dynamic>> rows = [];
  Map<String, dynamic> capabilities = {}, summary = {};
  int? next;
  int total = 0, generation = 0;
  int pageStart = 0;
  Map<String, dynamic> appliedFilters = {};
  bool busy = true, revoked = false;
  String search = '';
  final searchController = TextEditingController();
  DateTime? from, to;
  String state = 'all', directionFilter = 'all', viewFilter = 'all';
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
          summary = {};
          generation++;
        });
      }
    });
    load();
  }

  @override
  void dispose() {
    scope?.cancel();
    searchController.dispose();
    super.dispose();
  }

  Future<void> load({bool more = false, int? offset}) async {
    if (revoked) return;
    if (from != null && to != null && from!.isAfter(to!)) {
      setState(() => error = 'تاریخ شروع باید قبل از تاریخ پایان باشد.');
      return;
    }
    final request = ++generation;
    final start = offset ?? (more ? next ?? 0 : 0);
    final filters = <String, dynamic>{
      ...widget.filters,
      'search': search,
      if (state != 'all') 'state': state,
      if (directionFilter != 'all') 'direction': directionFilter,
      if (viewFilter != 'all') 'view': viewFilter,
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
        summary = Map<String, dynamic>.from(result['summary'] as Map? ?? {});
      });
    } catch (e) {
      if (mounted && request == generation) {
        setState(() {
          error = e;
          rows = [];
          capabilities = {};
          summary = {};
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
                        controller: searchController,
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
                        title: const Text('فیلتر مکاتبات'),
                        children: [
                          if (widget.filters['direction'] == null)
                            DropdownButtonFormField<String>(
                              key: ValueKey(directionFilter),
                              initialValue: directionFilter,
                              decoration: const InputDecoration(labelText: 'جهت نامه'),
                              items: const [
                                DropdownMenuItem(value: 'all', child: Text('همه نامه‌ها')),
                                DropdownMenuItem(value: 'Incoming', child: Text('نامه وارده')),
                                DropdownMenuItem(value: 'Outgoing', child: Text('نامه صادره')),
                              ],
                              onChanged: busy ? null : (value) => setState(() => directionFilter = value!),
                            ),
                          if (widget.filters['view'] == null)
                            DropdownButtonFormField<String>(
                              key: ValueKey(viewFilter),
                              initialValue: viewFilter,
                              decoration: const InputDecoration(labelText: 'پیگیری'),
                              items: const [
                                DropdownMenuItem(value: 'all', child: Text('همه موارد')),
                                DropdownMenuItem(value: 'awaiting_response', child: Text('وارده در انتظار پاسخ')),
                                DropdownMenuItem(value: 'overdue_response', child: Text('مهلت پاسخ گذشته')),
                                DropdownMenuItem(value: 'pending_send', child: Text('در انتظار ارسال')),
                                DropdownMenuItem(value: 'delivery_followup', child: Text('پیگیری تحویل نامه')),
                                DropdownMenuItem(value: 'pending_receive', child: Text('در انتظار ثبت دریافت')),
                                DropdownMenuItem(value: 'delivery', child: Text('سوابق ارسال و دریافت')),
                              ],
                              onChanged: busy ? null : (value) => setState(() => viewFilter = value!),
                            ),
                          if (widget.filters['state'] == null)
                          DropdownButtonFormField<String>(
                              key: ValueKey(state),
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
                              label: 'از تاریخ ثبت / دریافت / ایجاد',
                              value: from,
                              firstDate: DateTime(1900),
                              lastDate: DateTime(2200),
                              onChanged: (v) => setState(() => from = v)),
                          DirectiveDateField(
                              label: 'تا تاریخ ثبت / دریافت / ایجاد',
                              value: to,
                              firstDate: DateTime(1900),
                              lastDate: DateTime(2200),
                              onChanged: (v) => setState(() => to = v)),
                          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            TextButton(
                              onPressed: busy ? null : () {
                                setState(() { state = directionFilter = viewFilter = 'all'; from = to = null; search = ''; searchController.clear(); });
                                load();
                              },
                              child: const Text('پاک‌کردن فیلترها')),
                            TextButton(
                                onPressed: busy ? null : load,
                                child: const Text('اعمال فیلتر')),
                          ]),
                        ]),
                    if (busy) const LinearProgressIndicator(),
                    if (widget.performance && summary.isNotEmpty)
                      DirectiveSection(
                        title: 'خلاصه عملکرد در بازه انتخابی',
                        child: Column(children: [
                          for (final entry in const {
                            'incoming': 'نامه وارده',
                            'outgoing': 'نامه صادره',
                            'pending_registration': 'در انتظار ثبت قطعی',
                            'pending_referral': 'در انتظار ارجاع',
                            'pending_action': 'در گردش کار',
                            'pending_send': 'در انتظار ارسال',
                            'delivery_followup': 'پیگیری تحویل نامه',
                            'pending_receive': 'در انتظار دریافت',
                            'awaiting_response': 'در انتظار پاسخ',
                            'overdue_response': 'مهلت پاسخ گذشته',
                            'failed_delivery': 'عدم تحویل',
                            'archived': 'بایگانی',
                            'voided': 'باطل‌شده',
                          }.entries)
                            ListTile(dense: true, title: Text(entry.value),
                                trailing: Text(toPersianDigits('${summary[entry.key] ?? '—'}'))),
                        ]),
                      ),
                    if (widget.report && rows.isNotEmpty &&
                        capabilities['correspondence.export'] == true)
                      OutlinedButton(
                          onPressed: busy ? null : export,
                          child: const Text('خروجی CSV همین صفحه')),
                    if (error != null) Text(error is String ? error as String : failureMessage(error!)),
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
                                        if (mounted && !revoked && result != null) {
                                          await open(result['id'] as String);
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
                                  '${row['official_number'] ?? 'بدون شماره رسمی'} · ${letterLabel(row['state'])}'
                                  '${row['state'] == 'Archived' && (row['voided'] == true || row['voided'] == 1) ? ' · باطل‌شده' : ''}\n'
                                  '${row['sender'] ?? 'اطلاعات ثبتی'} · ${letterDeliveryLabel(row['delivery_status'], row['direction'])}'
                                  '${row['due_date'] != null ? ' · مهلت: ${formatJalaliDateTimeIso('${row['due_date']}')}' : ''}'),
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
      {required this.repository, required this.name, super.key});
  final LetterRepository repository;
  final String name;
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
          await widget.repository.call('get_letter', {'name': widget.name});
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

  bool historyBusy = false;
  Future<void> history({bool more = false}) async {
    if (historyBusy || revoked || (more && next == null)) return;
    setState(() => historyBusy = true);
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
      if (mounted && !revoked) setState(() => historyError = e);
    } finally {
      if (mounted) setState(() => historyBusy = false);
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
        if (value['discarded'] == true) {
          Navigator.of(context).pop();
        } else if (events.isNotEmpty && can('correspondence.history.read')) {
          await history();
        }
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
        'name': widget.name,
      });
      if (choice != null && mounted) {
        if (!mounted || revoked) return;
        Map<String, dynamic>? extra = const {};
        if (detail?['can_retry_workflow'] == true) {
          extra = await showDialog<Map<String, dynamic>>(
              context: context, builder: (_) => const _LetterAction(method: 'retry_workflow'));
        }
        if (extra != null && mounted && !revoked) {
          await mutate(method, {'workflow_name': choice['id'], ...extra});
        }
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
        'content_base64': base64Encode(await file.readAsBytes())
      });
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> download(String id) async {
    if (busy || revoked) return;
    setState(() => busy = true);
    try {
      final value = await widget.repository
          .call('download_attachment', {'name': widget.name, 'attachment': id});
      if (!mounted || revoked) return;
      await FilePicker.platform.saveFile(
          fileName: value['filename'] as String,
          bytes: base64Decode(value['content_base64'] as String));
    } catch (e) {
      if (mounted && !revoked) setState(() => error = e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final registered = d?['letter_state'] == 'Registered';
    final kinds = (d?['delivery_kinds'] as List? ?? const []).whereType<String>().toList();
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            backgroundColor: AsoudColors.background,
            appBar: const AsoudHeader(title: 'جزئیات نامه'),
            body: revoked
                ? const Center(child: Text('دسترسی تغییر کرده است.'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    if (error != null) Text(failureMessage(error!)),
                    if (d == null && error == null) const LinearProgressIndicator(),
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
                                if (d['voided'] == true)
                                  Text('باطل‌شده · ${d['void_reason'] ?? '—'}'),
                                Text('نوع: ${letterLabel(d['letter_direction'])}'),
                                Text('دبیرخانه: ${d['secretariat_title'] ?? '—'}'),
                                Text('دفتر ثبت: ${d['letter_register_title'] ?? '—'}'),
                                if (d['letter_unit_title'] != null)
                                  Text('واحد: ${d['letter_unit_title']}'),
                                Text('فرستنده: ${d['sender'] ?? '—'}'),
                                if (d['registered_on'] != null)
                                  Text('ثبت قطعی: ${formatJalaliDateTimeIso('${d['registered_on']}')}'),
                                if (d['received_on'] != null)
                                  Text('دریافت اولیه: ${formatJalaliDateTimeIso('${d['received_on']}')}'),
                                if (d['reference_date'] != null)
                                  Text('تاریخ مرجع: ${formatJalaliDateTimeIso('${d['reference_date']}')}'),
                                if (d['due_date'] != null)
                                  Text('مهلت پاسخ: ${formatJalaliDateTimeIso('${d['due_date']}')}'),
                                if (d['delivered_on'] != null)
                                  Text('آخرین رویداد تحویل: ${formatJalaliDateTimeIso('${d['delivered_on']}')}'),
                                SelectableText('${d['content_text'] ?? ''}'),
                                Text('طرف مکاتبه: ${d['party_title'] ?? '—'}'),
                                Text(
                                    'شماره مرجع: ${d['reference_number'] ?? '—'}'),
                                Text(
                                    'تحویل: ${letterDeliveryLabel(d['delivery_status'], d['letter_direction'])}'),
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
                      if (d['reply_to'] is String && (d['reply_to'] as String).isNotEmpty)
                        OutlinedButton(
                          onPressed: busy ? null : () async {
                            await Navigator.of(context).push(MaterialPageRoute<void>(
                              builder: (_) => LetterDetailPage(repository: widget.repository, name: d['reply_to'] as String)));
                            if (mounted && !revoked) await load();
                          },
                          child: const Text('مشاهده نامه مرجع')),
                      if (d['letter_direction'] == 'Incoming' &&
                          d['can_reply'] == true)
                        OutlinedButton(
                            onPressed: busy
                                ? null
                                : () async {
                                    final result = await Navigator.of(context).push(
                                        MaterialPageRoute<Map<String, dynamic>>(
                                            builder: (_) => LetterEditor(
                                                repository: widget.repository,
                                                direction: 'Outgoing',
                                                canMarkConfidential: can('correspondence.confidential.read'),
                                                secretariat:
                                                    d['secretariat'] as String?,
                                                replyTo: widget.name,
                                                confidentialReply: d['confidential'] == true)));
                                    if (mounted && !revoked && result?['id'] is String) {
                                      await Navigator.of(context).push(MaterialPageRoute<void>(
                                        builder: (_) => LetterDetailPage(repository: widget.repository, name: result!['id'] as String)));
                                    }
                                    if (mounted && !revoked) await load();
                                  },
                            child: const Text('تنظیم پاسخ صادره مرتبط')),
                      if (d['can_edit'] == true)
                        OutlinedButton(
                            onPressed: busy
                                ? null
                                : () async {
                                    final result = await Navigator.of(context)
                                        .push<Map<String, dynamic>>(
                                            MaterialPageRoute(
                                                builder: (_) => LetterEditor(
                                                    repository:
                                                        widget.repository,
                                                    direction:
                                                        d['letter_direction']
                                                            as String,
                                                    canMarkConfidential: can('correspondence.confidential.read'),
                                                    confidentialReply: d['confidential_reply'] == true,
                                                    draft: d)));
                                    if (mounted && !revoked && result != null) {
                                      setState(() => detail = result);
                                    }
                                  },
                            child: const Text('ویرایش پیش‌نویس')),
                      if (d['can_register'] == true)
                        FilledButton(
                            onPressed:
                                busy ? null : () => act('register_letter'),
                            child: const Text('ثبت قطعی و تخصیص شماره')),
                      if (d['can_route'] == true)
                        OutlinedButton(
                            onPressed: busy ? null : () => act('submit_letter'),
                            child: Text(d['can_retry_workflow'] == true ? 'ارجاع مجدد به گردش کار' : 'ارجاع به گردش کار')),
                      if (d['can_discard'] == true)
                        OutlinedButton(
                          onPressed: busy ? null : () => act('discard_letter'),
                          child: const Text('کنارگذاری پیش‌نویس')),
                      if (d['can_stop_workflow'] == true)
                        OutlinedButton(
                          onPressed: busy ? null : () => act('stop_blocked_workflow'),
                          child: const Text('توقف گردش کار بلاتکلیف')),
                      if (registered && kinds.isNotEmpty)
                        OutlinedButton(
                            onPressed: busy
                                ? null
                                : () async {
                                    final extra = await showDialog<
                                            Map<String, dynamic>>(
                                        context: context,
                                        builder: (_) => _LetterAction(
                                            method: 'record_delivery',
                                            kinds: kinds,
                                            files: letterRows(d['attachments'])
                                                .where((file) => file['delivery_proof'] == true).toList()));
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
                                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                    if (can('attachments.download'))
                                      IconButton(
                                        tooltip: 'دریافت پیوست',
                                        onPressed: busy ? null : () => download(file['name'] as String),
                                        icon: const Icon(Icons.download)),
                                    if (file['can_remove'] == true)
                                      IconButton(
                                        tooltip: 'حذف پیوست پیش‌نویس',
                                        onPressed: busy ? null : () async {
                                          final confirmed = await showDialog<bool>(
                                            context: context, builder: (_) => AlertDialog(
                                              title: const Text('حذف پیوست؟'),
                                              content: Text('${file['file_name']}'),
                                              actions: [
                                                TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
                                                FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
                                              ],
                                            ));
                                          if (confirmed == true && mounted && !revoked) {
                                            await mutate('remove_attachment', {'attachment': file['name']});
                                          }
                                        },
                                        icon: const Icon(Icons.delete_outline)),
                                  ])),
                            if (d['can_upload'] == true || d['can_upload_proof'] == true)
                              TextButton(
                                  onPressed: busy || picking ? null : upload,
                                  child: Text(registered
                                      ? 'افزودن مدرک تحویل'
                                      : 'افزودن پیوست')),
                          ])),
                      if (can('correspondence.history.read')) ...[
                        TextButton(
                            onPressed: historyBusy || busy ? null : history,
                            child: const Text('سوابق نامه')),
                        if (historyBusy) const LinearProgressIndicator(),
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
                              onPressed: historyBusy || busy ? null : () => history(more: true),
                              child: const Text('سوابق بیشتر')),
                      ],
                    ],
                  ])));
  }
}

class _LetterAction extends StatefulWidget {
  const _LetterAction(
      {required this.method,
      this.kinds = const [],
      this.files = const []});
  final String method;
  final List<String> kinds;
  final List<Map<String, dynamic>> files;
  @override
  State<_LetterAction> createState() => _LetterActionState();
}

class _LetterActionState extends State<_LetterAction> {
  final note = TextEditingController(), channel = TextEditingController();
  late String kind = widget.kinds.isEmpty ? '' : widget.kinds.first;
  String? proof;
  DateTime occurredAt = DateTime.now();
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
                    for (final value in widget.kinds)
                      DropdownMenuItem(value: value, child: Text(letterLabel(value))),
                  ],
                  onChanged: (v) => setState(() => kind = v!)),
              DirectiveDateField(
                  label: 'تاریخ واقعی دریافت / ارسال',
                  value: occurredAt,
                  firstDate: DateTime(1900),
                  lastDate: DateTime.now(),
                  onChanged: (v) => setState(() => occurredAt = DateTime(
                      v.year, v.month, v.day, occurredAt.hour, occurredAt.minute))),
              TextButton(
                onPressed: () async {
                  final value = await showTimePicker(context: context,
                      initialTime: TimeOfDay.fromDateTime(occurredAt));
                  if (mounted && value != null) setState(() => occurredAt = DateTime(
                    occurredAt.year, occurredAt.month, occurredAt.day, value.hour, value.minute));
                },
                child: Text('ساعت: ${TimeOfDay.fromDateTime(occurredAt).format(context)}')),
              if (occurredAt.isAfter(DateTime.now()))
                const Text('زمان تحویل نمی‌تواند در آینده باشد.'),
              TextField(
                  controller: channel,
                  onChanged: (_) => setState(() {}),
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
            if (const {'void_letter', 'record_delivery', 'stop_blocked_workflow', 'retry_workflow'}.contains(widget.method))
              TextField(
                  controller: note,
                  onChanged: (_) => setState(() {}),
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'دلیل / توضیح')),
            if (widget.method == 'register_letter')
              const Text(
                  'شماره رسمی در سرور تخصیص می‌یابد؛ متن پس از ثبت قابل تغییر نیست.'),
            if (widget.method == 'archive_letter')
              const Text('نامه بدون حذف سوابق بایگانی می‌شود.'),
            if (widget.method == 'discard_letter')
              const Text('پیش‌نویس از فهرست عملیاتی حذف می‌شود و سابقه آن محفوظ می‌ماند.'),
            if (widget.method == 'stop_blocked_workflow')
              const Text('فقط گردش کار انسانی بلاتکلیف متوقف می‌شود؛ سوابق حفظ خواهند شد.'),
          ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('انصراف')),
            FilledButton(
                onPressed: (const {'void_letter', 'stop_blocked_workflow', 'retry_workflow'}.contains(widget.method) && note.text.trim().isEmpty) ||
                    (widget.method == 'record_delivery' && (occurredAt.isAfter(DateTime.now()) || channel.text.trim().isEmpty || (kind == 'Failed' && note.text.trim().isEmpty)))
                    ? null : () => Navigator.pop(context, <String, dynamic>{
                      if (const {'void_letter', 'stop_blocked_workflow', 'retry_workflow'}.contains(widget.method))
                        'reason': note.text.trim(),
                      if (widget.method == 'record_delivery') ...{
                        'kind': kind,
                        'method': channel.text.trim(),
                        'note': note.text.trim(),
                        'occurred_at': occurredAt.toUtc().toIso8601String(),
                        'proof_file': proof,
                      },
                    }),
                child: const Text('ثبت')),
          ]);
}
