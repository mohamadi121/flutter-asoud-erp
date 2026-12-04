import 'package:flutter/material.dart';

import '../../../../core/utils/jalali_date.dart';
import '../../../../core/widgets/asoud_jalali_picker.dart';
import '../../form_editor/field_sheet/live_clock_time_picker.dart';
import '../../form_repository.dart';
import '../rules_engine.dart';
import '../record_links.dart' show defaultBeforeOrEqualMessage;
import '../traffic_entry_style.dart';

Widget? buildDateTimeInput({
  required BuildContext context,
  required FormMap f,
  required dynamic value,
  required String label,
  required bool required,
  FormMap? values,
  required ValueChanged<dynamic> onChanged,
  bool nextDay = false,
  ValueChanged<bool>? onNextDayChanged,
  bool compact = false,
}) {
  final type = '${f['type']}';
  if (type != 'Date' && type != 'Time' && type != 'DateTime') {
    return null;
  }

  final date = DateTime.tryParse('$value');
  final display = date == null
      ? '${value ?? 'انتخاب'}'
      : '${JalaliDate.fromDateTime(date).format()}${type == 'DateTime' ? ' ${date.hour}:${date.minute.toString().padLeft(2, '0')}' : ''}';

  return FormField<dynamic>(
    validator: (_) {
      if (required && isEmptyValue(value)) return 'انتخاب الزامی است.';
      final otherKey = '${f['after_or_equal'] ?? ''}';
      final other = values?[otherKey];
      if (type != 'Time' && otherKey.isNotEmpty && !isEmptyValue(value) && !isEmptyValue(other)) {
        final current = DateTime.tryParse('$value') ?? parseJalaliDate('$value');
        final minimum = DateTime.tryParse('$other') ?? parseJalaliDate('$other');
        if (current != null && minimum != null && current.isBefore(minimum)) {
          return '${f['after_or_equal_message'] ?? 'تاریخ پایان نباید قبل از تاریخ شروع باشد.'}';
        }
      }
      final upperKey = '${f['before_or_equal'] ?? ''}';
      final upper = values?[upperKey];
      if (type != 'Time' && upperKey.isNotEmpty && !isEmptyValue(value) && !isEmptyValue(upper)) {
        final current = DateTime.tryParse('$value') ?? parseJalaliDate('$value');
        final maximum = DateTime.tryParse('$upper') ?? parseJalaliDate('$upper');
        if (current != null && maximum != null && current.isAfter(maximum)) {
          return '${f['before_or_equal_message'] ?? defaultBeforeOrEqualMessage}';
        }
      }
      return null;
    },
    builder: (state) {
      Future<void> pick() async {
        DateTime? picked;
        if (type != 'Time') {
          picked = await showAsoudJalaliPicker(context, initialDate: date);
          if (picked == null || !context.mounted) {
            return;
          }
        }
        if (type != 'Date') {
          final timeStr = await showModalBottomSheet<String>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (ctx) => Directionality(
              textDirection: TextDirection.rtl,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: LiveClockTimePicker(
                    initialTime: type == 'Time' && value != null ? '$value' : null,
                    minuteStep: (f['minute_step'] as int?) ?? 5,
                    onConfirm: (t) => Navigator.of(ctx).pop(t),
                    onCancel: () => Navigator.of(ctx).pop(),
                  ),
                ),
              ),
            ),
          );
          if (timeStr == null) {
            return;
          }
          if (type == 'Time') {
            onChanged(timeStr);
            return;
          }
          final parts = timeStr.split(':');
          final hour = int.tryParse(toLatinDigits(parts[0])) ?? 0;
          final minute = int.tryParse(toLatinDigits(parts[1])) ?? 0;
          picked = DateTime(
            picked!.year,
            picked.month,
            picked.day,
            hour,
            minute,
          );
        }
        onChanged(
          type == 'Date'
              ? picked!.toIso8601String().substring(0, 10)
              : picked!.toIso8601String(),
        );
      }

      if (compact && type == 'Date') {
        return TrafficFieldLabel(label, child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: pick,
          child: InputDecorator(
            decoration: trafficInputDecoration().copyWith(errorText: state.errorText),
            child: Row(children: [
              const Icon(Icons.calendar_month_outlined, size: 17),
              const SizedBox(width: 8),
              Expanded(child: Text(display)),
              const Icon(Icons.keyboard_arrow_down, size: 17),
            ]),
          ),
        ));
      }
      return Material(
      color: Colors.transparent,
      child: Column(children: [ListTile(
        title: Text(label),
        subtitle: Text(state.errorText ?? display),
        trailing: const Icon(Icons.calendar_month),
        onTap: pick,
    ), if (type == 'Time' && onNextDayChanged != null)
      SwitchListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        title: const Text('روز بعد'),
        value: nextDay,
        onChanged: onNextDayChanged,
      ),]),
  );
    },
);
}
