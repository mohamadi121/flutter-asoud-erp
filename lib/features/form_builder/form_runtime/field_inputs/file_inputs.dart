import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../../core/offline/offline_failure.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/utils/file_name_label.dart';
import '../../form_repository.dart';
import '../traffic_entry_style.dart';

Widget? buildFileInput({
  required BuildContext context,
  required FormMap f,
  required dynamic value,
  required String label,
  required FormRepository repository,
  required String? formName,
  required ValueChanged<dynamic> onChanged,
  bool enabled = true,
  bool compact = false,
  FormMap Function()? currentValues,
}) {
  final type = '${f['type']}';
  if (!['File', 'Image', 'Signature'].contains(type)) {
    return null;
  }
  return _FileInput(f: f, value: value, label: label, repository: repository,
      formName: formName, onChanged: onChanged, enabled: enabled, compact: compact, currentValues: currentValues);
}

class _FileInput extends StatefulWidget {
  const _FileInput({required this.f, required this.value, required this.label,
    required this.repository, required this.formName, required this.onChanged,
    required this.enabled, required this.compact, this.currentValues});
  final FormMap f;
  final dynamic value;
  final String label;
  final FormRepository repository;
  final String? formName;
  final ValueChanged<dynamic> onChanged;
  final bool enabled, compact;
  final FormMap Function()? currentValues;

  @override
  State<_FileInput> createState() => _FileInputState();
}

class _FileInputState extends State<_FileInput> {
  bool _busy = false;
  int _completed = 0, _total = 0;
  bool _cancel = false;
  bool _scopeInvalidated = false;
  String? _error;
  List<PlatformFile> _pending = [];
  final List<String> _names = [], _completedLabels = [];
  Uint8List? _retryBytes;
  CancelToken? _uploadCancel;
  double? _uploadProgress;
  StreamSubscription<bool>? _access;
  FormRepository? _batchRepository;
  String? _batchForm;
  Object? _batchKey, _batchScope;
  Route<({String name, bool discard})>? _temporaryRoute;

  void _subscribe() {
    final client = widget.repository.client;
    _access = (client is FrappeClient ? client.accessChanges : client.authenticationChanges).listen((_) {
      if (!mounted) return;
      _uploadCancel?.cancel();
      final route = _temporaryRoute;
      if (route != null && route.isActive) route.navigator?.removeRoute(route);
      _batchRepository = null;
      _scopeInvalidated = true;
      setState(() {
        _cancel = true; _pending.clear(); _retryBytes = null; _uploadProgress = null;
        _names.clear(); _completedLabels.clear(); _completed = 0; _total = 0;
        _error = 'نشست یا دفتر تغییر کرد؛ فایل‌ها را در مقصد جدید دوباره انتخاب کنید.';
      });
    });
  }

  @override
  void initState() { super.initState(); _subscribe(); }

  bool get _current {
    if (!mounted || _scopeInvalidated || (!widget.enabled && widget.repository is! FormAttachmentPolicy) ||
        !identical(widget.repository, _batchRepository) ||
        widget.formName != _batchForm || widget.f['key'] != _batchKey) return false;
    final client = widget.repository.client;
    return client is! FrappeClient || client.queueContext == _batchScope;
  }

  void _report(Object error) {
    if (!_current) return;
    setState(() => _error = error is StateError ? '${error.message}' : offlineFailureMessage(error));
  }

