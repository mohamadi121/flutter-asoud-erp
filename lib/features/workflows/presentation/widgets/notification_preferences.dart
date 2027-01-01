import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/utils/failure_message.dart';

Future<void> showNotificationPreferences(BuildContext context, FrappeApiClient client) =>
    showDialog<void>(context: context, builder: (_) => _Preferences(client: client));

class _Preferences extends StatefulWidget {
  const _Preferences({required this.client});
  final FrappeApiClient client;
  @override
  State<_Preferences> createState() => _PreferencesState();
}

class _PreferencesState extends State<_Preferences> {
  Map<String, dynamic>? _values;
  String? _error;
  bool _busy = false, _invalid = false;
  StreamSubscription<bool>? _session;
  @override
  void initState() {
    super.initState();
    _session = (widget.client is FrappeClient ? (widget.client as FrappeClient).accessChanges
        : widget.client.authenticationChanges).listen((_) {
      if (mounted) setState(() { _invalid = true; _values = null; });
    });
    _call();
  }

  Future<void> _call({bool save = false}) async {
    if (_busy || _invalid) return;
    setState(() { _busy = true; _error = null; });
    final client = widget.client;
    final scope = client is FrappeClient ? client.queueContext : null;
    try {
      final result = await client.callAsoudMethod('asoud_erp.api.v1.workflow_runtime.${save ? 'save' : 'get'}_notification_preferences',
        data: save ? {'payload': _values} : const {});
      if (!mounted || _invalid) return;
      if (!client.isAuthenticated || (client is FrappeClient && client.queueContext != scope)) {
        setState(() { _invalid = true; _values = null; });
        return;
      }
      if (result is! Map) throw StateError('پاسخ تنظیمات معتبر نیست.');
      setState(() { _values = Map<String, dynamic>.from(result); });
      if (save && mounted) Navigator.pop(context);
    } catch (error) { if (mounted) setState(() { _error = failureMessage(error); }); }
    finally { if (mounted) setState(() { _busy = false; }); }
  }

  @override
  void dispose() { _session?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(title: const Text('تنظیمات اعلان'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      if (_invalid) const Text('نشست تغییر کرده است؛ تنظیمات را دوباره باز کنید.')
      else ...[
        if (_busy) const LinearProgressIndicator(), if (_error != null) Text(_error!),
        if (_values != null) ...[
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('اعلان‌های اختیاری'),
            value: _values!['enabled'] == true, onChanged: _busy ? null : (value) => setState(() { _values!['enabled'] = value; })),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('ایمیل اعلان‌ها'),
            value: _values!['enable_email_notifications'] == true,
            onChanged: _busy ? null : (value) => setState(() { _values!['enable_email_notifications'] = value; })),
          const Text('سوابق اعلان‌ها و وظایف ضروری حفظ می‌شوند. تنظیم یادآور گوشی در تقویم انجام می‌شود.'),
        ],
      ],
    ])), actions: [
      if (!_invalid && _values == null) TextButton(onPressed: _busy ? null : _call, child: const Text('دریافت تنظیمات')),
      if (!_invalid && _values != null) FilledButton(onPressed: _busy ? null : () => _call(save: true), child: const Text('ذخیره')),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('بستن')),
    ]);
}
