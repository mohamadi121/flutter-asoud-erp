import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:file_selector/file_selector.dart';

import 'package:flutter/material.dart';

import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/utils/identity_request_id.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../data/correspondence_repository.dart';

Future<void> openCorrespondenceDetail(BuildContext context,
    CorrespondenceRepository repository, String name) async {
  await repository.call('mark_correspondence_read', {'name': name});
  final detail = await repository.call('get_correspondence', {'name': name});
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
      context: context, isScrollControlled: true,
      builder: (_) => _CorrespondenceDetail(repository: repository, detail: detail));
}

class CorrespondencePage extends StatefulWidget {
  const CorrespondencePage(
      {required this.repository, this.initialBox = 'inbox', super.key});
  final CorrespondenceRepository repository;
  final String initialBox;
  @override
  State<CorrespondencePage> createState() => _CorrespondencePageState();
}

class _CorrespondencePageState extends State<CorrespondencePage> {
  final _search = TextEditingController();
  StreamSubscription<bool>? _session;
  Map<String, dynamic>? _data;
  String? _error;
  late String _box = widget.initialBox;
  bool _busy = false;
  int _start = 0, _generation = 0;
  static const _boxes = {
    'inbox': 'دریافتی‌ها',
    'sent': 'ارسالی‌ها',
    'drafts': 'پیش‌نویس‌ها',
    'archive': 'بایگانی'
  };

  @override
  void initState() {
    super.initState();
    _connect();
    _load();
  }

  void _connect() {
    _session = widget.repository.accessChanges.listen((_) {
      if (!mounted) return;
      ++_generation;
      setState(() {
        _data = null;
        _busy = false;
        _error = 'نشست تغییر کرده است؛ اطلاعات را دوباره دریافت کنید.';
      });
    });
  }

  @override
  void didUpdateWidget(covariant CorrespondencePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repository != oldWidget.repository) {
      _session?.cancel();
      _connect();
      _start = 0;
      _load();
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
      _data = null;
    });
    try {
      final result = await widget.repository.call('list_correspondence',
          {'box': _box, 'search': _search.text.trim(), 'start': _start});
      if (mounted && generation == _generation) setState(() => _data = result);
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = failureMessage(error));
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  Future<void> _open(Map row) async {
    try {
      await openCorrespondenceDetail(context, widget.repository, row['id'] as String);
      if (mounted) await _load();
    } catch (error) {
      if (mounted) {
        setState(() {
          _data = null;
          _error = failureMessage(error);
        });
      }
    }
  }

  Future<void> _compose() async {
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _CorrespondenceEditor(
            repository: widget.repository, canSend: _data?['can_send'] == true));
    if (mounted) await _load();
  }

  @override
  void dispose() {
    _session?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const AsoudHeader(
            title: 'مکاتبات داخلی', subtitle: 'دریافتی، ارسالی و اقدام‌ها'),
        floatingActionButton: _data?['can_create'] == true && !_busy
            ? FloatingActionButton.extended(
                onPressed: _compose,
                icon: const Icon(Icons.edit),
                label: const Text('مکاتبه جدید'))
            : null,
        body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
            children: [
              DropdownButtonFormField<String>(
                  initialValue: _box,
                  items: [
                    for (final entry in _boxes.entries)
                      DropdownMenuItem(
                          value: entry.key, child: Text(entry.value))
                  ],
                  onChanged: _busy
                      ? null
                      : (value) {
                          if (value != null) {
                            _box = value;
                            _start = 0;
                            _load();
                          }
                        }),
              TextField(
                  controller: _search,
                  decoration: InputDecoration(
                      labelText: 'جست‌وجوی موضوع',
                      suffixIcon: IconButton(
                          onPressed: _busy
                              ? null
                              : () {
                                  _start = 0;
                                  _load();
                                },
                          icon: const Icon(Icons.search))),
                  onSubmitted: (_) {
                    if (!_busy) {
                      _start = 0;
                      _load();
                    }
                  }),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) ...[
                Text(_error!),
                TextButton(onPressed: _load, child: const Text('تلاش دوباره'))
              ],
              if (_data case final data?) ...[
                Text('تعداد: ${toPersianDigits('${data['total']}')}'),
                if ((data['items'] as List).isEmpty)
                  const Text('مکاتبه‌ای برای نمایش وجود ندارد'),
                for (final row in (data['items'] as List).whereType<Map>())
                  Card(
                      child: ListTile(
                          leading: Icon(row['confidential'] == 1
                              ? Icons.lock_outline
                              : Icons.mail_outline),
                          title: Text('${row['subject']}',
                              style: TextStyle(
                                  fontWeight: row['unread'] == 1
                                      ? FontWeight.bold
                                      : FontWeight.normal)),
                          subtitle: Text('${row['sender']}'),
                          onTap: () => _open(row))),
                Row(children: [
                  TextButton(
                      onPressed: _start == 0
                          ? null
                          : () {
                              _start = (_start - 30).clamp(0, _start);
                              _load();
                            },
                      child: const Text('قبلی')),
                  TextButton(
                      onPressed: data['next_start'] == null
                          ? null
                          : () {
                              _start = data['next_start'] as int;
                              _load();
                            },
                      child: const Text('بعدی')),
                ]),
              ],
            ]),
      );
}