  Future<void> _pick() async {
    if (_busy || _scopeInvalidated) return;
    _batchRepository = widget.repository;
    _batchForm = widget.formName;
    _batchKey = widget.f['key'];
    final client = widget.repository.client;
    _batchScope = client is FrappeClient ? client.queueContext : null;
    setState(() {
      _busy = true; _cancel = false; _error = null;
      _completed = 0; _total = 0; _pending = []; _retryBytes = null;
      _names.clear(); _completedLabels.clear();
    });
    try {
      final field = widget.f;
      final maxFiles = (field['max_files'] as num?)?.toInt() ?? 1;
      final result = await FilePicker.platform.pickFiles(withData: false, withReadStream: true,
          allowMultiple: maxFiles > 1, type: FileType.custom,
          allowedExtensions: (field['extensions'] as List? ??
              (field['type'] == 'File' ? ['pdf', 'jpg', 'png'] : ['jpg', 'jpeg', 'png'])).cast<String>());
      if (result == null || !_current || !widget.enabled) return;
      final value = widget.value;
      if (maxFiles > 1) {
        _names.addAll((value is List ? value : value == null ? [] : [value]).map((name) => '$name'));
      }
      if (result.files.length + _names.toSet().length > maxFiles ||
          result.files.fold<int>(0, (total, file) => total + file.size) > 25 * 1024 * 1024) {
        throw StateError('تعداد یا مجموع حجم فایل‌ها بیش از حد مجاز است.');
      }
      if (result.files.any((file) => file.size <= 0 || file.size > 10 * 1024 * 1024 ||
          file.size > ((field['max_mb'] as num?) ?? 10) * 1024 * 1024)) {
        throw StateError('حجم فایل خالی یا بیش از حد مجاز است.');
      }
      setState(() { _pending = List.of(result.files); _total = _pending.length; });
      await _sendPending();
    } catch (error) {
      _report(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendPending() async {
    final maxFiles = (widget.f['max_files'] as num?)?.toInt() ?? 1;
    while (_pending.isNotEmpty && _current && !_cancel) {
      final file = _pending.first;
      final before = _names.length;
      if (_batchForm == null) {
        _names.add('پیش‌نمایش محلی: ${file.name}');
      } else {
        if (_retryBytes == null) {
          final buffer = BytesBuilder(copy: false);
          try {
            if (file.readStream != null) {
              await for (final chunk in file.readStream!) {
                if (!_current) return;
                if (buffer.length + chunk.length > file.size) throw StateError('حجم فایل هنگام خواندن تغییر کرد.');
                buffer.add(chunk);
              }
            } else if (file.bytes != null) {
              buffer.add(file.bytes!);
            }
            if (buffer.length == 0 || buffer.length != file.size) throw StateError('فایل خالی یا ناقص است.');
            _retryBytes = buffer.takeBytes();
          } catch (_) {
            // A consumed picker stream cannot be replayed. Keep earlier successes.
            _pending.clear();
            throw StateError('خواندن فایل کامل نشد؛ فایل‌های باقی‌مانده را دوباره انتخاب کنید.');
          }
        }
        if (!_current) return;
        if (_cancel) break;
        final token = CancelToken();
        _uploadCancel = token;
        setState(() => _uploadProgress = null);
        final data = {'form': _batchForm, 'filename': file.name, 'content': base64Encode(_retryBytes!)};
        final FormMap uploaded;
        try {
          uploaded = formMap(await widget.repository.uploadAttachment(data, cancelToken: token,
              onSendProgress: (sent, total) {
                if (_current && !_cancel && total > 0) setState(() =>
                    _uploadProgress = (sent / total).clamp(0.0, 1.0).toDouble());
              }));
        } catch (error) {
          if (_cancel && _current) {
            setState(() => _error = 'ارسال متوقف شد؛ فایل ممکن است به سرور رسیده باشد. تلاش مجدد امن است.');
            return;
          }
          rethrow;
        } finally {
          if (identical(_uploadCancel, token)) _uploadCancel = null;
        }
        if (!_current) return;
        final name = uploaded['name'];
        if (name is! String || name.isEmpty) throw StateError('بارگذاری فایل تأیید نشد.');
        if (!_names.contains(name)) _names.add(name);
      }
      if (!_current) return;
      if (_names.length != before) {
        widget.onChanged(maxFiles > 1 ? List<String>.of(_names) : _names.single);
      }
      if (!_current) return;
      setState(() {
        _pending.removeAt(0); _retryBytes = null; _uploadProgress = null;
        _completed++; _completedLabels.add(file.name);
      });
    }
  }

  Future<void> _resume() async {
    if (_busy || !_current || !widget.enabled) return;
    setState(() { _busy = true; _cancel = false; _error = null; });
    try { await _sendPending(); } catch (error) { _report(error); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  void didUpdateWidget(covariant _FileInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.repository, widget.repository)) {
      _access?.cancel(); _scopeInvalidated = false; _subscribe();
    }
    if (!identical(oldWidget.repository, widget.repository) || oldWidget.formName != widget.formName ||
        oldWidget.f['key'] != widget.f['key']) {
      _uploadCancel?.cancel();
      final route = _temporaryRoute;
      if (route != null && route.isActive) route.navigator?.removeRoute(route);
      _batchRepository = null;
      _cancel = true; _pending.clear(); _retryBytes = null; _uploadProgress = null; _completedLabels.clear(); _error = null;
    }
  }

  @override
  void dispose() {
    _access?.cancel();
    _uploadCancel?.cancel();
    _cancel = true; _pending.clear(); _retryBytes = null;
    final route = _temporaryRoute;
    if (route != null) WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive) route.navigator?.removeRoute(route);
    });
    super.dispose();
  }

