import 'package:flutter/material.dart';

import '../../core/utils/jalali_date.dart';
import '../../core/utils/failure_message.dart';
import '../../core/widgets/asoud_jalali_picker.dart';
import '../../core/widgets/asoud_ui.dart';
import '../../core/widgets/states.dart';
import 'calendar_repository.dart';

class WorkingCalendarPage extends StatefulWidget {
  const WorkingCalendarPage({required this.repository, super.key});
  final CalendarRepository repository;

  @override
  State<WorkingCalendarPage> createState() => _WorkingCalendarPageState();
}

class _WorkingCalendarPageState extends State<WorkingCalendarPage> {
  DateTime _from = DateTime.now();
  DateTime _to = DateTime.now().add(const Duration(days: 30));
  String? _list;
  bool _busy = false;
  late Future<CalendarRow> _future = _load();

  Future<CalendarRow> _load() =>
      widget.repository.workHolidays(_from, _to, holidayList: _list);

  void _refresh() => setState(() => _future = _load());

  void _message(Object failure) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(failureMessage(failure))));

  Future<void> _pick(bool start) async {
    final date = await showAsoudJalaliPicker(context,
        initialDate: start ? _from : _to);
    if (!mounted || date == null) return;
    final from = start ? date : _from;
    final to = start ? _to : date;
    if (calendarDate(from).compareTo(calendarDate(to)) > 0 ||
        to.difference(from).inDays > 62) {
      _message('بازه باید معتبر و حداکثر ۶۳ روز باشد.');
      return;
    }
    setState(() { _from = from; _to = to; _future = _load(); });
  }

  bool _editable(CalendarRow data, String date) =>
      data['can_write'] == true &&
      data['today'] is String && date.compareTo(data['today'] as String) > 0 &&
      data['from_date'] is String && date.compareTo(data['from_date'] as String) >= 0 &&
      data['to_date'] is String && date.compareTo(data['to_date'] as String) <= 0;

  Future<void> _change(CalendarRow data, {CalendarRow? row, bool remove = false}) async {
    if (_busy || data['can_write'] != true) return;
    setState(() => _busy = true);
    try {
      await _changeDetails(data, row: row, remove: remove);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeDetails(CalendarRow data, {CalendarRow? row, bool remove = false}) async {
    final date = row == null
        ? await showAsoudJalaliPicker(context,
            initialDate: DateTime.tryParse('${data['today']}')?.add(const Duration(days: 1)),
            title: 'تاریخ تعطیلی کاری')
        : DateTime.tryParse('${row['date']}');
    if (!mounted || date == null) return;
    final value = calendarDate(date);
    if (!_editable(data, value) || row?['weekly_off'] == true) {
      _message('تنها روزهای آینده در دوره معتبر تقویم قابل تغییر هستند.');
      return;
    }
    if (!remove && row == null &&
        calendarRows(data['rows']).any((item) => item['date'] == value)) {
      _message('این روز قبلاً ثبت شده است؛ از عملیات همان ردیف استفاده کنید.');
      return;
    }
    if (value.compareTo(calendarDate(_from)) < 0 ||
        value.compareTo(calendarDate(_to)) > 0) {
      _message('ابتدا بازه نمایش را به تاریخ موردنظر تغییر دهید.');
      return;
    }
    var description = (row?['description'] ?? '').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(remove ? 'حذف تعطیلی کاری' : 'ثبت تعطیلی کاری'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('این تغییر بر برنامه کاری واقعی آینده اثر دارد: ${formatJalaliIso(value)}'),
          if (!remove) TextFormField(
            initialValue: description, maxLength: 140,
            decoration: const InputDecoration(labelText: 'عنوان تعطیلی'),
            onChanged: (text) => description = text,
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('تأیید')),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    if (!remove && description.trim().isEmpty) {
      _message('عنوان تعطیلی را وارد کنید.');
      return;
    }
    setState(() => _busy = true);
    try {
      final preview = await widget.repository.previewWorkHoliday(
        holidayList: '${data['selected']}', date: value, version: '${data['version']}',
        description: description.trim(), remove: remove,
      );
      if (!mounted) return;
      final approved = await showDialog<bool>(context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('اثر تغییر تقویم کاری'),
          content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${preview['holiday_list']} · ${formatJalaliIso(value)}'),
              Text('دفتر: ${preview['company']}'),
              Text('قبل: ${preview['was_holiday'] == true ? preview['before'] : 'روز کاری'}'),
              Text('بعد: ${preview['is_holiday'] == true ? preview['after'] : 'روز کاری'}'),
              Text('پرسنل تحت تأثیر: ${toPersianDigits(preview['employee_count'])}'),
              for (final employee in calendarRows(preview['employees']))
                Text('${employee['employee_name'] ?? 'پرسنل منتسب'}'),
              Text('شیفت‌های مرتبط: ${toPersianDigits(preview['shift_count'])}'),
              for (final shift in calendarRows(preview['shifts'])) Text('${shift['name']}'),
              const Text('حضور و مرخصی قطعی بررسی شد. محاسبات تاریخی بازنویسی نمی‌شود.'),
            ],
          ))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('تأیید و ثبت')),
          ],
        ));
      if (!mounted || approved != true) return;
      await widget.repository.saveWorkHoliday(
        holidayList: '${data['selected']}', date: value, version: '${data['version']}',
        description: description.trim(), remove: remove, revision: '${preview['revision']}',
      );
      if (mounted) {
        _refresh();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تقویم کاری به‌روز شد.')));
      }
    } catch (failure) {
      if (mounted) { _message(failure); _refresh(); }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AsoudHeader(title: 'تقویم کاری', subtitle: 'تعطیلات مؤثر بر برنامه شیفت'),
    body: SafeArea(child: FutureBuilder<CalendarRow>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) return ErrorState(failure: snapshot.error!, onRetry: _refresh);
        final data = snapshot.data ?? {};
        final lists = calendarRows(data['lists']);
        if (lists.isEmpty) {
          return const EmptyState(icon: Icons.calendar_month_outlined,
          title: 'تقویم کاری متصل نیست',
          description: 'ابتدا تقویم تعطیلات بومی را به دفتر، پرسنل یا شیفت در ERPNext متصل کنید.');
        }
        final selected = data['selected']?.toString();
        final rows = calendarRows(data['rows']);
        return ListView(padding: const EdgeInsets.all(16), children: [
          DropdownButtonFormField<String>(
            key: ValueKey(selected),
            initialValue: selected,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'تقویم بومی'),
            items: [for (final item in lists) DropdownMenuItem(
              value: '${item['name']}', child: Text('${item['name']}${item['default'] == true ? ' (پیش‌فرض دفتر)' : ''}', overflow: TextOverflow.ellipsis))],
            onChanged: _busy ? null : (value) => setState(() {
              _list = value; _future = _load();
            }),
          ),
          const SizedBox(height: 8),
          Text('دوره معتبر: ${formatJalaliIso('${data['from_date'] ?? ''}')} تا ${formatJalaliIso('${data['to_date'] ?? ''}')}'),
          if (data['can_write'] != true)
            Text(data['shared'] == true
              ? 'تقویم مشترک است و تنها برای مشاهده در دسترس است.'
              : 'مجوز ویرایش این تقویم تعریف نشده است.'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton(onPressed: _busy ? null : () => _pick(true),
              child: Text('از ${formatJalaliIso(calendarDate(_from))}')),
            OutlinedButton(onPressed: _busy ? null : () => _pick(false),
              child: Text('تا ${formatJalaliIso(calendarDate(_to))}')),
            if (data['can_write'] == true) FilledButton.icon(
              onPressed: _busy ? null : () => _change(data),
              icon: const Icon(Icons.add), label: const Text('ثبت تعطیلی کاری')),
          ]),
          const SizedBox(height: 8),
          if (rows.isEmpty) const Text('در این بازه تعطیلی ثبت نشده است.'),
          for (final row in rows) Card(child: ListTile(
            title: Text('${row['description'] ?? ''}'),
            subtitle: Text('${formatJalaliIso('${row['date']}')}${row['weekly_off'] == true ? ' · تعطیل هفتگی' : ''}'),
            trailing: _editable(data, '${row['date']}') && row['weekly_off'] != true
              ? PopupMenuButton<String>(
                enabled: !_busy,
                onSelected: (action) => _change(data, row: row, remove: action == 'remove'),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('ویرایش عنوان')),
                  PopupMenuItem(value: 'remove', child: Text('حذف تعطیلی')),
                ]) : null,
          )),
        ]);
      },
    )),
  );
}
