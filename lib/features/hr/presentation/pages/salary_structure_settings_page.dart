import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/frappe_client.dart';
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
          mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // The settings remain available in the current screen.
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('تنظیمات حقوق در مرورگر باز نشد.'),
    ));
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
