import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/file_name_label.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../data/generic_request_repository.dart';
import '../../domain/entities/request_models.dart';
import 'request_form_controller.dart';

/// Saves downloaded bytes where the user chooses.
typedef RequestFileSaver = Future<void> Function(
    String filename, Uint8List bytes);

/// Opens the system file picker for the file types of [limits].
Future<List<RequestPickedFile>> pickRequestFiles(
    RequestAttachmentLimits limits) async {
  final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: false,
      withReadStream: true,
      type: FileType.custom,
      allowedExtensions: limits.pickerExtensions);
  if (result == null) return const [];
  if (result.files.length > limits.maxFiles ||
      result.files.any((file) => file.size > limits.maxBytes) ||
      result.files.fold<int>(0, (sum, file) => sum + file.size) > limits.maxTotalBytes) {
    throw RequestAttachmentException(limits.limitsMessage());
  }
  final picked = <RequestPickedFile>[];
  for (final file in result.files) {
    final stream = file.readStream;
    final buffer = BytesBuilder(copy: false);
    if (stream != null) {
      await for (final chunk in stream) {
        if (buffer.length + chunk.length > file.size) {
          throw const RequestAttachmentException('حجم فایل هنگام خواندن تغییر کرد.');
        }
        buffer.add(chunk);
      }
    } else if (file.bytes != null) {
      buffer.add(file.bytes!);
    }
    if (buffer.length == 0 || buffer.length != file.size) {
      throw const RequestAttachmentException('فایل خالی یا ناقص است.');
    }
    picked.add((filename: file.name, bytes: buffer.takeBytes()));
  }
  return picked;
}

Future<void> saveRequestFile(String filename, Uint8List bytes) async {
  await FilePicker.platform.saveFile(fileName: filename, bytes: bytes);
}

/// «۱٫۲ مگابایت», «۱۸ کیلوبایت».
String formatFileSize(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${formatPersianNumber(double.parse((bytes / 1048576).toStringAsFixed(1)))} مگابایت';
  }
  if (bytes >= 1024) {
    return '${toPersianDigits((bytes / 1024).ceil())} کیلوبایت';
  }
  return '${toPersianDigits(bytes)} بایت';
}

/// The icon and color of a file by its name.
(IconData, Color) requestFileIcon(String filename, {bool image = false}) {
  final lower = filename.toLowerCase();
  if (image || RegExp(r'\.(png|jpe?g|gif|webp)$').hasMatch(lower)) {
    return (Icons.image_outlined, AsoudColors.primary);
  }
  if (lower.endsWith('.pdf')) {
    return (Icons.picture_as_pdf_rounded, AsoudColors.danger);
  }
  if (RegExp(r'\.xlsx?$').hasMatch(lower)) {
    return (Icons.table_chart_outlined, AsoudColors.success);
  }
  if (RegExp(r'\.docx?$').hasMatch(lower)) {
    return (Icons.description_outlined, AsoudColors.primary);
  }
  return (Icons.insert_drive_file_outlined, AsoudColors.warning);
}

/// A downscaled preview of a request image (`attachment(name, thumbnail:
/// true)`), or the file icon for other files, samples and files that are still
/// on this device.
class RequestAttachmentThumbnail extends StatefulWidget {
  const RequestAttachmentThumbnail(
      {required this.attachment,
      required this.repository,
      this.size = 44,
      this.entryName,
      super.key});
  final RequestAttachment attachment;
  final GenericRequestRepository repository;
  final double size;
  final String? entryName;

  @override
  State<RequestAttachmentThumbnail> createState() =>
      _RequestAttachmentThumbnailState();
}

