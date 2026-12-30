import 'package:flutter/material.dart';

import '../../core/utils/jalali_date.dart';
import '../../core/utils/failure_message.dart';
import '../../core/widgets/asoud_jalali_picker.dart';
import '../../core/widgets/asoud_ui.dart';
import '../../core/widgets/states.dart';
import 'calendar_repository.dart';
import 'calendar_scope_guard.dart';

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
  int _targetStart = 0;
  bool _busy = false;
  late Future<CalendarRow> _future = _load();

  Future<CalendarRow> _load() =>
      widget.repository.workHolidays(_from, _to, holidayList: _list, targetStart: _targetStart);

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

  Future<void> _manage(CalendarRow data) async {
    if (_targetStart != 0) {
      try { data = await widget.repository.workHolidays(_from, _to, holidayList: _list); }
      catch (e) { if (mounted) _message(e); return; }
      if (!mounted) return;
    }
    final changed = await showDialog<bool>(context: context, barrierDismissible: false,
      builder: (_) => CalendarScopeGuard(repository: widget.repository, child: _WorkingCalendarAssignment(repository: widget.repository, data: data)));
    if (changed == true && mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) => CalendarScopeGuard(repository: widget.repository, child: Scaffold(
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
        final selected = data['selected']?.toString();
        final rows = calendarRows(data['rows']);
        return ListView(padding: const EdgeInsets.all(16), children: [
          if (data['can_manage'] == true) FilledButton.icon(onPressed: _busy ? null : () => _manage(data),
            icon: const Icon(Icons.edit_calendar), label: const Text('ساخت یا تخصیص تقویم کاری')),
          if (lists.isEmpty) const Text('تقویم کاری متصل نیست؛ یک تقویم بسازید و با پیش‌نمایش تخصیص دهید.'),
          if (lists.isNotEmpty) DropdownButtonFormField<String>(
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
          if (calendarRows(data['effective_calendars']).isNotEmpty) ...[
            const Text('تقویم مؤثر امروز پرسنل؛ اولویت شیفت، پرسنل، دفتر'),
            for (final employee in calendarRows(data['effective_calendars'])) ListTile(
              title: Text('${employee['employee_name']}'),
              subtitle: Text('${employee['holiday_list'] ?? employee['state']} · ${employee['source']}')),
          ],
          if (_targetStart > 0 || data['target_next_cursor'] != null) Wrap(children: [
            TextButton(onPressed: _busy || _targetStart == 0 ? null : () => setState(() { _targetStart -= 50; _future = _load(); }), child: const Text('پرسنل قبلی')),
            TextButton(onPressed: _busy || data['target_next_cursor'] == null ? null : () => setState(() { _targetStart = int.parse('${data['target_next_cursor']}'); _future = _load(); }), child: const Text('پرسنل بعدی')),
          ]),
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
  ));
}


class _WorkingCalendarAssignment extends StatefulWidget {
  const _WorkingCalendarAssignment({required this.repository, required this.data});
  final CalendarRepository repository;
  final CalendarRow data;
  @override
  State<_WorkingCalendarAssignment> createState() => _WorkingCalendarAssignmentState();
}

class _WorkingCalendarAssignmentState extends State<_WorkingCalendarAssignment> {
  bool create = true, busy = false;
  String name = '', dayLabel = '';
  final customDays = <CalendarRow>[];
  DateTime? customDate;
  bool workingDay = false;
  String? list;
  int? target;
  DateTime first = DateTime.now(), last = DateTime.now().add(const Duration(days: 365));
  final weekdays = <int>{4};
  CalendarRow? preview, batch;
  String? error;
  late final targets = calendarRows(widget.data['assignment_targets']);
  late String? nextTargets = widget.data['target_next_cursor']?.toString();
  Future<void> _moreTargets() async {
    if (busy || nextTargets == null) return;
    setState(() { busy = true; error = null; });
    try {
      final result = await widget.repository.workHolidays(DateTime.now(), DateTime.now(), targetStart: int.parse(nextTargets!));
      if (mounted) {
        setState(() {
          targets.addAll(calendarRows(result['assignment_targets']));
          nextTargets = result['target_next_cursor']?.toString();
        });
      }
    } catch (e) { if (mounted) setState(() => error = failureMessage(e)); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> _pick(bool start) async {
    final date = await showAsoudJalaliPicker(context, initialDate: start ? first : last);
    if (mounted && date != null) {
      setState(() {
        if (start) {
          first = date;
        } else {
          last = date;
        }
      });
    }
  }
  Future<void> _submit() async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try {
      if (preview == null) {
        if (target == null || target! >= targets.length) throw StateError('مقصد انتساب را انتخاب کنید.');
        final selected = targets[target!];

        batch = {'create': create, 'name': name.trim(), 'holiday_list': list,
          'from_date': calendarDate(first), 'to_date': calendarDate(last), 'weekdays': weekdays.toList(), 'days': customDays.map((row) => {...row}).toList(),
          'target_type': selected['type'], 'target': selected['name']};
        final result = await widget.repository.manageWorkCalendar({...batch!, 'preview': true});
        if (mounted) setState(() => preview = result);
      } else {
        await widget.repository.manageWorkCalendar({...batch!, 'revision': preview!['revision']});
        if (mounted) Navigator.pop(context, true);
      }
    } catch (e) { if (mounted) setState(() => error = e is StateError ? e.message : failureMessage(e)); }
    finally { if (mounted) setState(() => busy = false); }
  }
  @override
  Widget build(BuildContext context) => PopScope(canPop: !busy, child: AlertDialog(
    title: const Text('ساخت و تخصیص تقویم کاری بومی'),
    content: SizedBox(width: 520, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('اولویت تقویم شیفت، سپس پرسنل و سپس دفتر حفظ می‌شود. سوابق گذشته و دوره پردازش‌شده قابل تغییر نیستند.'),
      if (preview == null) ...[
        SwitchListTile(value: create, title: const Text('ساخت تقویم جدید'), onChanged: busy ? null : (value) => setState(() => create = value)),
        if (create) ...[
          TextFormField(enabled: !busy, decoration: const InputDecoration(labelText: 'نام تقویم'), onChanged: (value) => name = value),
          Wrap(children: [TextButton(onPressed: busy ? null : () => _pick(true), child: Text('از ${formatJalaliIso(calendarDate(first))}')),
            TextButton(onPressed: busy ? null : () => _pick(false), child: Text('تا ${formatJalaliIso(calendarDate(last))}'))]),
          Wrap(children: [for (final entry in const {5: 'شنبه', 6: 'یکشنبه', 0: 'دوشنبه', 1: 'سه‌شنبه', 2: 'چهارشنبه', 3: 'پنجشنبه', 4: 'جمعه'}.entries)
            FilterChip(label: Text(entry.value), selected: weekdays.contains(entry.key), onSelected: busy ? null : (value) => setState(() { if (value) { weekdays.add(entry.key); } else { weekdays.remove(entry.key); } }))]),
          TextButton(onPressed: busy ? null : () async {
            final date = await showAsoudJalaliPicker(context, initialDate: customDate ?? first);
            if (mounted && date != null) setState(() => customDate = date);
          }, child: Text(customDate == null ? 'تاریخ روز اختصاصی' : formatJalaliIso(calendarDate(customDate!)))),
          TextFormField(enabled: !busy, decoration: const InputDecoration(labelText: 'عنوان روز اختصاصی'), onChanged: (value) => dayLabel = value),
          SwitchListTile(value: workingDay, title: const Text('روز کاری استثنایی (حذف تعطیلی این روز)'),
            onChanged: busy ? null : (value) => setState(() => workingDay = value)),
          OutlinedButton(onPressed: busy ? null : () {
            if (customDate == null || (!workingDay && dayLabel.trim().isEmpty)) {
              setState(() => error = 'تاریخ و عنوان روز اختصاصی را وارد کنید.'); return;
            }
            setState(() {
              customDays.removeWhere((row) => row['date'] == calendarDate(customDate!));
              customDays.add({'date': calendarDate(customDate!), 'description': dayLabel.trim(), 'working': workingDay});
            });
          }, child: const Text('افزودن روز اختصاصی')),
          for (final row in customDays) ListTile(title: Text(row['working'] == true ? 'روز کاری استثنایی' : '${row['description']}'),
            subtitle: Text(formatJalaliIso('${row['date']}')),
            trailing: IconButton(tooltip: 'حذف روز اختصاصی', onPressed: busy ? null : () => setState(() => customDays.remove(row)), icon: const Icon(Icons.close))),
        ] else DropdownButtonFormField<String>(initialValue: list, isExpanded: true, decoration: const InputDecoration(labelText: 'تقویم موجود'),
          items: [for (final row in calendarRows(widget.data['lists'])) DropdownMenuItem(value: '${row['name']}', child: Text('${row['name']}', overflow: TextOverflow.ellipsis))],
          onChanged: busy ? null : (value) => setState(() => list = value)),
        DropdownButtonFormField<int>(initialValue: target, isExpanded: true, decoration: const InputDecoration(labelText: 'مقصد انتساب'),
          items: [for (final entry in targets.asMap().entries)
            DropdownMenuItem(value: entry.key, child: Text('${const {'Company': 'دفتر', 'Employee': 'پرسنل', 'Shift Type': 'شیفت', 'Department': 'کل واحد'}[entry.value['type']]}: ${entry.value['title']}', overflow: TextOverflow.ellipsis))],
          onChanged: busy ? null : (value) => setState(() => target = value)),
        if (nextTargets != null) TextButton(onPressed: busy ? null : _moreTargets, child: const Text('دریافت مقصدهای بیشتر')),
      ] else ...[
        Text('تعداد مقصد: ${toPersianDigits(preview!['target_count'])}، پرسنل با تغییر برنامه: ${toPersianDigits(preview!['employee_count'])}، روزهای تغییر: ${toPersianDigits(preview!['changed_days'])}'),
        TextButton(onPressed: busy ? null : () => setState(() => preview = null), child: const Text('اصلاح و پیش‌نمایش دوباره')),
      ],
      if (error != null) Text(error!), if (busy) const LinearProgressIndicator(),
    ]))), actions: [TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('انصراف')),
      FilledButton(onPressed: busy ? null : _submit, child: Text(preview == null ? 'پیش‌نمایش آثار' : 'تأیید و ثبت'))],
  ));
}
