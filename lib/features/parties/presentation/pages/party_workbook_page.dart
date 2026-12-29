import 'dart:typed_data';

import 'package:excel/excel.dart' hide Border;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/identity_request_id.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../domain/repositories/party_repository.dart';
import 'party_scope_guard.dart';

class PartyWorkbookPage extends StatefulWidget {
  const PartyWorkbookPage(
      {required this.company,
      required this.repository,
      required this.filters,
      required this.canImport,
      required this.canExport,
      super.key});
  final String company;
  final PartyDirectoryRepository repository;
  final Map<String, dynamic> filters;
  final bool canImport, canExport;

  @override
  State<PartyWorkbookPage> createState() => _PartyWorkbookPageState();
}

class _PartyWorkbookPageState extends State<PartyWorkbookPage> {
  static const columns = [
    'party_type',
    'display_name',
    'role',
    'national_id',
    'mobile',
    'phone',
    'email',
    'nationality',
    'residence_country',
    'foreign_identifier',
    'address_line',
    'postal_code'
  ];
  List<Map<String, dynamic>> rows = [];
  List<Map> results = [];
  bool busy = false;
  bool previewed = false;
  String? message;

  Future<void> _download(
      List<String> headers, List<Map> values, String name) async {
    final workbook = Excel.createExcel();
    final sheet = workbook[workbook.getDefaultSheet()!];
    sheet.appendRow(headers.map(TextCellValue.new).toList());
    for (final row in values) {
      sheet.appendRow(
          headers.map((key) => TextCellValue('${row[key] ?? ''}')).toList());
    }
    final bytes = workbook.encode();
    if (bytes == null) throw StateError('ساخت فایل انجام نشد.');
    await FilePicker.platform.saveFile(
        fileName: name,
        bytes: Uint8List.fromList(bytes),
        type: FileType.custom,
        allowedExtensions: const ['xlsx']);
  }

  Future<void> _pick() async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final file = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['xlsx'],
          withData: true);
      if (file == null) return;
      final bytes = file.files.single.bytes;
      if (bytes == null || bytes.length > 2 * 1024 * 1024) {
        throw StateError('فایل خالی یا بزرگ‌تر از ۲ مگابایت است.');
      }
      final workbook = Excel.decodeBytes(bytes);
      final table = workbook.tables.values.firstOrNull;
      if (table == null || table.rows.length < 2 || table.rows.length > 101) {
        throw StateError('فایل باید بین ۱ تا ۱۰۰ ردیف اطلاعات داشته باشد.');
      }
      final headers = table.rows.first
          .map((cell) => cell?.value?.toString().trim() ?? '')
          .toList();
      if (headers.toSet().length != headers.length ||
          headers.any((key) => !columns.contains(key)) ||
          !['party_type', 'display_name', 'role'].every(headers.contains)) {
        throw StateError(
            'ستون‌ها باید مطابق قالب باشند؛ ستون بانکی و مالی مجاز نیست.');
      }
      final parsed = <Map<String, dynamic>>[];
      for (final row in table.rows.skip(1)) {
        if (row.every((cell) => cell?.value == null)) continue;
        if (row.any((cell) => cell?.value is FormulaCellValue)) {
          throw StateError('فایل ورودی نباید فرمول داشته باشد.');
        }
        parsed.add({
          for (var index = 0; index < headers.length; index++)
            headers[index]: index < row.length
                ? row[index]?.value?.toString().trim() ?? ''
                : '',
          'identity_request_id': newIdentityRequestId()
        });
      }
      if (mounted) {
        setState(() {
          rows = parsed;
          results = [];
          previewed = false;
        });
      }
    } catch (failure) {
      if (mounted) setState(() => message = failureMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _submit(bool preview) async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final result = await widget.repository
          .importRows(widget.company, rows, preview: preview);
      if (!mounted) return;
      setState(() {
        results = (result['rows'] as List).whereType<Map>().toList();
        previewed = preview &&
            results.isNotEmpty &&
            results.every((row) => row['status'] == 'valid');
        message = preview
            ? 'بررسی اولیه انجام شد؛ هنوز چیزی ثبت نشده است.'
            : 'ثبت واقعی: ${result['saved']} ردیف؛ ناموفق: ${result['failed']} ردیف.';
      });
    } catch (failure) {
      if (mounted) setState(() => message = failureMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _export() async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final result =
          await widget.repository.exportPage(widget.company, widget.filters);
      await _download(
          (result['columns'] as List).cast<String>(),
          (result['rows'] as List).whereType<Map>().toList(),
          'asoud-parties-page.xlsx');
    } catch (failure) {
      if (mounted) setState(() => message = failureMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _template() async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await _download(columns, [], 'asoud-parties-template.xlsx');
    } catch (failure) {
      if (mounted) setState(() => message = failureMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PartyScopeGuard(
      child: PopScope(
          canPop: !busy,
          child: Scaffold(
            appBar: const AsoudHeader(
                title: 'اکسل اشخاص',
                subtitle: 'بررسی ورودی و خروجی اطلاعات مجاز'),
            body: SafeArea(
                child: ListView(padding: const EdgeInsets.all(16), children: [
              const Text(
                  'قالب: نوع شخص Individual یا Organization؛ ارتباط Customer، Supplier، Employee، Shareholder یا Other. شناسه‌ها و شماره‌ها را در سلول متنی وارد کنید.'),
              if (busy) const LinearProgressIndicator(),
              if (widget.canExport)
                OutlinedButton.icon(
                    onPressed: busy ? null : _export,
                    icon: const Icon(Icons.download),
                    label: const Text('خروجی همین صفحه با فیلترهای فعلی')),
              if (widget.canImport) ...[
                TextButton(
                    onPressed: busy ? null : _template,
                    child: const Text('دریافت قالب خالی')),
                OutlinedButton.icon(
                    onPressed: busy ? null : _pick,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('انتخاب فایل')),
                if (rows.isNotEmpty) ...[
                  for (var index = 0; index < rows.length; index++)
                    ListTile(
                        title: Text(
                            '${toPersianDigits(index + 1)}. ${rows[index]['display_name']}'),
                        subtitle: Text(
                            '${rows[index]['party_type']} — ${rows[index]['role']}')),
                  OutlinedButton(
                      onPressed: busy ? null : () => _submit(true),
                      child: const Text('بررسی اولیه در سرور')),
                  FilledButton(
                      onPressed:
                          busy || !previewed ? null : () => _submit(false),
                      child: const Text('ثبت ردیف‌ها')),
                ],
              ],
              if (message != null)
                Padding(
                    padding: const EdgeInsets.all(12), child: Text(message!)),
              for (final row in results)
                ListTile(
                    leading: Icon(row['status'] == 'error'
                        ? Icons.error_outline
                        : Icons.check_circle_outline),
                    title: Text(
                        'ردیف ${toPersianDigits(row['row'] ?? '')}: ${row['status'] == 'saved' ? 'ثبت شد' : row['status'] == 'valid' ? 'بررسی شد' : 'ثبت نشد'}'),
                    subtitle: Text('${row['message'] ?? ''}')),
            ])),
          )));
}
