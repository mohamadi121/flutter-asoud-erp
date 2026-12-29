import 'package:flutter/material.dart';

import '../../form_repository.dart';
import '../schema_migration.dart';
import '../traffic_entry_style.dart';

Widget? buildChoiceInput({
  required BuildContext context,
  required FormMap f,
  required dynamic value,
  required String label,
  required bool required,
  required ValueChanged<dynamic> onChanged,
  bool compact = false,
  bool segmented = false,
}) {
  final type = '${f['type']}';
  final key = '${f['key']}';

  if (type == 'Checkbox') {
    return CheckboxListTile(
      title: Text(label),
      value: value == true,
      onChanged: (checked) => onChanged(checked ?? false),
    );
  }
  if (type == 'Boolean') {
    // Material keeps the tile's ink visible inside a coloured section card.
    return Material(
      color: Colors.transparent,
      child: SwitchListTile(
        title: Text(label),
        value: value == true,
        onChanged: onChanged,
      ),
    );
  }
  if (type == 'Select') {
    final options = choiceOptions(f);
    final selectedId = choiceOptionId(f, value) ?? '$value';
    final selectedExists = options.any((option) => option['id'] == selectedId);
    if (segmented && (options.length == 2 || options.length == 3) &&
        (value == null || selectedExists)) {
      return FormField<String>(
        validator: (_) =>
            required && !selectedExists ? 'انتخاب الزامی است.' : null,
        builder: (state) => TrafficFieldLabel(label, child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              for (final option in options)
                Expanded(child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    label: Center(child: Text('${option['label']}')),
                    showCheckmark: false,
                    selected: option['id'] == selectedId,
                    selectedColor: trafficPanelMuted,
                    onSelected: (selected) {
                      if (!selected) return;
                      final id = '${option['id']}';
                      state.didChange(id);
                      onChanged(id);
                    },
                  ),
                )),
            ]),
            if (state.hasError)
              Text(state.errorText!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        )),
      );
    }
    if (f['style'] == 'radio') {
      return FormField<String>(
        initialValue: value is String ? selectedId : null,
        validator: (v) => required && v == null ? 'انتخاب الزامی است.' : null,
        builder: (state) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            RadioGroup<String>(
              groupValue: selectedId,
              onChanged: (id) {
                state.didChange(id);
                onChanged(id);
              },
              child: Column(children: [
                for (final option in options)
                  Material(
                    type: MaterialType.transparency,
                    child: RadioListTile<String>(
                      dense: compact,
                      visualDensity: compact ? VisualDensity.compact : null,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${option['label']}'),
                      value: '${option['id']}',
                    ),
                  ),
              ]),
            ),
            if (state.hasError)
              Text(state.errorText!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
      );
    }
    final dropdown = DropdownButtonFormField<String>(
      key: ValueKey('$key:$value'),
      initialValue: value is String ? selectedId : null,
      isExpanded: true,
      decoration: compact
          ? trafficInputDecoration(hint: 'انتخاب')
          : InputDecoration(labelText: label),
      items: [
        if (value != null && !selectedExists)
          DropdownMenuItem(
            value: selectedId,
            child: const Text(deletedChoiceOptionLabel),
          ),
        ...options.map(
            (option) => DropdownMenuItem(
              value: '${option['id']}',
              child: Text('${option['label']}'),
            ),
          ),
      ],
      onChanged: onChanged,
      validator: (v) => required && v == null ? 'انتخاب الزامی است.' : null,
    );
    return compact ? TrafficFieldLabel(label, child: dropdown) : dropdown;
  }
  if (type == 'MultiSelect') {
    final selected = (value is List ? value : const [])
        .map((item) => choiceOptionId(f, item) ?? item)
        .toList();
    final options = choiceOptions(f);
    final knownIds = options.map((option) => option['id']).toSet();
    return FormField<List>(
      initialValue: selected,
      validator: (_) {
        final minimum = (f['min_selected'] as num?)?.toInt() ?? 0;
        final maximum = (f['max_selected'] as num?)?.toInt() ?? options.length;
        if (required && selected.isEmpty) return 'انتخاب الزامی است.';
        if (selected.length < minimum || selected.length > maximum) return 'تعداد انتخاب‌ها مجاز نیست.';
        if (selected.toSet().length != selected.length || selected.any((id) => !knownIds.contains(id))) return 'انتخاب معتبر نیست.';
        return null;
      },
      builder: (state) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          Wrap(
            spacing: 6,
            children: [
              for (final option in options)
                FilterChip(
                  label: Text('${option['label']}'),
                  selected: selected.contains(option['id']),
                  onSelected: (active) {
                    final maximum = (f['max_selected'] as num?)?.toInt() ?? options.length;
                    if (active && selected.length >= maximum) return;
                    active ? selected.add(option['id']) : selected.remove(option['id']);
                    state.didChange(List.of(selected));
                    onChanged(List.of(selected));
                  },
                ),
              for (final id in selected.where((id) => !knownIds.contains(id)))
                FilterChip(
                  label: const Text(deletedChoiceOptionLabel),
                  selected: true,
                  onSelected: (active) {
                    if (!active) {
                      selected.remove(id);
                      state.didChange(List.of(selected));
                      onChanged(List.of(selected));
                    }
                  },
                ),
            ],
          ),
          if (state.hasError)
            Text(
              state.errorText!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
  }
  return null;
}