class _RequestAttachmentThumbnailState
    extends State<RequestAttachmentThumbnail> {
  Future<Uint8List?>? bytes;
  Uint8List? _loaded;
  StreamSubscription<bool>? _access;
  int _generation = 0;

  bool get _fetchable => widget.attachment.isImage &&
      !widget.attachment.isSample && widget.attachment.name.isNotEmpty;

  void _evict() {
    final old = _loaded;
    _loaded = null;
    if (old != null) unawaited(ResizeImage.resizeIfNeeded(128, null, MemoryImage(old)).evict());
  }

  void _load() {
    _evict();
    final generation = ++_generation;
    bytes = null;
    if (!_fetchable) return;
    final future = widget.entryName == null
        ? widget.repository.attachment(widget.attachment.name, thumbnail: true)
        : widget.repository.entryAttachment(widget.attachment.name, widget.entryName!, thumbnail: true);
    bytes = future.then<Uint8List?>((file) {
      if (!mounted || generation != _generation) return null;
      _loaded = file.bytes;
      return file.bytes;
    });
  }

  void _subscribe() {
    _access = widget.repository.attachmentChanges.listen((_) {
      if (!mounted) return;
      setState(() {
        _generation++;
        bytes = null;
        _evict();
      });
    });
  }

  @override
  void initState() {
    super.initState();
    _subscribe();
    _load();
  }

  @override
  void didUpdateWidget(covariant RequestAttachmentThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      _access?.cancel();
      _subscribe();
    }
    if (oldWidget.repository != widget.repository || oldWidget.attachment.name != widget.attachment.name ||
        oldWidget.entryName != widget.entryName) _load();
  }

  @override
  void dispose() {
    _generation++;
    _access?.cancel();
    _evict();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color) = requestFileIcon(widget.attachment.filename,
        image: widget.attachment.isImage);
    Widget fallback() =>
        AsoudIconBox(icon: icon, color: color, size: widget.size);
    if (bytes == null) return fallback();
    return FutureBuilder<Uint8List?>(
      key: ObjectKey(bytes),
      future: bytes,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (snapshot.hasError) return Tooltip(message: failureMessage(snapshot.error), child: fallback());
        if (snapshot.connectionState != ConnectionState.done || data == null) return fallback();
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.memory(data,
              key: ValueKey('thumb:${widget.repository.attachmentContext}:${widget.entryName}:${widget.attachment.name}'),
              cacheWidth: 128,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => fallback()),
        );
      },
    );
  }
}

String requestFileTypeLabel(String filename) {
  final suffix = filename.split('.').last.toLowerCase();
  return switch (suffix) {
    'pdf' => 'سند پی‌دی‌اف',
    'png' || 'jpg' || 'jpeg' => 'تصویر',
    'doc' || 'docx' => 'سند متنی',
    'xls' || 'xlsx' || 'csv' => 'صفحه گسترده',
    _ => 'فایل پیوست',
  };
}

String requestAttachmentOrigins(Object? sources) {
  const labels = {'form': 'فرم اصلی', 'request': 'درخواست', 'workflow': 'گردش‌کار'};
  return [
    for (final source in (sources is List ? sources : const []))
      if (labels.containsKey(source)) labels[source]!,
  ].join(' · ');
}

/// A file of a request: icon or thumbnail, name, size and a download button
/// (`attachment(name)` then the platform save dialog).
class RequestAttachmentTile extends StatefulWidget {
  const RequestAttachmentTile({
    required this.attachment,
    required this.repository,
    this.saver = saveRequestFile,
    this.onMessage,
    this.origins = '',
    this.entryName,
    super.key,
  });
  final RequestAttachment attachment;
  final GenericRequestRepository repository;
  final RequestFileSaver saver;
  final String origins;
  final String? entryName;

  /// Receives user-facing messages (download failed, sample file); defaults to
  /// a snack bar.
  final ValueChanged<String>? onMessage;

  @override
  State<RequestAttachmentTile> createState() => _RequestAttachmentTileState();
}

class _RequestAttachmentTileState extends State<RequestAttachmentTile> {
  bool _busy = false;
  RequestAttachment get attachment => widget.attachment;
  GenericRequestRepository get repository => widget.repository;
  String? get entryName => widget.entryName;
  String get origins => widget.origins;
  RequestFileSaver get saver => widget.saver;
  ValueChanged<String>? get onMessage => widget.onMessage;

