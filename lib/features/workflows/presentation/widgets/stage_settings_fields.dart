import 'package:flutter/material.dart';

import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/persian_format.dart';
import 'stage_pickers.dart';

const stageDeadlineUnits = {'Minute': 'دقیقه', 'Hour': 'ساعت', 'Day': 'روز'};
const stageReadOnly = 'Read Only';
const stageEdit = 'Edit';
const stageLimitedEdit = 'Limited Edit';
const stageLimitedEditNotice =
    'این مرحله تنظیم قدیمی «ویرایش محدود» دارد و تا انتخاب شما تغییر نمی‌کند.';

int? parseStageDuration(String value) => int.tryParse(toLatinDigits(value.trim()));

Map<String, dynamic> stageDeadlineSettings({
  required bool enabled,
  required int? duration,
  required String unit,
  required int? reminderMinutes,
  required Set<String> escalationRoles,
  required bool reassign,
}) => {
  'deadline_value': enabled ? duration : 0,
  'deadline_unit': unit,
  'reminder_before_minutes': enabled ? reminderMinutes : 0,
  'escalation_roles': enabled ? escalationRoles.toList() : const <String>[],
  'reassign_on_overdue': enabled && reassign,
};

class StageRoleChips extends StatelessWidget {
  const StageRoleChips({required this.roles, required this.selected,
    required this.onChanged, this.spacing = 7, this.keyPrefix,
    this.fontSize = 11, super.key});

  final List<String> roles;
  final Set<String> selected;
  final void Function(String, bool) onChanged;
  final double spacing, fontSize;
  final String? keyPrefix;

  @override
  Widget build(BuildContext context) {
    final visible = roles.where((role) => role != 'Administrator').toList();
    if (visible.isEmpty) {
      return Text('نقشی از سرور دریافت نشده است.',
          style: TextStyle(fontSize: fontSize, color: AsoudColors.warning));
    }
    return Wrap(spacing: spacing, runSpacing: spacing, children: [
      for (final role in visible)
        FilterChip(
          key: keyPrefix == null ? null : ValueKey('$keyPrefix-$role'),
          label: Text(roleLabel(role), style: TextStyle(fontSize: fontSize)),
          selected: selected.contains(role),
          onSelected: (checked) => onChanged(role, checked),
        ),
    ]);
  }
}
