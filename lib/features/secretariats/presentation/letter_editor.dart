import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../directives/presentation/widgets/directive_scope_guard.dart';
import '../../directives/presentation/widgets/directive_widgets.dart';
import '../data/letter_repository.dart';
import 'letter_options.dart';

class LetterEditor extends StatefulWidget {
  const LetterEditor(
      {required this.repository,
      required this.direction,
      this.draft,
      this.secretariat,
      this.replyTo,
      this.canMarkConfidential = false,
      this.confidentialReply = false,
      super.key});
  final LetterRepository repository;
  final String direction;
  final String? secretariat;
  final String? replyTo;
  final bool canMarkConfidential, confidentialReply;
  final Map<String, dynamic>? draft;
  @override
  State<LetterEditor> createState() => _LetterEditorState();
}

class _LetterEditorState extends State<LetterEditor> {
  late final subject =
      TextEditingController(text: widget.draft?['subject'] as String?);
  late final content =
      TextEditingController(text: widget.draft?['content'] as String?);
  late final reference =
      TextEditingController(text: widget.draft?['reference_number'] as String?);
  late String? secretariat =
      widget.draft?['secretariat'] as String? ?? widget.secretariat;
  late String? register = widget.draft?['letter_register'] as String?;
  late String? unit = widget.draft?['letter_unit'] as String?;
  late String partyType = widget.draft?['party_type'] as String? ?? 'Contact';
  late String? party = widget.draft?['party_name'] as String?;
  late String priority = widget.draft?['priority'] as String? ?? 'Medium';
  late bool confidential = widget.confidentialReply || widget.draft?['confidential'] == true;
  late DateTime? referenceDate =
      DateTime.tryParse('${widget.draft?['reference_date'] ?? ''}');
  late DateTime? due = DateTime.tryParse('${widget.draft?['due_date'] ?? ''}');
  late DateTime received =
      DateTime.tryParse('${widget.draft?['received_on'] ?? ''}')?.toLocal() ??
          DateTime.now();
  late List<Map<String, dynamic>> recipients =
      letterRows(widget.draft?['recipients']);
  StreamSubscription<bool>? scope;
  bool busy = false, revoked = false, leaving = false, saved = false;
  Object? error;
  String? fingerprint, requestKey;
  late final Map<String, String?> labels = {
    'secretariats': widget.draft?['secretariat_title'] as String?,
    'registers': widget.draft?['letter_register_title'] as String?,
    'departments': widget.draft?['letter_unit_title'] as String?,
    'parties': widget.draft?['party_title'] as String?,
  };
  @override
  void initState() {
    super.initState();
    scope = widget.repository.accessChanges.listen((_) {
      if (mounted) {
        setState(() {
          revoked = true;
          subject.clear();
          content.clear();
          recipients = [];
        });
      }
    });
  }

  @override
  void dispose() {
    scope?.cancel();
    subject.dispose();
    content.dispose();
    reference.dispose();
    super.dispose();
  }

  Future<void> choose(String kind) async {
    final selected =
        await pickLetterOption(context, widget.repository, 'انتخاب', {
      'kind': kind,
      'direction': widget.direction,
      'secretariat': secretariat,
      'party_type': partyType,
    });
    if (!mounted || selected == null || revoked) return;
    setState(() {
      final id = selected['id'] as String;
      labels[kind] = selected['title'] as String?;
      switch (kind) {
        case 'secretariats':
          secretariat = id;
          register = null;
          unit = null;
          labels['registers'] = null;
          labels['departments'] = null;
        case 'registers':
          register = id;
        case 'departments':
          unit = id;
        case 'parties':
          party = id;
        case 'people':
          if (!recipients.any((r) => r['user'] == id)) {
            recipients
                .add({'user': id, 'title': selected['title'], 'kind': 'To'});
          }
      }
    });
  }

