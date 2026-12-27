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

String _actionLabel(AccessMap row, String key) {
  final title = row['title'] as String;
  if (key.endsWith('.receive')) return '$title — دریافت';
  if (key.endsWith('.send')) return '$title — ارسال';
  return title;
}

Map<String, String> actionPermissionLabels(List<AccessMap> groups) => {
      for (final group in groups)
        for (final row in accessRows(group['permissions']))
          for (final key in actionPermissionKeys(row['action_keys']))
            key: _actionLabel(row, key),
    };

Future<bool> confirmActionPermissionChanges(
  BuildContext context, {
  required String title,
  required String target,
  required Set<String> before,
  required Set<String> after,
  required List<AccessMap> groups,
}) async {
  final labels = actionPermissionLabels(groups);
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: Text([
              target,
              for (final key in after.difference(before))
                'افزودن: ${labels[key] ?? key}',
              for (final key in before.difference(after))
                'حذف: ${labels[key] ?? key}',
            ].join('\n')),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('ادامه ویرایش'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('تأیید'),
            ),
          ],
        ),
      ) ??
      false;
}

class SecretariatPermissionGroups extends StatelessWidget {
  const SecretariatPermissionGroups(
      {required this.groups,
      this.selected = const {},
      this.onChanged,
      super.key});

  final List<AccessMap> groups;
  final Set<String> selected;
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
    final rows = accessRows(group['permissions'])
        .where((row) => row['grantable'] == true);
    if (rows.isEmpty) {
      return '${toPersianDigits(_rows(group).length)} عنوان · ${group['status']}';
    }
    final assigned = rows
        .where((r) =>
            actionPermissionKeys(r['action_keys']).any(selected.contains))
        .length;
    return '${toPersianDigits(assigned)} از ${toPersianDigits(rows.length)} عنوان قابل تخصیص';
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsetsDirectional.fromSTEB(4, 0, 4, 6),
              child: Text('مجوزهای تخصصی و فرم‌ها',
                  style: TextStyle(
                      color: Color(0xff173453), fontWeight: FontWeight.w800)),
            ),
            for (final group in groups) ...[
              if (_style[group['group'] ?? group['key']] case (final icon, final color))
                Card(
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
                        if (row['grantable'] == true || actionPermissionKeys(row['action_keys']).any(selected.contains))
                          for (final key
                              in actionPermissionKeys(row['action_keys']))
                            CheckboxListTile(
                              key: ValueKey(key),
                              dense: true,
                              title: Text(_actionLabel(row, key)),
                              subtitle: Text('${row['status']}'),
                              value: selected.contains(key),
                              onChanged: (row['editable'] == true || (selected.contains(key) && row['revocable'] == true)) &&
                                      onChanged != null
                                  ? (value) => onChanged!(key, value == true)
                                  : null,
                            )
                        else
                          ListTile(
                            dense: true,
                            title: Text('${row['title']}'),
                            subtitle: Text('${row['status']}'),
                            trailing: const Icon(Icons.lock_outline, size: 16),
                          ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      );
}
