import 'dart:convert';
import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../data/access_management_repository.dart';
import 'access_profiles_page.dart';

/// Uses the existing role workbook picker/codec; writes only reviewed templates.
class AccessProfileExcelPage extends StatefulWidget {
  const AccessProfileExcelPage({required this.company, required this.repository, required this.catalog, super.key});
  final String company;
  final AccessManagementRepository repository;
  final List<AccessMap> catalog;
  @override
  State<AccessProfileExcelPage> createState() => _AccessProfileExcelState();
}

class _AccessProfileExcelState extends State<AccessProfileExcelPage> {
  static const headers = ['نام پروفایل', 'توضیحات', 'فعال', 'سند', 'مجوزها'];
  List<AccessMap> rows = [];
  List<String> duplicates = [];
  String? confirmation, error;
  bool busy = false;
  final labels = {...AccessPermissionMatrix.actions, 'submit': 'تأیید نهایی', 'cancel': 'لغو'};

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try { await action(); }
    catch (e) { if (mounted) setState(() => error = e is FormatException ? e.message : failureMessage(e)); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> exportDrafts() => run(() async {
    final drafts = await widget.repository.savedDrafts();
    if (drafts.isEmpty) throw const FormatException('پیش‌نویس ذخیره‌شده‌ای برای حساب شما وجود ندارد.');
    await FilePicker.platform.saveFile(fileName: 'access-drafts-review.json',
      bytes: Uint8List.fromList(utf8.encode(jsonEncode(drafts))),
      type: FileType.custom, allowedExtensions: ['json']);
  });

  Future<void> template() => run(() async {
    final workbook = Excel.createExcel();
    final sheet = workbook[workbook.getDefaultSheet()!];
    sheet.appendRow(headers.map(TextCellValue.new).toList());
    sheet.appendRow(['پروفایل نمونه', 'بدون تخصیص خودکار به کاربران', '1', '', ''].map(TextCellValue.new).toList());
    final dictionary = workbook['راهنمای مجوزها'];
    dictionary.appendRow(['سند', 'مجوزهای مجاز (با ویرگول جدا کنید)'].map(TextCellValue.new).toList());
    for (final item in widget.catalog) {
      dictionary.appendRow([TextCellValue('${item['title']}'), TextCellValue(
        (item['actions'] as List).map((a) => labels[a] ?? '').where((s) => s.isNotEmpty).join('، '))]);
    }
    final bytes = workbook.encode();
    if (bytes == null) throw const FormatException('ساخت قالب اکسل ممکن نشد.');
    await FilePicker.platform.saveFile(fileName: 'access-profiles.xlsx', bytes: Uint8List.fromList(bytes),
      type: FileType.custom, allowedExtensions: ['xlsx']);
  });

  Future<void> pick() => run(() async {
    setState(() { rows = []; confirmation = null; duplicates = []; });
    final picked = await FilePicker.platform.pickFiles(type: FileType.custom,
      allowedExtensions: ['xlsx'], withData: true);
    if (picked == null) return;
    final file = picked.files.single;
    if (file.size > 5 * 1024 * 1024 || file.bytes == null) {
      throw const FormatException('فایل اکسل باید کمتر از ۵ مگابایت باشد.');
    }
    final workbook = Excel.decodeBytes(file.bytes!);
    final cells = workbook.tables.values.first.rows;
    if (cells.isEmpty || cells.length > 2001) throw const FormatException('حداکثر ۲۰۰۰ ردیف مجاز است.');
    String cell(List<Data?> row, int i) => i < row.length ? '${row[i]?.value ?? ''}'.trim() : '';
    if (List.generate(5, (i) => cell(cells.first, i)).join('|') != headers.join('|')) {
      throw const FormatException('ستون‌ها باید مطابق قالب دانلودشده باشند.');
    }
    final profiles = <String, AccessMap>{};
    for (final line in cells.skip(1)) {
      if (line.every((c) => '${c?.value ?? ''}'.trim().isEmpty)) continue;
      final title = cell(line, 0), description = cell(line, 1), status = cell(line, 2);
      if (title.isEmpty || !['0', '1', '۰', '۱'].contains(status)) {
        throw const FormatException('نام و وضعیت فعال (صفر یا یک) را مشخص کنید.');
      }
      final enabled = status == '1' || status == '۱' ? 1 : 0;
      final p = profiles.putIfAbsent(title.toLowerCase(), () => {'title': title,
        'description': description, 'enabled': enabled, 'grants': <String, List<String>>{}});
      if (p['description'] != description || p['enabled'] != enabled) {
        throw const FormatException('مشخصات ردیف‌های یک پروفایل باید یکسان باشند.');
      }
      final document = cell(line, 3), permissions = cell(line, 4);
      if (document.isEmpty && permissions.isEmpty) continue;
      final matches = widget.catalog.where((c) => c['title'] == document).toList();
      if (matches.length != 1) throw const FormatException('سند ناشناخته یا مبهم است؛ راهنمای قالب را بررسی کنید.');
      final selected = <String>[];
      for (final label in permissions.split(RegExp('[,،]')).map((v) => v.trim())) {
        final key = labels.entries.where((e) => e.value == label).map((e) => e.key).firstOrNull;
        if (key == null || !(matches.single['actions'] as List).contains(key)) {
          throw const FormatException('مجوز سند معتبر نیست.');
        }
        selected.add(key);
      }
      final grants = p['grants'] as Map<String, List<String>>;
      final key = '${matches.single['doctype']}';
      if (grants.containsKey(key)) throw const FormatException('سند تکراری در یک پروفایل مجاز نیست.');
      grants[key] = selected;
    }
    final result = await widget.repository.call('save_profile', {
      'company': widget.company, 'import_rows': profiles.values.toList(),
    }) as Map;
    if (!mounted) return;
    setState(() {
      rows = accessRows(result['rows']); confirmation = result['confirmation'] as String?;
      duplicates = (result['duplicates'] as List).map((v) => '$v').toList();
    });
  });

  Future<void> commit() => run(() async {
    final approved = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: const Text('تأیید ورود پروفایل‌ها'),
      content: Text('${toPersianDigits(rows.length)} پروفایل ایجاد شود؟ هیچ مجوزی به کاربران تخصیص داده نمی‌شود.'),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('تأیید نهایی'))]));
    if (approved != true) return;
    await widget.repository.call('save_profile', {'company': widget.company,
      'import_rows': rows, 'import_confirmation': confirmation});
    if (mounted) Navigator.pop(context);
  });

  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(
    appBar: const AsoudHeader(title: 'ورود پروفایل‌ها از اکسل'),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('هر ردیف یک سند از پروفایل است. نام پروفایل موجود بازنویسی نمی‌شود.'),
      TextButton(onPressed: busy ? null : template, child: const Text('دریافت قالب و راهنمای مجوزها')),
      OutlinedButton(onPressed: busy ? null : pick, child: const Text('انتخاب فایل و پیش‌نمایش')),
      TextButton(onPressed: busy ? null : exportDrafts, child: const Text('دریافت پیش‌نویس‌های ذخیره‌شده برای بازبینی')),
      const Text('پیش‌نویس‌های قبلی بدون تعیین شرکت و بررسی مجوزها اعمال یا حذف نمی‌شوند. پس از بازبینی، از قالب اکسل همین صفحه استفاده کنید.'),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Text(error!),
      if (duplicates.isNotEmpty) Text('نام‌های تکراری: ${duplicates.join('، ')}'),
      for (final p in rows) ExpansionTile(title: Text('${p['title']}'), subtitle: Text('${p['description']}'),
        children: [AccessPermissionMatrix(catalog: widget.catalog, grants: accessGrants(p['grants']),
          enabled: false, onChanged: () {})]),
      FilledButton(onPressed: busy || rows.isEmpty || duplicates.isNotEmpty || confirmation == null ? null : commit,
        child: const Text('ورود پروفایل‌های تأییدشده')),
    ])));
}