  String? date(DateTime? value) => value?.toIso8601String().split('T').first;
  Future<void> save() async {
    if (busy || revoked) return;
    final validation = subject.text.trim().length < 3 || subject.text.trim().length > 140
        ? 'موضوع نامه باید بین ۳ تا ۱۴۰ نویسه باشد.'
        : content.text.trim().isEmpty || content.text.length > 100000
        ? 'متن نامه را تکمیل کنید (حداکثر ۱۰۰٬۰۰۰ نویسه).'
        : secretariat == null || register == null
        ? 'دبیرخانه و دفتر ثبت را انتخاب کنید.'
        : party == null ? 'طرف مکاتبه را انتخاب کنید.'
        : !recipients.any((r) => r['kind'] == 'To') || recipients.length > 100
        ? 'حداقل یک گیرنده اصلی و حداکثر ۱۰۰ گیرنده انتخاب کنید.'
        : widget.direction == 'Incoming' && received.isAfter(DateTime.now())
        ? 'زمان دریافت نمی‌تواند در آینده باشد.'
        : null;
    if (validation != null) {
      setState(() => error = validation);
      return;
    }
    final receivedOn = received.toUtc().toIso8601String();
    final payload = {
      if (widget.draft != null) 'id': widget.draft!['id'],
      if (widget.draft != null) 'revision': widget.draft!['revision'],
      'direction': widget.direction,
      'subject': subject.text.trim(),
      'content': content.text.trim(),
      'reply_to': widget.replyTo ?? widget.draft?['reply_to'],
      'secretariat': secretariat,
      'register': register,
      'unit': unit,
      'party_type': partyType,
      'party_name': party,
      'priority': priority,
      'confidential': confidential,
      'reference_number': reference.text.trim(),
      'reference_date': date(referenceDate),
      'due_date': date(due),
      'received_on': widget.direction == 'Incoming' ? receivedOn : null,
      'recipients': [
        for (final row in recipients) {'user': row['user'], 'kind': row['kind']}
      ],
    };
    final encoded = jsonEncode(payload);
    if (fingerprint != encoded) {
      fingerprint = encoded;
      requestKey = directiveRequestKey();
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.repository
          .call('save_letter', {'payload': payload, 'request_key': requestKey});
      if (!mounted || revoked) return;
      setState(() {
        saved = true;
        leaving = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context, result);
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e;
          revoked = failureIsForbidden(e);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget picker(String kind, String title, String? value) => OutlinedButton(
      onPressed: () => choose(kind),
      child: Text(
          value == null ? title : '$title: ${labels[kind] ?? 'انتخاب‌شده'}'));
  @override
  Widget build(BuildContext context) => PopScope(
      canPop: leaving || revoked,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final leave = await confirmDirectiveExit(context, !saved);
        if (!mounted || !leave) return;
        setState(() => leaving = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.pop(context);
        });
      },
      child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: AsoudColors.background,
            appBar: AsoudHeader(
                title: 'پیش‌نویس نامه ${letterLabel(widget.direction)}'),
            body: revoked
                ? const Center(
                    child: Text('دسترسی تغییر کرده؛ صفحه را دوباره باز کنید.'))
                : AbsorbPointer(
                    absorbing: busy,
                    child:
                        ListView(padding: const EdgeInsets.all(16), children: [
                      if (error != null) Text(error is String ? error as String : failureMessage(error!)),
                      DirectiveSection(
                          title: 'اطلاعات نامه',
                          child: Column(children: [
                            TextField(
                                controller: subject,
                                maxLength: 140,
                                decoration: const InputDecoration(
                                    labelText: 'موضوع *')),
                            TextField(
                                controller: content,
                                minLines: 4,
                                maxLines: 10,
                                decoration:
                                    const InputDecoration(labelText: 'متن *')),
                            picker('secretariats', 'دبیرخانه', secretariat),
                            picker('registers', 'دفتر ثبت', register),
                            picker('departments', 'واحد مسئول', unit),
                            DropdownButtonFormField<String>(
                                initialValue: partyType,
                                isExpanded: true,
                                items: const [
                                  DropdownMenuItem(
                                      value: 'Contact', child: Text('مخاطب')),
                                  DropdownMenuItem(
                                      value: 'Customer', child: Text('مشتری')),
                                  DropdownMenuItem(
                                      value: 'Supplier',
                                      child: Text('تأمین‌کننده'))
                                ],
                                onChanged: (v) => setState(() {
                                      partyType = v!;
                                      party = null;
                                      labels['parties'] = null;
                                    })),
                            picker(
                                'parties',
                                widget.direction == 'Incoming'
                                    ? 'فرستنده'
                                    : 'گیرنده بیرونی',
                                party),
                            TextField(
                                controller: reference,
                                decoration: const InputDecoration(
                                    labelText: 'شماره مرجع')),
                            DirectiveDateField(
                                label: 'تاریخ مرجع',
                                value: referenceDate,
                                firstDate: DateTime(1900),
                                lastDate: DateTime(2200),
                                onChanged: (v) =>
                                    setState(() => referenceDate = v)),
                            DirectiveDateField(
                                label: 'مهلت پاسخ',
                                value: due,
                                firstDate: DateTime(1900),
                                lastDate: DateTime(2200),
                                onChanged: (v) => setState(() => due = v)),
                            if (widget.direction == 'Incoming') ...[
                              DirectiveDateField(
                                  label: 'تاریخ دریافت',
                                  value: received,
                                  firstDate: DateTime(1900),
                                  lastDate: DateTime.now(),
                                  onChanged: (v) {
                                    setState(() => received = DateTime(
                                        v.year,
                                        v.month,
                                        v.day,
                                        received.hour,
                                        received.minute));
                                  }),
                              TextButton(
                                  onPressed: () async {
                                    final value = await showTimePicker(
                                        context: context,
                                        initialTime:
                                            TimeOfDay.fromDateTime(received));
                                    if (mounted && value != null) {
                                      setState(() => received = DateTime(
                                          received.year,
                                          received.month,
                                          received.day,
                                          value.hour,
                                          value.minute));
                                    }
                                  },
                                  child: Text(
                                      'ساعت دریافت: ${TimeOfDay.fromDateTime(received).format(context)}')),
                            ],
                            DropdownButtonFormField<String>(
                                initialValue: priority,
                                isExpanded: true,
                                items: [
                                  for (final item in const {
                                    'Low': 'کم',
                                    'Medium': 'عادی',
                                    'High': 'مهم',
                                    'Urgent': 'فوری'
                                  }.entries)
                                    DropdownMenuItem(
                                        value: item.key,
                                        child: Text(item.value))
                                ],
                                onChanged: (v) =>
                                    setState(() => priority = v!)),
                            if (widget.canMarkConfidential)
                              SwitchListTile(
                                title: const Text('محرمانه'),
                                value: confidential,
                                onChanged: widget.confidentialReply ? null : (v) =>
                                    setState(() => confidential = v)),
                          ])),
                      DirectiveSection(
                          title: 'گیرندگان و رونوشت',
                          child: Column(children: [
                            for (final row in recipients)
                              ListTile(
                                  title: Text('${row['title'] ?? 'گیرنده'}'),
                                  subtitle: Text(row['kind'] == 'CC'
                                      ? 'رونوشت'
                                      : 'گیرنده اصلی'),
                                  onTap: () => setState(() => row['kind'] =
                                      row['kind'] == 'To' ? 'CC' : 'To'),
                                  trailing: IconButton(
                                      icon: const Icon(Icons.close),
                                      onPressed: () => setState(
                                          () => recipients.remove(row)))),
                            picker(
                                'people',
                                'افزودن گیرنده؛ برای تغییر نوع روی نام بزنید',
                                null),
                          ])),
                      const Text(
                          'ذخیره پیش‌نویس شماره رسمی مصرف نمی‌کند. پس از ذخیره می‌توانید پیوست اضافه کنید.'),
                      if (busy) const LinearProgressIndicator(),
                      FilledButton(
                          onPressed: save, child: const Text('ذخیره پیش‌نویس')),
                    ])),
          )));
}
