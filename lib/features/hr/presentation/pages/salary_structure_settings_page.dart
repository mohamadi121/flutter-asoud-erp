import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/frappe_client.dart';
import '../../../../core/network/asoud_api_response.dart';
import '../../../../core/utils/failure_message.dart';

class SalaryStructureSettingsPage extends StatefulWidget {
  const SalaryStructureSettingsPage({
    required this.company,
    required this.client,
    super.key,
  });

  final String company;
  final FrappeApiClient client;

  @override
  State<SalaryStructureSettingsPage> createState() =>
      _SalaryStructureSettingsPageState();
}

class _SalaryStructureSettingsPageState
    extends State<SalaryStructureSettingsPage> {
  late Future<Map> _options = _load();
  bool _creating = false;
  String? _createdDraft;

  Future<Map> _load() async {
    final data = await widget.client.callAsoudMethod(
      'asoud_erp.api.v1.payroll.payroll_options',
      data: {'company': widget.company},
    );
    if (data is! Map) throw const FormatException('salary structure options');
    return data;
  }

  Future<void> _open(String nativeRoute) async {
    final client = widget.client;
    if (client is! FrappeClient || !client.isAuthenticated) return;
    try {
      if (await launchUrl(Uri.parse(client.serverIdentity).resolve('/app/$nativeRoute'),
          mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // The settings remain available in the current screen.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('تنظیمات حقوق در مرورگر باز نشد.'),
      ));
    }
  }

  Future<void> _usePreset(Map preset) async {
    final client = widget.client;
    if (_creating || !client.isAuthenticated) return;
    final scope = client is FrappeClient ? client.queueContext : null;
    final presetId = preset['id'];
    if (presetId is! String || presetId.isEmpty) return;
    String title = '';
    final selected = await showDialog<String>(context: context, builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: Text(preset['label']?.toString() ?? 'الگوی ساختار حقوق'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(maxLength: 120, decoration: const InputDecoration(labelText: 'نام ساختار حقوق'),
            onChanged: (value) => update(() { title = value.trim(); })),
          const Text('اقلام الگو'),
          for (final item in (preset['components'] as List? ?? const []).whereType<Map>())
            Text(item['label']?.toString() ?? ''),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          FilledButton(onPressed: title.isEmpty ? null : () => Navigator.pop(context, title),
            child: const Text('ایجاد پیش‌نویس')),
        ],
      ),
    ));
    if (!mounted || selected == null) return;
    setState(() { _creating = true; });
    try {
      if (!client.isAuthenticated ||
          (client is FrappeClient && client.queueContext != scope)) {
        throw FrappeClient.queueContextChanged;
      }
      final response = await client.callMethod('asoud_erp.api.v1.payroll.create_salary_setup_draft',
        data: {'company': widget.company, 'title': selected, 'preset': presetId});
      if (client is FrappeClient && client.queueContext != scope) throw FrappeClient.queueContextChanged;
      final data = AsoudApiResponse<Map<String, dynamic>>.fromFrappe(
        response, (value) => Map<String, dynamic>.from(value as Map),
      ).data;
      if (data['company'] != widget.company || data['docstatus'] != 0 || data['name'] is! String) {
        throw const FormatException('salary structure draft');
      }
      if (mounted) setState(() { _createdDraft = data['name'] as String; });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(error))));
    } finally {
      if (mounted) setState(() { _creating = false; });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('تنظیمات حقوق و مزایا')),
    body: SafeArea(child: FutureBuilder<Map>(
      future: _options,
      builder: (context, state) {
        if (state.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state.hasError) {
          return Center(child: TextButton.icon(
            onPressed: () => setState(() => _options = _load()),
            icon: const Icon(Icons.refresh),
            label: Text(failureMessage(state.error!)),
          ));
        }
        final options = state.data ?? const {};
        final structures = (options['salary_structures'] as List? ?? const []).whereType<Map>();
        return ListView(padding: const EdgeInsets.all(16), children: [
          if (options['can_create_salary_preset'] == true)
            for (final preset in (options['salary_presets'] as List? ?? const []).whereType<Map>())
              OutlinedButton.icon(
                onPressed: _creating ? null : () => _usePreset(preset),
                icon: const Icon(Icons.library_add_outlined),
                label: Text(preset['label']?.toString() ?? 'الگوی حقوق'),
              ),
          if (_creating) const LinearProgressIndicator(),
          if (_createdDraft case final String draft) ListTile(
            title: Text(draft),
            subtitle: const Text('پیش‌نویس ساختار حقوق'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => _open('salary-structure/${Uri.encodeComponent(draft)}'),
          ),
          if (options['can_manage_structures'] == true) ...[
            ListTile(leading: const Icon(Icons.account_tree_outlined),
              title: const Text('مدیریت ساختارهای حقوق در ERPNext'),
              onTap: () => _open('salary-structure')),
            ListTile(leading: const Icon(Icons.list_alt_outlined),
              title: const Text('مدیریت اقلام حقوق در ERPNext'),
              onTap: () => _open('salary-component')),
          ],
          const Text('ساختارهای فعال و تأییدشدهٔ شرکت'),
          if (structures.isEmpty)
            Text(options['salary_structure_state'] == 'not_permitted'
                ? 'مجوز مشاهدهٔ ساختار حقوق این دفتر را ندارید.'
                : 'ساختار فعال و تأییدشده ثبت نشده است.'),
          for (final structure in structures) ListTile(
            title: Text(structure['name']?.toString() ?? 'ساختار حقوق'),
            trailing: Text(structure['currency']?.toString() ?? ''),
          ),
        ]);
      },
    )),
  );
}
