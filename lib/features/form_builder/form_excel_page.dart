import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/theme/asoud_colors.dart';
import '../../core/utils/failure_message.dart';
import '../../core/utils/jalali_date.dart';
import '../../core/widgets/asoud_ui.dart';
import 'form_excel_repository.dart';
import 'form_repository.dart';
import 'form_runtime/form_preview_page.dart';

typedef FormExcelPicker = Future<Uint8List?> Function();
typedef FormExcelSaver = Future<String?> Function(String name, Uint8List bytes);
const _limit = 5 * 1024 * 1024;
const _pageSize = 30;

Future<Uint8List?> _pickWorkbook() async {
  final picked = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['xlsx'],
    withReadStream: true,
    withData: false,
  );
  if (picked == null) return null;
  final file = picked.files.single;
  if (file.size > _limit) throw const _WorkbookUiError('حجم فایل باید حداکثر ۵ مگابایت باشد.');
  final stream = file.readStream;
  if (stream == null) {
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) throw const _WorkbookUiError('خواندن فایل اکسل ممکن نیست.');
    return bytes;
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    if (bytes.length + chunk.length > _limit) throw const _WorkbookUiError('حجم فایل باید حداکثر ۵ مگابایت باشد.');
    bytes.add(chunk);
  }
  if (bytes.isEmpty) throw const _WorkbookUiError('فایل اکسل خالی است.');
  return bytes.takeBytes();
}

Future<String?> _saveWorkbook(String name, Uint8List bytes) =>
    FilePicker.platform.saveFile(fileName: name, bytes: bytes, type: FileType.custom, allowedExtensions: const ['xlsx']);

class _WorkbookUiError implements Exception {
  const _WorkbookUiError(this.message);
  final String message;
}

enum _Panel { export, import, history }

class FormExcelPage extends StatefulWidget {
  const FormExcelPage({required this.repository, this.pickWorkbook = _pickWorkbook,
    this.saveWorkbook = _saveWorkbook, this.canDesignHr = false, super.key});

  final FormExcelRepository repository;
  final bool canDesignHr;
  final FormExcelPicker pickWorkbook;
  final FormExcelSaver saveWorkbook;

  @override
  State<FormExcelPage> createState() => _FormExcelPageState();
}

class _FormExcelPageState extends State<FormExcelPage> {
  _Panel? _panel;
  List<FormMap> _items = const [];
  List<FormMap> _problems = const [];
  final _selected = <String>{};
  String _basis = 'draft';
  String? _content, _confirmation, _error, _notice;
  bool _busy = false, _more = false;
  int _next = 0;
  FormExcelRepository get _repo => widget.repository;
  bool get _workflow => _repo.workflowMode;

