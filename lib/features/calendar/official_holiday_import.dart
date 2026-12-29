import 'package:flutter/material.dart';

import '../../core/utils/failure_message.dart';
import '../../core/utils/jalali_date.dart';
import '../../core/widgets/asoud_jalali_picker.dart';
import 'calendar_repository.dart';

/// Human-reviewed dates only; this form does not fetch or infer official dates.
class OfficialHolidayImport extends StatefulWidget {
  const OfficialHolidayImport({required this.repository, super.key});
  final CalendarRepository repository;

  @override
  State<OfficialHolidayImport> createState() => _OfficialHolidayImportState();
}

class _OfficialHolidayImportState extends State<OfficialHolidayImport> {
  DateTime start = DateUtils.dateOnly(DateTime.now()), end = DateUtils.dateOnly(DateTime.now());
  final rows = <CalendarRow>[];
  String source = '', label = '';
  DateTime? date;
  bool reviewed = false, removals = false, busy = false;
  String? error;
  CalendarRow? preview, batch;

  Future<void> _pick(String field) async {
    final chosen = await showAsoudJalaliPicker(context,
      initialDate: field == 'start' ? start : field == 'end' ? end : date ?? start);
    if (!mounted || chosen == null) return;
    setState(() {
      if (field == 'start') start = chosen;
      if (field == 'end') end = chosen;
      if (field == 'date') date = chosen;
    });
  }

  Future<void> _submit() async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try {
      if (preview == null) {
        if (!reviewed || rows.isEmpty || end.isBefore(start) || end.difference(start).inDays > 366) {
          throw StateError('بازه معتبر، حداقل یک تعطیلی و تأیید تطبیق با منبع رسمی لازم است.');
        }
        batch = {'source_url': source.trim(), 'start': calendarDate(start), 'end': calendarDate(end),
          'days': rows.map((row) => {...row}).toList(), 'reviewed': true};
        final result = await widget.repository.importOfficial({...batch!, 'preview': true});
        if (mounted) setState(() => preview = result);
      } else {
        if ((preview!['removed'] as num? ?? 0) > 0 && !removals) {
          throw StateError('حذف تعطیلات قبلی باید صریحاً تأیید شود.');
        }
        await widget.repository.importOfficial({...batch!, 'revision': preview!['revision'],
          'confirm_removals': removals});
        if (mounted) Navigator.pop(context, true);
      }
    } catch (failure) {
      if (mounted) setState(() => error = failure is StateError ? failure.message : failureMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('ورود تعطیلات رسمی تأییدشده'),
    content: SizedBox(width: 520, child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('اطلاعات باید با منبع رسمی تطبیق داده شده باشد. این ورود، تقویم کاری و حقوق را تغییر نمی‌دهد.'),
        if (preview == null) ...[
          TextFormField(initialValue: source, enabled: !busy, decoration: const InputDecoration(labelText: 'نشانی HTTPS مرجع دانشگاه تهران'),
            onChanged: (value) => source = value),
          Wrap(spacing: 8, children: [
            TextButton(onPressed: busy ? null : () => _pick('start'), child: Text('از ${formatJalaliIso(calendarDate(start))}')),
            TextButton(onPressed: busy ? null : () => _pick('end'), child: Text('تا ${formatJalaliIso(calendarDate(end))}')),
          ]),
          for (final row in rows) ListTile(contentPadding: EdgeInsets.zero,
            title: Text('${row['title']}'), subtitle: Text(formatJalaliIso('${row['date']}')),
            trailing: IconButton(tooltip: 'حذف ردیف ورودی', icon: const Icon(Icons.close),
              onPressed: busy ? null : () => setState(() => rows.remove(row)))),
          TextButton(onPressed: busy ? null : () => _pick('date'),
            child: Text(date == null ? 'تاریخ تعطیلی' : formatJalaliIso(calendarDate(date!)))),
          TextFormField(enabled: !busy, maxLength: 140,
            decoration: const InputDecoration(labelText: 'عنوان تعطیلی'), onChanged: (value) => label = value),
          OutlinedButton(onPressed: busy ? null : () {
            if (date == null || label.trim().isEmpty || date!.isBefore(start) || date!.isAfter(end) ||
                rows.any((row) => row['date'] == calendarDate(date!))) {
              setState(() => error = 'تاریخ باید در بازه، غیرتکراری و دارای عنوان باشد.');
              return;
            }
            setState(() { rows.add({'date': calendarDate(date!), 'title': label.trim()}); error = null; });
          }, child: const Text('افزودن به ورودی')),
          CheckboxListTile(contentPadding: EdgeInsets.zero, value: reviewed,
            title: const Text('همه تاریخ‌ها با مرجع رسمی تطبیق داده شده‌اند'),
            onChanged: busy ? null : (value) => setState(() => reviewed = value == true)),
        ] else ...[
          Text('افزودن: ${toPersianDigits(preview!['added'])} · تغییر: ${toPersianDigits(preview!['updated'])} · حذف: ${toPersianDigits(preview!['removed'])}'),
          for (final row in calendarRows(preview!['changes']))
            ListTile(contentPadding: EdgeInsets.zero, title: Text(formatJalaliIso('${row['date']}')),
              subtitle: Text('${row['before'] ?? 'وجود نداشت'} ← ${row['after'] ?? 'حذف'}')),
          if ((preview!['removed'] as num? ?? 0) > 0)
            CheckboxListTile(contentPadding: EdgeInsets.zero, value: removals,
              title: const Text('حذف موارد مشخص‌شده از تعطیلات رسمی را تأیید می‌کنم'),
              onChanged: busy ? null : (value) => setState(() => removals = value == true)),
          TextButton(onPressed: busy ? null : () => setState(() { preview = null; removals = false; }),
            child: const Text('اصلاح اطلاعات و پیش‌نمایش دوباره')),
        ],
        if (error != null) Text(error!),
      ],
    ))),
    actions: [
      TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('انصراف')),
      FilledButton(onPressed: busy ? null : _submit,
        child: Text(busy ? 'در حال بررسی…' : preview == null ? 'پیش‌نمایش تغییرات' : 'تأیید و ثبت')),
    ],
  );
}
