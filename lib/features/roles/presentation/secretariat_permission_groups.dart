part of 'access_profiles_page.dart';

class ActionPermissionRequest {
  String? _payload, _key;

  String forPayload(AccessMap payload) {
    final fingerprint = jsonEncode(payload);
    if (_payload != fingerprint) {
      _payload = fingerprint;
      final random = Random.secure();
      _key = List.generate(
              16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
          .join();
    }
    return _key!;
  }
}

Set<String> actionPermissionKeys(Object? value) =>
    value is List ? value.whereType<String>().toSet() : {};

/// Site-only operations describe the designated administrator. They cannot
/// be copied into an ordinary template, a user's grants or a workbook.
List<AccessMap> visibleActionGroups(Object? groups, {bool siteAdmin = false}) =>
    accessRows(groups).where((group) => siteAdmin || group['site_only'] != true).toList();

String _actionLabel(AccessMap row, String key) {
  final title = '${row['title'] ?? 'عملیات تخصصی'}';
  if (actionPermissionKeys(row['action_keys']).length > 1) {
    if (key.endsWith('.receive')) return '$title — دریافت';
    if (key.endsWith('.send')) return '$title — ارسال';
  }
  return title;
}

String _fullLabel(AccessMap group, AccessMap row, String key) {
  final title = _actionLabel(row, key);
  final subject = '${group['title'] ?? ''}';
  if (key.startsWith('form.') && '${group['key']}'.startsWith('form.')) {
    if (title.contains(' · ')) return title;
    return subject.endsWith(title) ? subject : '$subject · $title';
  }
  if (group['module'] != null && subject.isNotEmpty && subject != title) {
    return '$subject · $title';
  }
  return title;
}

Map<String, String> actionPermissionLabels(List<AccessMap> groups) => {
      for (final group in groups)
        for (final row in accessRows(group['permissions']))
          for (final key in actionPermissionKeys(row['action_keys']))
            key: _fullLabel(group, row, key),
    };

Map<String, AccessMap> permissionRows(List<AccessMap> groups) => {
  for (final group in groups)
    for (final row in accessRows(group['permissions']))
      for (final key in actionPermissionKeys(row['action_keys'])) key: row,
};

bool mayAddAction(AccessMap? row) =>
    row?['editable'] == true && row?['grantable'] == true && row?['operational'] != false;

Set<String> _dependencies(String key, AccessMap row, Map<String, AccessMap> rows) {
  final result = <String>{...actionPermissionKeys(row['requires'])};
  if (key.startsWith('form.') && key.endsWith('.submit')) {
    final read = key.replaceFirst(RegExp(r'\.submit$'), '.read');
    if (rows.containsKey(read)) result.add(read);
  }
  return result;
}

/// Resolve the whole change in memory. An unavailable prerequisite must leave
/// both the document matrix and the action selection untouched.
String? changeActionSelection(
    String key, bool checked, List<AccessMap> groups, Set<String> selected,
    List<AccessMap> catalog, Map<String, List<String>> grants) {
  final rows = permissionRows(groups);
  const unavailable = 'یکی از مجوزهای لازم قابل واگذاری نیست. مجوزهای این دفتر را بررسی کنید.';
  if (!checked) {
    if (rows[key]?['revocable'] != true && !mayAddAction(rows[key])) return unavailable;
    for (final action in selected) {
      final owner = rows[action];
      if (owner != null && _dependencies(action, owner, rows).contains(key)) {
        return 'ابتدا مجوز وابسته «${actionPermissionLabels(groups)[action]}» را بردارید.';
      }
    }
    selected.remove(key);
    return null;
  }

  final toGrant = <String>{};
  final native = <String, Set<String>>{};
  final definitions = {for (final entry in catalog) entry['doctype']: entry};
  final pending = [key];
  while (pending.isNotEmpty) {
    final action = pending.removeLast();
    if (!toGrant.add(action)) continue;
    final row = rows[action];
    if (row == null || row['operational'] == false ||
        (!selected.contains(action) && !mayAddAction(row))) {
      return unavailable;
    }
    pending.addAll(_dependencies(action, row, rows));
    for (final entry in accessGrants(row['requires_grants']).entries) {
      final doc = definitions[entry.key];
      if (doc == null || doc['inactive'] == true) return unavailable;
      final allowed = actionPermissionKeys(doc['editable_actions'] ?? doc['actions']);
      final needed = {'read', ...entry.value};
      if (!needed.every((a) => allowed.contains(a) || grants[entry.key]?.contains(a) == true)) {
        return unavailable;
      }
      native.putIfAbsent(entry.key, () => <String>{}).addAll(needed);
    }
  }
  selected.addAll(toGrant);
  for (final entry in native.entries) {
    grants[entry.key] = {...?grants[entry.key], ...entry.value}.toList();
  }
  return null;
}

void updateActionSelection(
    BuildContext context, String key, bool checked,
    List<AccessMap> groups, Set<String> selected, List<AccessMap> catalog,
    Map<String, List<String>> grants, VoidCallback onChanged) {
  final error = changeActionSelection(key, checked, groups, selected, catalog, grants);
  if (error == null) {
    onChanged();
  } else {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }
}

class SecretariatPermissionGroups extends StatelessWidget {
  const SecretariatPermissionGroups(
      {required this.groups,
      this.selected = const {},
      this.embedded = false,
      this.onChanged,
      super.key});