  List<FormMap> _definitions(FormMap data) =>
    formMaps(_workflow ? data['workflows'] ?? data['forms'] : data['forms']);

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = _notice = null;
    });
    try {
      await work();
    } on _WorkbookUiError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _start(_Panel panel) {
    setState(() {
      _panel = panel;
      _items = _problems = const [];
      _confirmation = _content = _notice = _error = null;
      _next = 0;
      _more = false;
    });
  }

  Future<void> _download(FormMap data) async {
    final raw = data['content'];
    if (raw is! String || raw.isEmpty) throw const _WorkbookUiError('فایل قابل دریافت نیست.');
    if (!mounted) return;
    final name = data['filename'] as String? ??
        (_workflow ? 'ASOUD-Workflows.xlsx' : 'ASOUD-Forms.xlsx');
    final result = await widget.saveWorkbook(name, base64Decode(raw));
    if (mounted && result != null) setState(() => _notice = 'فایل اکسل ذخیره شد.');
  }

  Future<void> _openList(_Panel panel) {
    _start(panel);
    _selected.clear();
    return _loadMore();
  }

  Future<void> _loadMore() => _run(() async {
    final data = await (_panel == _Panel.export ? _repo.catalog(_next) : _repo.history(_next));
    if (!mounted) return;
    setState(() {
      _items = [..._items, ...formMaps(data['items'])];
      _more = data['has_more'] == true;
      _next += _pageSize;
    });
  });

  Future<void> _upload() => _run(() async {
    final bytes = await widget.pickWorkbook();
    if (bytes == null || !mounted) return;
    if (bytes.length > _limit) throw const _WorkbookUiError('حجم فایل باید حداکثر ۵ مگابایت باشد.');
    _start(_Panel.import);
    final content = base64Encode(bytes);
    final preview = await _repo.preview(content);
    if (!mounted) return;
    setState(() {
      _items = _definitions(preview);
      _problems = formMaps(preview['errors']);
      _confirmation = preview['confirmation'] as String?;
      _content = _confirmation == null ? null : content;
    });
  });

  Future<void> _commit() async {
    final confirmation = _confirmation;
    final content = _content;
    if (_busy || confirmation == null || content == null) return;
    final count = toPersianDigits(_items.length);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأیید ایجاد پیش‌نویس‌ها'),
        content: Text(_workflow
            ? '$count گردش کار به‌صورت پیش‌نویس در این دفتر ذخیره می‌شود. انتشار هر نسخه به تأیید جداگانه نیاز دارد.'
            : '$count تعریف فقط به‌صورت پیش‌نویس در این دفتر ذخیره می‌شود. قالب تخصصی موجود با کنترل نسخه به‌روز می‌شود؛ نسخهٔ منتشرشده تغییر نمی‌کند.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ایجاد پیش‌نویس‌ها')),
        ],
      ),
    );
    if (!mounted || confirmed != true || _confirmation != confirmation) return;
    await _run(() async {
      final result = await _repo.commit(content, confirmation);
      if (!mounted) return;
      final created = toPersianDigits(_definitions(result).length);
      setState(() {
        _content = _confirmation = null;
        _items = const [];
        _notice = result['replayed'] == true
            ? 'این دسته قبلاً ثبت شده است و دوباره ایجاد نشد.'
            : '$created پیش‌نویس ایجاد شد. نتیجه در سوابق قابل مشاهده است.';
      });
    });
  }

  Widget _card(String title, IconData icon, Color color, VoidCallback action) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        color: AsoudColors.surface,
        child: ListTile(
          leading: AsoudIconBox(icon: icon, color: color),
          title: Text(title),
          trailing: const Icon(Icons.chevron_left_rounded, textDirection: TextDirection.ltr),
          onTap: _busy ? null : action,
        ),
      );

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: AsoudColors.background,
            appBar: AsoudHeader(title: _workflow ? 'مدیریت گروهی گردش کارها' :
              'مدیریت گروهی فرم‌ها', subtitle: _repo.company),
            body: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(_workflow ? 'قالب اکسل را دریافت و ستون‌های ساده را تکمیل کنید؛ تنظیمات پیشرفته در صورت نیاز وارد می‌شوند.' :
                    'تعریف فرم و سند؛ ورود فایل فقط پیش‌نویس ذخیره می‌کند.'),
                  const SizedBox(height: 12),
                  _card('دریافت قالب اکسل', Icons.download_outlined, AsoudColors.primary,
                      () => _run(() async => _download(await _repo.template()))),
                  if (widget.canDesignHr && !_workflow)
                    _card('اکسل اسناد منابع انسانی (قرارداد، تمدید و الحاقیه)', Icons.description_outlined, AsoudColors.primary,
                      () => _run(() async => _download(await _repo.hrTemplate()))),
                  _card(_workflow ? 'خروجی گردش کارهای موجود' : 'خروجی فرم‌های موجود',
                    Icons.file_download_outlined, Colors.teal, () => _openList(_Panel.export)),
                  _card('ورود گروهی از اکسل', Icons.file_upload_outlined, Colors.deepPurple, _upload),
                  _card('سوابق عملیات', Icons.history, Colors.orange, () => _openList(_Panel.history)),
                  if (_busy) const LinearProgressIndicator(),
                  if (_error != null) ListTile(leading: const Icon(Icons.error_outline, color: AsoudColors.danger), title: Text(_error!)),
                  if (_notice != null) ListTile(leading: const Icon(Icons.check_circle_outline), title: Text(_notice!)),
                  if (_panel == _Panel.export) ..._exportPanel(),
                  if (_panel == _Panel.import) ..._importPanel(),
                  if (_panel == _Panel.history) ..._historyPanel(),
                  if (_more && _panel != _Panel.import)
                    TextButton(onPressed: _busy ? null : _loadMore, child: const Text('موارد بیشتر')),
                ],
              ),
            ),
          ),
        ),
      );

  List<Widget> _exportPanel() => [
        ListTile(title: Text(_workflow ? 'انتخاب گردش کارهای خروجی' : 'انتخاب فرم‌های خروجی')),
        AsoudSegmentedControl<String>(
          value: _basis,
          options: const [
            AsoudSegmentedOption(value: 'draft', label: 'پیش‌نویس'),
            AsoudSegmentedOption(value: 'published', label: 'منتشرشده'),
          ],
          onChanged: (value) {
            if (_busy) return;
            setState(() {
              _basis = value;
              _selected.clear();
            });
          },
        ),
        if (_items.isEmpty && !_busy && _error == null)
          Text(_workflow ? 'گردش کاری برای دریافت خروجی وجود ندارد.' :
            'فرمی برای دریافت خروجی وجود ندارد.'),
        for (final item in _items)
          CheckboxListTile(
            title: Text(item['title'].toString()),
            subtitle: item['kind'] == null ? null : Text(
              item['kind'] == 'Document' ? 'سند عمومی' : 'درخواست عمومی',
            ),
            value: _selected.contains(item['name']),
            onChanged: _busy || (_basis == 'published' && item['published'] != true) ? null : (value) {
              final name = item['name'] as String;
              if (value == true && _selected.length >= 50) {
                setState(() => _error = _workflow ? 'حداکثر ۵۰ گردش کار را انتخاب کنید.' :
                  'حداکثر ۵۰ فرم را انتخاب کنید.');
                return;
              }
              setState(() {
                if (value == true) {
                  _selected.add(name);
                } else {
                  _selected.remove(name);
                }
              });
            },
          ),
        FilledButton.icon(
          onPressed: _busy || _selected.isEmpty ? null : () => _run(() async {
            await _download(await _repo.export(_selected.toList(), _basis));
          }),
          icon: const Icon(Icons.download_outlined),
          label: const Text('دریافت خروجی اکسل'),
        ),
      ];

  List<Widget> _importPanel() => [
        if (_problems.isNotEmpty) const ListTile(title: Text('خطاهای فایل')),
        for (final problem in _problems)
          ListTile(
            title: Text(problem['message'].toString()),
            subtitle: Text('شیت ${problem['sheet']}، ردیف ${toPersianDigits(problem['row'] ?? '')}'
                '${(problem['column'] as String? ?? '').isEmpty ? '' : '، ستون ${problem['column']}'}'),
          ),
        if (_confirmation != null) ...[
          const ListTile(title: Text('پیش‌نمایش تعاریف')),
          for (final item in _items)
            if (_workflow)
              ListTile(
                leading: const Icon(Icons.account_tree_outlined),
                title: Text(item['title']?.toString() ?? ''),
                subtitle: Text([
                  if (item['new_version'] == true) 'ایجاد پیش‌نویس نسخهٔ جدید'
                  else if (item['action'] == 'update') 'ویرایش پیش‌نویس' else 'ایجاد پیش‌نویس',
                  if (item['steps_count'] != null) '${toPersianDigits(item['steps_count'])} ایستگاه',
                ].join(' · ')),
              )
            else _card(item['title'].toString(), Icons.preview_outlined, AsoudColors.primary, () {
              Navigator.push<void>(context, MaterialPageRoute(
                builder: (_) => FormPreviewPage(
                  schema: formMap(item['schema']),
                  repository: FormRepository(_repo.client, _repo.company),
                ),
              ));
            }),
          FilledButton(onPressed: _busy ? null : _commit, child: const Text('بررسی و ایجاد پیش‌نویس‌ها')),
        ],
      ];

  List<Widget> _historyPanel() => [
        const ListTile(title: Text('سوابق ایجاد پیش‌نویس')),
        if (_items.isEmpty && !_busy && _error == null) const Text('سابقه‌ای برای این دفتر ثبت نشده است.'),
        for (final item in _items)
          ListTile(
            leading: const Icon(Icons.check_circle_outline),
            title: Text('${toPersianDigits(item['count'] ?? 0)} پیش‌نویس ایجاد شد'),
            subtitle: Text(formatJalaliIso(item['created_at'].toString())),
          ),
      ];
}