  Future<void> _download(BuildContext context, {bool preview = false}) async {
    if (_busy) return;
    void say(String text) {
      if (onMessage != null) return onMessage!(text);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(text)));
      }
    }

    if (attachment.isSample) {
      return say('فایل نمایشی فقط برای مشاهده است و دانلود نمی‌شود.');
    }
    if (attachment.name.isEmpty) {
      return say('این فایل هنوز روی گوشی است و پس از ارسال قابل دریافت است.');
    }
    setState(() => _busy = true);
    final scope = repository.attachmentContext;
    try {
      final file = entryName == null
          ? await repository.attachment(attachment.name)
          : await repository.entryAttachment(attachment.name, entryName!);
      if (!mounted || scope != repository.attachmentContext) return;
      if (!preview) {
        await saver(file.filename, file.bytes);
        return;
      }
      final pdf = file.contentType == 'application/pdf';
      if (!pdf && !const {'image/png', 'image/jpeg'}.contains(file.contentType)) {
        return say('پیش‌نمایش این فایل پشتیبانی نمی‌شود.');
      }
      final navigator = Navigator.of(context);
      final route = MaterialPageRoute<void>(builder: (_) => Scaffold(
        appBar: AsoudHeader(title: 'پیش‌نمایش پیوست', action: IconButton(
          tooltip: 'ذخیره فایل', icon: const Icon(Icons.download_outlined),
          onPressed: () async {
            try {
              if (scope != repository.attachmentContext) return;
              await saver(file.filename, file.bytes);
            } catch (error) {
              say(failureMessage(error));
            }
          },
        )),
        body: pdf
            ? PdfPreview(build: (_) async => file.bytes, useActions: false, canDebug: false)
            : Center(child: InteractiveViewer(
                child: Image.memory(file.bytes, cacheWidth: 1600,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Text('تصویر قابل نمایش نیست.')))),
      ));
      final scopeSubscription = repository.attachmentChanges.listen((_) {
        if (route.isActive) navigator.removeRoute(route);
      });
      try {
        await navigator.push(route);
      } finally {
        await scopeSubscription.cancel();
        if (!pdf) await ResizeImage.resizeIfNeeded(1600, null, MemoryImage(file.bytes)).evict();
      }
    } catch (error) {
      if (context.mounted) say(failureMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
            border: Border.all(color: AsoudColors.border),
            borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          RequestAttachmentThumbnail(
              attachment: attachment, repository: repository, entryName: entryName),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(attachment.filename.isEmpty ? 'پیوست بدون نام' : fileNameLabel(attachment.filename),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700)),
                if (attachment.contentType.isNotEmpty)
                  Text(requestFileTypeLabel(attachment.filename),
                      style: const TextStyle(fontSize: 10, color: AsoudColors.muted)),
                if (origins.isNotEmpty)
                  Text(origins, style: const TextStyle(fontSize: 10, color: AsoudColors.muted)),
                if (attachment.size > 0)
                  Text(formatFileSize(attachment.size),
                      style: const TextStyle(
                          fontSize: 10, color: AsoudColors.muted)),
              ])),
          if (!attachment.isSample && attachment.name.isNotEmpty &&
              (attachment.isImage || attachment.contentType == 'application/pdf'))
            IconButton(
                tooltip: 'پیش‌نمایش پیوست',
                onPressed: _busy ? null : () => _download(context, preview: true),
                icon: const Icon(Icons.visibility_outlined)),
          IconButton(
              tooltip: 'دریافت فایل',
              onPressed: _busy ? null : () => _download(context),
              icon: const Icon(Icons.file_download_outlined,
                  color: AsoudColors.primary)),
        ]),
      );
}

/// «پیوست‌ها» of a form: the drop zone with the type's limits, the files
/// added now (general ones) and, when editing, the files already on the
/// request. Files are added to and removed from the [controller].
class RequestAttachmentsPicker extends StatefulWidget {
  const RequestAttachmentsPicker(
      {required this.controller,
      this.enabled = true,
      this.picker,
      this.onMessage,
      super.key});
  final RequestFormController controller;
  final bool enabled;

  /// Defaults to `controller.filePicker`, then [pickRequestFiles].
  final RequestFilePicker? picker;

  /// Receives limit errors; defaults to a snack bar.
  final ValueChanged<String>? onMessage;