class _CorrespondenceDetail extends StatefulWidget {
  const _CorrespondenceDetail({required this.repository, required this.detail});
  final CorrespondenceRepository repository;
  final Map<String, dynamic> detail;
  @override
  State<_CorrespondenceDetail> createState() => _CorrespondenceDetailState();
}

class _CorrespondenceDetailState extends State<_CorrespondenceDetail> {
  StreamSubscription<bool>? _session;
  bool _busy = false, _revoked = false;
  String? _error;
  final _reply = TextEditingController();
  List<Map> _history = [];
  int? _nextHistory;
  String? _replyKey, _replyText, _fileKey, _fileFingerprint;
  late Map<String, dynamic> _data = widget.detail;

  Future<void> _fileChange(String method, Map<String, dynamic> data) async {
    if (_revoked) return;
    final fingerprint = jsonEncode([method, _data['revision'], data]);
    if (_fileFingerprint != fingerprint) {
      _fileFingerprint = fingerprint;
      _fileKey = newIdentityRequestId();
    }
    final result = await widget.repository.call(method, {
      'name': _data['id'], 'revision': _data['revision'], ...data, 'request_key': _fileKey,
    });
    if (mounted && !_revoked) setState(() {
      _data = result;
      _fileFingerprint = null;
      _error = null;
    });
  }

