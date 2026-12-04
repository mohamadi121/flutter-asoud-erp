import 'package:flutter/material.dart';

import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../form_repository.dart';
import 'traffic_entry_style.dart';

class ScheduleField extends StatefulWidget {
  const ScheduleField({
    required this.field,
    required this.values,
    required this.repository,
    this.formName,
    this.compact = false,
    super.key,
  });

  final FormMap field;
  final FormMap values;
  final FormRepository repository;
  final String? formName;
  final bool compact;

  @override
  State<ScheduleField> createState() => _ScheduleFieldState();
}

class _ScheduleFieldState extends State<ScheduleField> {
  List<FormMap>? rows;
  Object? error;
  String signature = '';
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant ScheduleField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _reload();
  }

  void _reload() {
    final employeeKey = '${widget.field['schedule_of'] ?? 'self'}';
    final employee = employeeKey == 'self' ? null : '${widget.values[employeeKey] ?? ''}';
    final from = '${widget.values[widget.field['from_field']] ?? ''}';
    final to = '${widget.values[widget.field['to_field']] ?? ''}';
    final next = '$employee|$from|$to';
    if (next == signature) return;
    signature = next;
    rows = null;
    error = null;
    _ready = from.isNotEmpty && to.isNotEmpty &&
        (employeeKey == 'self' || employee!.isNotEmpty);
    if (!_ready) {
      setState(() {});
      return;
    }
    widget.repository.employeeSchedule(
      fromDate: from,
      toDate: to,
      employee: employee,
      form: widget.formName,
      field: employeeKey == 'self' ? null : employeeKey,
    ).then((value) {
      if (!mounted || signature != next) return;
      setState(() => rows = value);
    }).catchError((Object value) {
      if (!mounted || signature != next) return;
      setState(() => error = value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final self = widget.field['schedule_of'] == 'self';
    final label = self && widget.compact ? 'شیفت فعلی' : '${widget.field['label'] ?? 'برنامه شیفت'}';
    if (!_ready) {
      return _card(label, Text(self && widget.compact
          ? 'پس از انتخاب تاریخ، برنامهٔ واقعی شیفت دریافت می‌شود.'
          : 'برای نمایش برنامه، کارمند و تاریخ را انتخاب کنید.'));
    }
    if (error != null) {
      return _card(label, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(failureMessage(error!)),
        TextButton(onPressed: () { signature = ''; _reload(); }, child: const Text('تلاش دوباره')),
      ]));
    }
    if (rows == null) return _card(label, const Center(child: CircularProgressIndicator()));
    if (rows!.isEmpty) return _card(label, const Text('برنامه‌ای برای این بازه ثبت نشده است.'));
    return _card(label, Column(children: [
      for (final row in rows!)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Expanded(child: Text('${row['date_label'] ?? formatJalaliIso('${row['date']}')}')),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: Text('${row['shift_type'] ?? row['source_label'] ?? 'بدون برنامه'}')),
            if (shiftClockLabel(row['start_time']).isNotEmpty &&
                shiftClockLabel(row['end_time']).isNotEmpty)
              Flexible(child: Text('${shiftClockLabel(row['start_time'])} تا ${shiftClockLabel(row['end_time'])}', textDirection: TextDirection.rtl)),
          ]),
        ),
    ]));
  }

  Widget _card(String label, Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: widget.compact ? const Color(0xFFEAF2FD) : null,
      border: Border.all(color: const Color(0xFFE2E8F2)),
      borderRadius: BorderRadius.circular(widget.compact ? 6 : 10),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      child,
    ]),
  );
}