  @override
  State<RequestAttachmentsPicker> createState() => _RequestAttachmentsPickerState();
}

class _RequestAttachmentsPickerState extends State<RequestAttachmentsPicker> {
  bool _picking = false;
  RequestFormController get controller => widget.controller;
  bool get enabled => widget.enabled && !_picking;

  Future<void> _pick(BuildContext context) async {
    if (!enabled) return;
    setState(() => _picking = true);
    try {
      final files = await controller.chooseAttachments(widget.picker ?? controller.filePicker ?? pickRequestFiles);
      if (!mounted || !widget.enabled) return;
      for (final file in files) {
        controller.addAttachment(filename: file.filename, bytes: file.bytes);
      }
    } catch (error) {
      final message = error is RequestAttachmentException ? error.message : failureMessage(error);
      if (widget.onMessage != null) {
        widget.onMessage!(message);
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final limits = controller.limits;
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  key: const ValueKey('request-attachments-dropzone'),
                  onTap: enabled ? () => _pick(context) : null,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                        color: AsoudColors.primary.withValues(alpha: .04),
                        border: Border.all(
                            color: AsoudColors.primary.withValues(alpha: .35)),
                        borderRadius: BorderRadius.circular(14)),
                    child: Column(children: [
                      const AsoudIconBox(
                          icon: Icons.cloud_upload_outlined,
                          color: AsoudColors.primary,
                          size: 44),
                      const SizedBox(height: 8),
                      const Text('فایل یا فایل‌ها را انتخاب کنید',
                          style: TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Tooltip(
                        message: 'فرمت‌های مجاز: ${limits.extensionsLabel}',
                        child: Text('فرمت‌های مجاز: ${limits.extensionsLabel}',
                            textAlign: TextAlign.center,
                            softWrap: true,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11, color: AsoudColors.muted)),
                      ),
                      Text(
                          limits.limitsMessage(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 11, color: AsoudColors.muted)),
                    ]),
                  ),
                ),
                for (final file in controller.keptExistingAttachments
                    .where((file) => file.isGeneral))
                  _FileRow(
                      filename: file.filename,
                      subtitle: formatFileSize(file.size),
                      onRemove: enabled
                          ? () => controller.removeExistingAttachment(file.name)
                          : null),
                for (final file in controller.detachedAttachments)
                  ListTile(contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.restore),
                    title: Text(fileNameLabel(file.filename), maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(controller.isRestored(file.name)
                        ? 'انتخاب شده؛ محرمانگی و محل اتصال اصلی حفظ می‌شود' : 'پیوست برداشته‌شده'),
                    trailing: TextButton(onPressed: !enabled ? null : () {
                      try { controller.toggleRestore(file); }
                      on RequestAttachmentException catch (error) {
                        if (widget.onMessage != null) { widget.onMessage!(error.message); }
                        else { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message))); }
                      }
                    }, child: Text(controller.isRestored(file.name) ? 'لغو بازیابی' : 'بازیابی'))),
                for (final draft in controller.generalDrafts)
                  _FileRow(
                      key: ValueKey('draft:${draft.ref}'),
                      filename: draft.filename,
                      subtitle: formatFileSize(draft.size),
                      bytes: draft.isImage ? draft.bytes : null,
                      onRemove: enabled
                          ? () => controller.removeAttachment(draft.ref)
                          : null),
              ]);
        },
      );
}

class _FileRow extends StatelessWidget {
  const _FileRow(
      {required this.filename,
      required this.subtitle,
      this.bytes,
      this.onRemove,
      super.key});
  final String filename, subtitle;
  final Uint8List? bytes;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = requestFileIcon(filename);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: bytes != null
          ? ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(bytes!,
                  width: 38,
                  height: 38,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      AsoudIconBox(icon: icon, color: color, size: 38)))
          : AsoudIconBox(icon: icon, color: color, size: 38),
      title: Text(filename,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 10)),
      trailing: IconButton(
          tooltip: 'حذف فایل',
          icon: const Icon(Icons.close),
          onPressed: onRemove),
    );
  }
}