  Future<void> _attachmentAction(String action, [Map? file]) async {
    if (_busy || _revoked) return;
    setState(() => _busy = true);
    try {
      if (action == 'upload_attachment') {
        final selected = await openFile();
        if (selected == null || !mounted || _revoked) return;
        if (await selected.length() > 10 * 1024 * 1024) {
          throw StateError('حجم فایل بیش از ده مگابایت است.');
        }
        await _fileChange(action, {'filename': selected.name,
          'content_base64': base64Encode(await selected.readAsBytes())});
      } else if (action == 'remove_attachment') {
        final confirm = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
          title: const Text('حذف پیوست پیش‌نویس؟'),
          content: Text('${file?['file_name']}'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حذف')),
          ],
        ));
        if (confirm == true && mounted && !_revoked) {
          await _fileChange(action, {'attachment': file?['name']});
        }
      } else if (action == 'download_attachment') {
        final result = await widget.repository.call(action, {'name': _data['id'], 'attachment': file?['name']});
        if (!mounted || _revoked) return;
        await FilePicker.platform.saveFile(fileName: result['filename'] as String,
            bytes: base64Decode(result['content_base64'] as String));
      }
    } catch (error) {
      if (mounted) setState(() { _error = failureMessage(error); _revoked = failureIsForbidden(error); });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadHistory({bool more = false}) async {
    if (_busy || _revoked) return;
    setState(() => _busy = true);
    try {
      final result = await widget.repository.call('get_history', {
        'name': _data['id'], 'start': more ? _nextHistory : 0,
      });
      if (mounted && !_revoked) {
        setState(() {
          _history = [...(more ? _history : <Map>[]), ...(result['items'] as List).cast<Map>()];
          _nextHistory = result['next_start'] as int?;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() { _error = failureMessage(error); _revoked = failureIsForbidden(error); });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendReply() async {
    if (_busy || _revoked || _reply.text.trim().isEmpty) return;
    final text = _reply.text.trim();
    if (_replyText != text) { _replyText = text; _replyKey = newIdentityRequestId(); }
    setState(() => _busy = true);
    try {
      await widget.repository.call('reply_correspondence', {
        'name': _data['id'], 'text': text, 'request_key': _replyKey,
      });
      if (mounted && !_revoked) {
        _reply.clear();
        _replyText = null;
        setState(() => _error = null);
      }
    } catch (error) {
      if (mounted) setState(() { _error = failureMessage(error); _revoked = failureIsForbidden(error); });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && !_revoked && _reply.text.isEmpty) await _loadHistory();
  }
  @override
  void initState() {
    super.initState();
    _session = widget.repository.accessChanges.listen((_) {
      if (mounted) setState(() => _revoked = true);
    });
  }

  @override
  void dispose() {
    _session?.cancel();
    _reply.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_revoked) {
      return const SafeArea(
          child: Text('نشست تغییر کرده است؛ صفحه را دوباره باز کنید.'));
    }
    final data = _data;
    return SafeArea(
        child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${data['subject']}',
                      style: Theme.of(context).textTheme.titleLarge),
                  Text('${data['sender']}'),
                  // Text renders server content inertly; no HTML scripts, remote images or links execute.
                  SelectableText('${data['content_text'] ?? data['content']}'),
                  for (final row
                      in (data['recipients'] as List).whereType<Map>())
                    ListTile(
                        title: Text('${row['title']}'),
                        subtitle:
                            Text(row['kind'] == 'CC' ? 'رونوشت' : 'گیرنده'),
                        trailing: Text(row['read_at'] == null
                            ? 'خوانده‌نشده'
                            : 'خوانده‌شده')),
                  if ((data['attachments'] as List? ?? const []).isNotEmpty || data['can_upload'] == true) ...[
                    const AsoudSectionTitle(title: 'پیوست‌های خصوصی'),
                    for (final file in (data['attachments'] as List? ?? const []).whereType<Map>())
                      ListTile(title: Text('${file['file_name']}'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(tooltip: 'دریافت', icon: const Icon(Icons.download),
                            onPressed: _busy ? null : () => _attachmentAction('download_attachment', file)),
                          if (file['can_remove'] == true)
                            IconButton(tooltip: 'حذف', icon: const Icon(Icons.delete_outline),
                              onPressed: _busy ? null : () => _attachmentAction('remove_attachment', file)),
                        ])),
                    if (data['can_upload'] == true)
                      TextButton.icon(icon: const Icon(Icons.attach_file), label: const Text('افزودن پیوست پیش‌نویس'),
                        onPressed: _busy ? null : () => _attachmentAction('upload_attachment')),
                  ],
                  if (_error != null) Text(_error!),
                  if (data['can_reply'] == true) ...[
                    TextField(controller: _reply, enabled: !_busy, maxLength: 10000,
                      minLines: 2, maxLines: 5, decoration: const InputDecoration(labelText: 'پاسخ به مکاتبه')),
                    TextButton(onPressed: _busy ? null : _sendReply, child: const Text('ثبت پاسخ')),
                  ],
                  TextButton(onPressed: _busy ? null : _loadHistory, child: const Text('سوابق مکاتبه')),
                  for (final event in _history) ListTile(title: Text('${event['text']}'),
                    subtitle: Text('${event['actor']} · ${formatJalaliDateTimeIso('${event['at']}')}')),
                  if (_nextHistory != null) TextButton(onPressed: _busy ? null : () => _loadHistory(more: true), child: const Text('سوابق بیشتر')),
                  if (data['can_edit'] == true)
                    TextButton(
                        onPressed: _busy
                            ? null
                            : () async {
                                await showModalBottomSheet<void>(
                                    context: context,
                                    isScrollControlled: true,
                                    builder: (_) => _CorrespondenceEditor(
                                        repository: widget.repository,
                                        canSend: data['can_send'] == true,
                                        draft: data));
                                if (context.mounted) Navigator.pop(context);
                              },
                        child: const Text('ویرایش پیش‌نویس')),
                  if (data['can_archive'] == true)
                    TextButton(
                        onPressed: _busy
                            ? null
                            : () async {
                                setState(() => _busy = true);
                                try {
                                  await widget.repository.call(
                                      'archive_correspondence', {
                                    'name': data['id'],
                                    'revision': data['revision']
                                  });
                                  if (context.mounted) Navigator.pop(context);
                                } catch (error) {
                                  if (mounted) {
                                    setState(() {
                                      _error = failureMessage(error);
                                      _revoked = failureIsForbidden(error);
                                    });
                                  }
                                } finally {
                                  if (mounted) setState(() => _busy = false);
                                }
                              },
                        child: const Text('بایگانی')),
                ])));
  }
}

