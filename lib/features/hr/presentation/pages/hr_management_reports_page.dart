import 'package:flutter/material.dart';

import '../../../../core/network/frappe_client.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/widgets/asoud_jalali_picker.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import '../../data/hr_management_reports_repository.dart';
import '../../data/personnel_file_repository.dart';
import 'hr_essential_operations_page.dart';
import 'personnel_page.dart';

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : {};
List<ManagementRow> _rows(Object? value) =>
    value is List ? value.map(_map).toList() : [];
bool hasHrReports(ManagementRow data) => _rows(data['reports']).isNotEmpty ||
    _map(data['operations']).values.any((value) => value == true);

String _iso(DateTime date) => date.toIso8601String().split('T').first;

class HrManagementReportsPage extends StatefulWidget {
  const HrManagementReportsPage({required this.repository, super.key});
  final HrManagementReportsRepository repository;

  @override
  State<HrManagementReportsPage> createState() => _HrManagementReportsPageState();
}

class _HrManagementReportsPageState extends State<HrManagementReportsPage> {
  late Future<ManagementRow> _catalog = widget.repository.load();
  Future<ManagementRow>? _report;
  String? _key;
  String _group = 'department';
  String? _from, _to;
  int _start = 0;

  void _select(String key) {
    setState(() {
      _key = key; _from = null; _to = null; _start = 0;
      _report = widget.repository.load(report: key, groupBy: _group);
    });
  }

  void _load({int start = 0}) {
    setState(() {
      _start = start;
      _report = widget.repository.load(report: _key, from: _from, to: _to,
          groupBy: _group, start: _start);
    });
  }