  Future<void> _pickTemporary() async {
    if (_busy || _scopeInvalidated || !widget.enabled || widget.formName == null) return;
    _batchRepository = widget.repository;
    _batchForm = widget.formName;
    _batchKey = widget.f['key'];
    final client = widget.repository.client;
    _batchScope = client is FrappeClient ? client.queueContext : null;
    setState(() { _busy = true; _error = null; });
    try {
      final repository = widget.repository;
      final recoverable = repository is RecoverableFormAttachments ? repository as RecoverableFormAttachments : null;
      final available = recoverable != null ? await recoverable.pendingAttachments()
          : formMaps(await repository.call('list_temporary_attachments', {'form': _batchForm}));
      if (!_current) return;
      bool containsReference(Object? value, String name) {
        if (value is Map) return value.values.any((item) => containsReference(item, name));
        if (value is List) return value.any((item) => containsReference(item, name));
        return value == name;
      }
      final rows = available.where((row) => !containsReference(widget.currentValues?.call(), '${row['name']}') &&
          !containsReference(widget.value, '${row['name']}')).toList();
      final field = widget.f;
      final extensions = (field['extensions'] as List? ??
          (field['type'] == 'File' ? ['pdf', 'jpg', 'png'] : ['jpg', 'jpeg', 'png'])).cast<String>();
      final maxFiles = (field['max_files'] as num?)?.toInt() ?? 1;
      final selected = widget.value;
      final existing = (selected is List ? selected : selected == null ? [] : [selected]).map((v) => '$v').toList();
      final candidates = rows.where((row) {
        final size = row['size'];
        return row['name'] is String && !existing.contains(row['name']) &&
            size is num && size > 0 && size <= ((field['max_mb'] as num?) ?? 10) * 1024 * 1024 &&
            extensions.contains('${row['label']}'.split('.').last.toLowerCase());
      }).toList();
      final canSelect = maxFiles == 1 || existing.length < maxFiles;
      if ((candidates.isEmpty || !canSelect) && (recoverable == null || rows.isEmpty)) {
        throw StateError('فایل موقت قابل انتخاب یا ظرفیت خالی وجود ندارد.');
      }
      final route = DialogRoute<({String name, bool discard})>(context: context, builder: (context) => SimpleDialog(
        title: const Text('انتخاب فایل موقت'),
        children: [
          if (canSelect) for (final row in candidates) SimpleDialogOption(
            onPressed: () => Navigator.pop(context, (name: row['name'] as String, discard: false)),
            child: Text(fileNamesLabel(row['label']))),
          if (recoverable != null) for (final row in rows)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, (name: row['name'] as String, discard: true)),
              child: Text('کنارگذاری و آزادسازی ظرفیت: ${fileNamesLabel(row['label'])}')),
        ],
      ));
      _temporaryRoute = route;
      final selection = await Navigator.of(context, rootNavigator: true).push(route);
      if (identical(_temporaryRoute, route)) _temporaryRoute = null;
      if (!_current || !widget.enabled || selection == null) return;
      if (selection.discard && recoverable != null) {
        if (containsReference(widget.currentValues?.call(), selection.name) || containsReference(widget.value, selection.name)) return;
        await recoverable.discardPendingAttachment(selection.name);
        if (_current) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ظرفیت پیوست آزاد شد.')));
        return;
      }
      widget.onChanged(maxFiles > 1 ? [...existing, selection.name] : selection.name);
    } catch (error) {
      _report(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_scopeInvalidated) return const Text('نشست یا دفتر تغییر کرده است؛ فرم را دوباره باز کنید.');
    final value = widget.value, label = widget.label;
    final repository = widget.repository;
    final onChanged = widget.onChanged;
    final enabled = widget.enabled && !_busy, compact = widget.compact;
    final policy = repository is FormAttachmentPolicy ? repository as FormAttachmentPolicy : null;
    final subtitle = policy != null
        ? policy.fileLabel(value)
        : (value == null || value == '' ? 'فایل انتخاب نشده' : fileNamesLabel(value));

    return Column(
      children: [
        if (compact)
          Container(
            width: double.infinity,
            color: trafficPanelMuted,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(children: [
              Expanded(child: Text(
                value == null ? 'در صورت نیاز، فایل مرتبط با اصلاح تردد را پیوست کنید.' : subtitle,
                style: const TextStyle(fontSize: 11),
              )),
              if (value != null)
                IconButton(
                  tooltip: 'برداشتن فایل',
                  onPressed: enabled ? () => onChanged(null) : null,
                  icon: const Icon(Icons.close, size: 16),
                ),
            ]),
          )
        else Material(
          color: Colors.transparent,
          child: ListTile(
            title: Text(label),
            subtitle: Text(subtitle),
            trailing: value == null
                ? null
                : IconButton(
                    onPressed: enabled ? () => onChanged(null) : null,
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
        if (widget.enabled && policy?.allowUploads != false) OutlinedButton.icon(
          icon: const Icon(Icons.attach_file),
          label: Text(_busy ? 'در حال بارگذاری' : 'انتخاب فایل خصوصی'),
          onPressed: !enabled || policy?.allowUploads == false ? null : _pick,

        ),
        if (enabled && widget.formName != null && (repository is RecoverableFormAttachments && policy?.allowUploads == true ||
            repository.runtimeType == FormRepository && repository.client is FrappeClient && policy == null))
          TextButton(onPressed: _pickTemporary, child: const Text('انتخاب از فایل‌های موقت')),
        if (_busy) LinearProgressIndicator(value: _uploadProgress),
        if (_busy && _uploadProgress != null)
          Text(_uploadProgress == 1 ? 'در انتظار تأیید سرور' : 'ارسال فایل: ${(_uploadProgress! * 100).floor()}٪'),
        if (_total > 0) Text('$_completed از $_total فایل بارگذاری شد'),
        for (final name in _completedLabels)
          Text('$name — بارگذاری شد', maxLines: 1, overflow: TextOverflow.ellipsis),
        for (final file in _pending)
          Text('${file.name} — ${_busy && file == _pending.first ? 'در حال ارسال' : 'در انتظار ارسال'}',
              maxLines: 1, overflow: TextOverflow.ellipsis),
        if (_error != null) Text(_error!),
        if (_busy && !_cancel && _pending.isNotEmpty) TextButton(onPressed: () {
          setState(() => _cancel = true);
          _uploadCancel?.cancel();
        }, child: const Text('توقف بارگذاری')),
        if (!_busy && _pending.isNotEmpty && widget.enabled)
          TextButton(onPressed: _resume, child: const Text('ارسال مجدد فایل‌های باقی‌مانده')),
      ],
    );
  }
}