class _CorrespondenceEditor extends StatefulWidget {
  const _CorrespondenceEditor(
      {required this.repository, required this.canSend, this.draft});
  final CorrespondenceRepository repository;
  final bool canSend;
  final Map<String, dynamic>? draft;
  @override
  State<_CorrespondenceEditor> createState() => _CorrespondenceEditorState();
}

class _CorrespondenceEditorState extends State<_CorrespondenceEditor> {
  late final _subject =
      TextEditingController(text: widget.draft?['subject'] as String?);
  late final _content =
      TextEditingController(text: widget.draft?['content'] as String?);
  late final List<Map<String, dynamic>> _recipients = [
    for (final row
        in (widget.draft?['recipients'] as List? ?? const []).whereType<Map>())
      Map<String, dynamic>.from(row)
  ];
  late bool _confidential = widget.draft?['confidential'] == true;
  late String _priority = widget.draft?['priority'] as String? ?? 'Medium';
  bool _busy = false, _revoked = false;
  String? _error, _lastPayload, _key;
  StreamSubscription<bool>? _session;
  @override
  void initState() {
    super.initState();
    _session = widget.repository.accessChanges.listen((_) {
      if (mounted) {
        setState(() {
          _revoked = true;
          _subject.clear();
          _content.clear();
          _recipients.clear();
        });
      }
    });
  }

  @override
  void dispose() {
    _session?.cancel();
    _subject.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _save(bool send) async {
    if (_busy || _revoked || (send && !widget.canSend)) return;
    if (_subject.text.trim().isEmpty ||
        _content.text.trim().isEmpty ||
        !_recipients.any((row) => row['kind'] == 'To') || _recipients.length > 100) {
      setState(() => _error = 'موضوع، متن و حداقل یک گیرنده اصلی را تکمیل کنید (حداکثر ۱۰۰ گیرنده).');
      return;
    }
    final payload = <String, dynamic>{
      if (widget.draft != null) 'id': widget.draft!['id'],
      if (widget.draft != null) 'revision': widget.draft!['revision'],
      'subject': _subject.text.trim(),
      'content': _content.text.trim(),
      'priority': _priority,
      'confidential': _confidential,
      'send': send,
      'recipients': [
        for (final row in _recipients)
          {'user': row['user'], 'kind': row['kind']}
      ],
    };
    final fingerprint = payload.toString();
    if (_lastPayload != fingerprint) {
      _key = newIdentityRequestId();
      _lastPayload = fingerprint;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.call(
          'save_correspondence', {'payload': payload, 'request_key': _key});
      if (mounted && !_revoked) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = failureMessage(error);
          if (failureIsForbidden(error)) {
            _revoked = true;
            _subject.clear();
            _content.clear();
            _recipients.clear();
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick() async {
    try {
      final selected = await showDialog<Map>(
          context: context,
          builder: (_) => _RecipientPicker(repository: widget.repository));
      if (mounted &&
          !_revoked &&
          selected != null &&
          !_recipients.any((row) => row['user'] == selected['id'])) {
        setState(() => _recipients.add({
              'user': selected['id'],
              'title': selected['title'],
              'kind': 'To'
            }));
      }
    } catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
      child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, MediaQuery.viewInsetsOf(context).bottom + 16),
          child: _revoked
              ? const Text('نشست تغییر کرده است؛ دوباره وارد شوید.')
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('ایجاد مکاتبه',
                      style: TextStyle(fontWeight: FontWeight.w900)),
                  TextField(
                      controller: _subject,
                      enabled: !_busy,
                      maxLength: 200,
                      decoration: const InputDecoration(labelText: 'موضوع *')),
                  TextField(
                      controller: _content,
                      enabled: !_busy,
                      minLines: 3,
                      maxLines: 8,
                      decoration: const InputDecoration(labelText: 'متن *')),
                  for (final row in _recipients)
                    ListTile(
                        title: Text('${row['title']}'),
                        subtitle: Text(
                            row['kind'] == 'CC' ? 'رونوشت' : 'گیرنده اصلی'),
                        onTap: _busy
                            ? null
                            : () => setState(() => row['kind'] =
                                row['kind'] == 'To' ? 'CC' : 'To'),
                        trailing: IconButton(
                            onPressed: _busy
                                ? null
                                : () => setState(() => _recipients.remove(row)),
                            icon: const Icon(Icons.close))),
                  TextButton(
                      onPressed: _busy ? null : _pick,
                      child: const Text('افزودن گیرنده یا رونوشت')),
                  DropdownButtonFormField<String>(
                      initialValue: _priority,
                      items: [
                        for (final entry in const {
                          'Low': 'کم',
                          'Medium': 'متوسط',
                          'High': 'زیاد',
                          'Urgent': 'فوری'
                        }.entries)
                          DropdownMenuItem(
                              value: entry.key, child: Text(entry.value))
                      ],
                      onChanged: _busy
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _priority = value);
                              }
                            }),
                  CheckboxListTile(
                      value: _confidential,
                      onChanged: _busy
                          ? null
                          : (value) =>
                              setState(() => _confidential = value == true),
                      title: const Text('محرمانه')),
                  if (_error != null) Text(_error!),
                  Wrap(spacing: 8, children: [
                    TextButton(
                        onPressed: _busy ? null : () => _save(false),
                        child: const Text('ذخیره پیش‌نویس')),
                    if (widget.canSend)
                      FilledButton(
                          onPressed: _busy ? null : () => _save(true),
                          child: Text(_busy ? 'در حال ذخیره…' : 'ارسال مکاتبه')),
                  ]),
                ])));
}

