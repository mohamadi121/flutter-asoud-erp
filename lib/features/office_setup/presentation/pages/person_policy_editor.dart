import 'package:flutter/material.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/widgets/app_fields.dart';

class PersonPolicyEditor extends StatefulWidget {
  const PersonPolicyEditor(
      {super.key, required this.policy, required this.save});
  final Map<String, dynamic> policy;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic>) save;

  @override
  State<PersonPolicyEditor> createState() => _PersonPolicyEditorState();
}

class _PersonPolicyEditorState extends State<PersonPolicyEditor> {
  static const labels = {
    'prefix': 'پیشوند',
    'suffix': 'پسوند',
    'start': 'شمارهٔ آغازین',
    'width': 'حداقل تعداد ارقام'
  };
  late final fields = {
    for (final k in labels.keys)
      k: TextEditingController(
          text: widget.policy[k] == 'group_code'
              ? ''
              : widget.policy[k]?.toString() ?? '')
  };
  late bool manual = widget.policy['allocation'] == 'manual';
  late bool overrideAllowed = widget.policy['allow_override'] != false;
  late bool accounts = widget.policy['manual_role'] == 'Accounts Manager';
  late String revision = widget.policy['revision'] as String;
  bool busy = false;
  String? message;

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final start = toLatinDigits(fields['start']!.text.trim());
    final width = toLatinDigits(fields['width']!.text.trim());
    if ((width.isNotEmpty && !RegExp(r'^(?:[1-9]|1[0-8])$').hasMatch(width)) ||
        (start.isNotEmpty && !RegExp(r'^[0-9]{1,18}$').hasMatch(start))) {
      setState(() => message =
          'تعداد ارقام از ۱ تا ۱۸ است. شمارهٔ آغازین حداکثر ۱۸ رقم می‌پذیرد.');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final result = await widget.save({
        'revision': revision,
        'allocation': manual ? 'manual' : 'automatic',
        'prefix': fields['prefix']!.text.trim().toUpperCase(),
        'suffix': fields['suffix']!.text.trim().toUpperCase(),
        'start': start.isEmpty ? 'group_code' : start,
        'width': width.isEmpty ? 'group_code' : int.parse(width),
        'allow_override': overrideAllowed,
        'manual_role': accounts ? 'Accounts Manager' : 'System Manager',
      });
      if (mounted) {
        setState(() {
          revision = result['revision'] as String;
          message = 'سیاست شرکت برای ثبت‌های جدید ذخیره شد.';
        });
      }
    } catch (error) {
      if (mounted) setState(() => message = failureMessage(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.policy['can_edit'] != true
      ? const SizedBox.shrink()
      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Divider(),
          const Text('تنظیمات اشخاص جدید',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const Text(
              'برای استفاده از کد گروه، شمارهٔ آغازین و تعداد ارقام را خالی بگذارید. پیشوند و پسوند حداکثر ۸ حرف لاتین یا خط تیره می‌پذیرند.'),
          for (final entry in labels.entries)
            Padding(
                padding: const EdgeInsets.only(top: 14),
                child: TextField(
                    key: Key(entry.key),
                    controller: fields[entry.key],
                    textDirection: TextDirection.ltr,
                    enabled: !busy,
                    decoration: AppFieldStyle.decoration(label: entry.value))),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('تخصیص دستی'),
              value: manual,
              onChanged: busy ? null : (v) => setState(() => manual = v)),
          if (manual)
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('اجازهٔ تخصیص دستی به مدیر حسابداری'),
                subtitle: const Text('مدیر سیستم نیز مجاز است.'),
                value: accounts,
                onChanged: busy ? null : (v) => setState(() => accounts = v)),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('اجازهٔ شمارهٔ پرسنلی اختصاصی'),
              value: overrideAllowed,
              onChanged:
                  busy ? null : (v) => setState(() => overrideAllowed = v)),
          if (message != null) Text(message!),
          FilledButton(
              onPressed: busy ? null : submit,
              child: const Text('ذخیرهٔ سیاست')),
        ]);
}