  final List<AccessMap> groups;
  final Set<String> selected;
  final bool embedded;
  final void Function(String, bool)? onChanged;

  static const _style = <String, (IconData, Color)>{
    'management': (Icons.settings_outlined, Color(0xff2376cb)),
    'access': (Icons.visibility_outlined, Color(0xff8055be)),
    'operations': (Icons.approval_outlined, Color(0xff16865e)),
    'oversight': (Icons.verified_user_outlined, Color(0xffb58236)),
  };

  List<(String, String?)> _rows(AccessMap group) {
    final permissions = group['permissions'];
    if (permissions is List) {
      return [
        for (final row in permissions)
          if (row
              case {'title': final String title, 'status': final String status})
            (title, status),
      ];
    }
    return [
      for (final item in (group['items'] as List? ?? []))
        if (item is String) (item, null),
    ];
  }

  String _summary(AccessMap group) {
    if (group['site_only'] == true) {
      final active = accessRows(group['permissions']).where((row) =>
          actionPermissionKeys(row['action_keys']).any(selected.contains)).length;
      return '${toPersianDigits(active)} مجوز ویژه مدیر کل سیستم · فقط مشاهده';
    }
    final rows = accessRows(group['permissions'])
        .where((row) => row['grantable'] == true && row['operational'] != false);
    if (rows.isEmpty) {
      return '${toPersianDigits(_rows(group).length)} عنوان · ${group['status'] ?? 'غیرعملیاتی'}';
    }
    final assigned = rows
        .where((r) =>
            actionPermissionKeys(r['action_keys']).any(selected.contains))
        .length;
    return '${toPersianDigits(assigned)} از ${toPersianDigits(rows.length)} عنوان قابل تخصیص';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!embedded)
            const Padding(
              padding: EdgeInsetsDirectional.fromSTEB(4, 0, 4, 6),
              child: Text('مجوزهای تخصصی و فرم‌ها',
                  style: TextStyle(
                      color: Color(0xff173453), fontWeight: FontWeight.w800)),
            ),
          for (final group in groups) _groupCard(group),
        ],
      ),
    );
  }

  Widget _groupCard(AccessMap group) {
    final (icon, color) = _style[group['group'] ?? group['key']] ??
        (Icons.verified_user_outlined, AsoudColors.primary);
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: Color(0xffdfe6ef)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ExpansionTile(
        key: ValueKey('secretariat-permissions-${group['key']}'),
        leading: Icon(icon, color: color),
        title: Text('${group['title']}',
            style: const TextStyle(
                color: Color(0xff173453),
                fontWeight: FontWeight.w700,
                fontSize: 13)),
        subtitle: Text(_summary(group),
            style: const TextStyle(fontSize: 11)),
        children: [
          if (group['permissions'] is! List)
            for (final (title, status) in _rows(group))
              ListTile(
                dense: true,
                title: Text(title),
                subtitle: status == null ? null : Text(status),
                trailing: const Icon(Icons.lock_outline, size: 16),
              ),
          for (final row in accessRows(group['permissions']))
            if ((row['grantable'] == true && row['operational'] != false) || actionPermissionKeys(row['action_keys']).any(selected.contains))
              for (final key
                  in actionPermissionKeys(row['action_keys']))
                CheckboxListTile(
                  key: ValueKey(key),
                  dense: true,
                  title: Text(_actionLabel(row, key)),
                  subtitle: Text([
                    if ('${row['status'] ?? ''}'.isNotEmpty) '${row['status']}',
                    if (actionPermissionKeys(row['requires']).isNotEmpty ||
                        accessGrants(row['requires_grants']).isNotEmpty ||
                        (key.startsWith('form.') && key.endsWith('.submit')))
                      'مجوزهای پیش‌نیاز همراه این گزینه انتخاب می‌شوند.',
                  ].join('\n')),
                  value: selected.contains(key),
                  onChanged: (mayAddAction(row) || (selected.contains(key) && row['revocable'] == true)) &&
                          onChanged != null
                      ? (value) => onChanged!(key, value == true)
                      : null,
                )
            else
              ListTile(
                dense: true,
                title: Text('${row['title']}'),
                subtitle: Text('${row['status'] ?? 'غیرعملیاتی'}'),
                trailing: const Icon(Icons.lock_outline, size: 16),
              ),
        ],
      ),
    );
  }
}