class _RecipientPicker extends StatefulWidget {
  const _RecipientPicker({required this.repository});
  final CorrespondenceRepository repository;
  @override
  State<_RecipientPicker> createState() => _RecipientPickerState();
}

class _RecipientPickerState extends State<_RecipientPicker> {
  final _query = TextEditingController();
  StreamSubscription<bool>? _session;
  Map<String, dynamic>? _data;
  String? _error;
  int _start = 0, _generation = 0;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _session = widget.repository.accessChanges.listen((_) {
      ++_generation;
      if (mounted) {
        setState(() {
          _data = null;
          _busy = false;
          _error = 'نشست تغییر کرده است.';
        });
      }
    });
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _data = null;
      _error = null;
    });
    try {
      final data = await widget.repository.call(
          'list_recipients', {'search': _query.text.trim(), 'start': _start});
      if (mounted && generation == _generation) setState(() => _data = data);
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = failureMessage(error));
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _session?.cancel();
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('انتخاب گیرنده'),
          content: SizedBox(
              width: 380,
              height: 360,
              child: Column(children: [
                TextField(
                    controller: _query,
                    decoration: InputDecoration(
                        labelText: 'نام پرسنل',
                        suffixIcon: IconButton(
                            onPressed: _busy
                                ? null
                                : () {
                                    _start = 0;
                                    _load();
                                  },
                            icon: const Icon(Icons.search))),
                    onSubmitted: (_) {
                      if (!_busy) {
                        _start = 0;
                        _load();
                      }
                    }),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null) Text(_error!),
                Expanded(
                    child: ListView(children: [
                  for (final row in (_data?['items'] as List? ?? const [])
                      .whereType<Map>())
                    ListTile(
                        title: Text('${row['title']}'),
                        onTap: () => Navigator.pop(context, row)),
                  if (_data != null && (_data!['items'] as List).isEmpty)
                    const Text('گیرندهٔ مجاز برای انتخاب وجود ندارد.'),
                ])),
                Row(children: [
                  TextButton(
                      onPressed: _busy || _start == 0
                          ? null
                          : () {
                              _start = (_start - 30).clamp(0, _start);
                              _load();
                            },
                      child: const Text('قبلی')),
                  TextButton(
                      onPressed: _busy || _data?['next_start'] == null
                          ? null
                          : () {
                              _start = _data!['next_start'] as int;
                              _load();
                            },
                      child: const Text('بعدی')),
                ]),
              ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('بستن'))
          ]);
}