  Future<void> _pick(bool first, ManagementRow data) async {
    final date = await showAsoudJalaliPicker(context, initialDate:
        DateTime.tryParse('${data[first ? 'from_date' : 'to_date']}'));
    if (!mounted || date == null) return;
    final from = first ? _iso(date) : '${data['from_date']}';
    final to = first ? '${data['to_date']}' : _iso(date);
    if (from.compareTo(to) > 0 ||
        DateTime.parse(to).difference(DateTime.parse(from)).inDays > 366) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('بازه گزارش معتبر نیست.')));
      return;
    }
    _from = from; _to = to; _load();
  }

  void _open(Widget page) {
    if (!widget.repository.isCurrent) {
      setState(() {});
      return;
    }
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  }

  Widget _details(ManagementRow data) {
    final rows = _rows(data['rows']);
    final totals = _map(data['totals']);
    final headcount = _key == 'headcount';
    final today = '${data['today']}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton(onPressed: () => _pick(true, data),
            child: Text('از ${formatJalaliIso('${data['from_date']}')}')),
        OutlinedButton(onPressed: () => _pick(false, data),
            child: Text('تا ${formatJalaliIso('${data['to_date']}')}')),
      ]),
      if (headcount) ...[
        const Text('آمار کل و فعال در وضعیت فعلی؛ ورود و خروج در بازه انتخابی.'),
        DropdownButtonFormField<String>(
          initialValue: _group,
          decoration: const InputDecoration(labelText: 'گروه‌بندی'),
          items: const [
            DropdownMenuItem(value: 'department', child: Text('واحد سازمانی')),
            DropdownMenuItem(value: 'designation', child: Text('سمت')),
            DropdownMenuItem(value: 'status', child: Text('وضعیت همکاری')),
          ],
          onChanged: (value) {
            if (value == null) return;
            _group = value;
            _from = '${data['from_date']}'; _to = '${data['to_date']}'; _load();
          },
        ),
      ],
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        Chip(label: Text('کل: ${toPersianDigits(totals['total'] ?? 0)}')),
        if (headcount) ...[
          Chip(label: Text('فعال: ${toPersianDigits(totals['active'] ?? 0)}')),
          Chip(label: Text('ورود: ${toPersianDigits(totals['joined'] ?? 0)}')),
          Chip(label: Text('خروج: ${toPersianDigits(totals['ended'] ?? 0)}')),
        ],
      ]),
      if (rows.isEmpty) const Padding(padding: EdgeInsets.all(12),
          child: Text('رکورد مجازی در این بازه وجود ندارد.')),
      for (final row in rows) Card(child: ListTile(
        title: Text('${row[headcount ? 'label' : 'employee_name'] ?? '—'}'),
        subtitle: Text(headcount
            ? 'فعال: ${toPersianDigits(row['active'] ?? 0)}'
            : '${row['document_type'] ?? 'قرارداد'} · پایان: ${formatJalaliIso('${row['end_date']}')}'),
        trailing: headcount
            ? Text(toPersianDigits(row['count'] ?? 0))
            : Text('${row['end_date']}'.compareTo(today) < 0 ? 'منقضی' : 'سررسید'),
      )),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        TextButton(onPressed: _start <= 0 ? null : () {
          _from = '${data['from_date']}'; _to = '${data['to_date']}';
          _load(start: _start - 20);
        }, child: const Text('قبلی')),
        Text('صفحه ${toPersianDigits(_start ~/ 20 + 1)}'),
        TextButton(onPressed: data['has_more'] != true ? null : () {
          _from = '${data['from_date']}'; _to = '${data['to_date']}';
          _load(start: _start + 20);
        }, child: const Text('بعدی')),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final company = widget.repository.company;
    final FrappeApiClient client = widget.repository.client;
    return Scaffold(
      appBar: const AsoudHeader(title: 'گزارش‌های منابع انسانی', subtitle: 'اطلاعات مدیریتی دفتر'),
      body: SafeArea(child: FutureBuilder<ManagementRow>(
        future: _catalog,
        builder: (context, snapshot) {
          if (!widget.repository.isCurrent) {
            return const ErrorState(failure: FrappeClient.queueContextChanged);
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorState(failure: snapshot.error!,
              onRetry: () => setState(() => _catalog = widget.repository.load()));
          }
          final data = snapshot.data ?? {};
          if (!hasHrReports(data)) {
            return const EmptyState(icon: Icons.lock_outline,
              title: 'گزارش قابل دسترسی نیست', description: 'برای این دفتر مجوز گزارش منابع انسانی تعریف نشده است.');
          }
          final operations = _map(data['operations']);
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final row in _rows(data['reports'])) Card(child: ListTile(
              selected: row['key'] == _key,
              leading: const Icon(Icons.analytics_outlined),
              title: Text('${row['title']}'), subtitle: Text('${row['description']}'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => _select('${row['key']}'),
            )),
            if (_report != null) FutureBuilder<ManagementRow>(
              future: _report,
              builder: (context, result) {
                if (result.connectionState != ConnectionState.done) {
                  return const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()));
                }
                if (result.hasError) {
                  return Column(children: [
                    Text(failureMessage(result.error!)),
                    TextButton(onPressed: () => _load(start: _start), child: const Text('دریافت دوباره')),
                  ]);
                }
                return _details(result.data ?? {});
              },
            ),
            if (operations.values.any((value) => value == true)) ...[
              const SizedBox(height: 12),
              const Text('گزارش‌ها و پیگیری‌های موجود', style: TextStyle(fontWeight: FontWeight.w800)),
              if (operations['attendance'] == true) Card(child: ListTile(
                title: const Text('حضور، غیاب و کارکرد'), trailing: const Icon(Icons.chevron_left),
                onTap: () => _open(PersonnelAttendanceManagementPage(
                  company: company, repository: PersonnelFileRepository(client))),
              )),
              if (operations['leave'] == true) Card(child: ListTile(
                title: const Text('مانده و سوابق مرخصی'), trailing: const Icon(Icons.chevron_left),
                onTap: () => _open(HrEssentialOperationsPage(company: company,
                    section: HrEssentialSection.leave, access: const {'hr.leave_balances': true})),
              )),
              if (operations['reviews'] == true) Card(child: ListTile(
                title: const Text('بررسی گزارش کار روزانه'), trailing: const Icon(Icons.chevron_left),
                onTap: () => _open(HrEssentialOperationsPage(company: company,
                    section: HrEssentialSection.reports, access: const {'hr.report_reviews': true})),
              )),
            ],
          ]);
        },
      )),
    );
  }
}
