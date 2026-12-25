import 'dart:math' as math;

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

  String get start => toLatinDigits(fields['start']!.text.trim());
  String get width => toLatinDigits(fields['width']!.text.trim());
  String affix(String field) => fields[field]!.text.trim().toUpperCase();
  bool get validNumbers =>
      (width.isEmpty || RegExp(r'^(?:[1-9]|1[0-8])$').hasMatch(width)) &&
      (start.isEmpty || RegExp(r'^[0-9]{1,18}$').hasMatch(start));
  bool get validAffixes =>
      ['prefix', 'suffix'].every((field) => RegExp(r'^[A-Z-]{0,8}$').hasMatch(affix(field)));

  String? get preview {
    if (!validNumbers || !validAffixes) return null;
    const exampleGroup = '001';
    final beginning = start.isEmpty ? exampleGroup : start;
    final digits = math.max(beginning.length,
        width.isEmpty ? exampleGroup.length : int.parse(width));
    final number = beginning.padLeft(digits, '0');
    return affix('prefix') + number + affix('suffix');
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    if (!validNumbers) {
      setState(() => message =
          'تعداد ارقام از ۱ تا ۱۸ است. شمارهٔ آغازین حداکثر ۱۸ رقم می‌پذیرد.');
      return;
    }
    if (!validAffixes) {
      setState(() => message =
          'پیشوند و پسوند حداکثر هشت حرف لاتین یا خط تیره می‌پذیرند.');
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
        'prefix': affix('prefix'),
        'suffix': affix('suffix'),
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
  Widget build(BuildContext context) => widget.policy['can_edit'] != true ||
          widget.policy['revision'] is! String || revision.isEmpty
      ? const SizedBox.shrink()
      : Material(type: MaterialType.transparency,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Divider(),
          const Text('تنظیمات اشخاص جدید',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const Text('این تنظیمات فقط بر ثبت‌های جدید اثر دارد. شماره‌های قبلی حفظ می‌شوند.'),
          if (preview case final sample?) ...[
            const SizedBox(height: 8),
            const Text('نمونهٔ قالب شماره'),
            Text(sample, textDirection: TextDirection.ltr,
                textAlign: TextAlign.end,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            if (start.isEmpty || width.isEmpty)
              const Text('در نمونه، کد گروه ۰۰۱ فرض شده است.'),
          ],
          const Text(
              'برای استفاده از کد گروه، شمارهٔ آغازین و تعداد ارقام را خالی بگذارید. پیشوند و پسوند حداکثر ۸ حرف لاتین یا خط تیره می‌پذیرند.'),
          for (final entry in labels.entries)
            Padding(
                padding: const EdgeInsets.only(top: 14),
                child: TextField(
                    key: Key(entry.key),
                    controller: fields[entry.key],
                    onChanged: (_) => setState(() => message = null),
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
              subtitle: Text(overrideAllowed
                  ? 'برای هر کارمند می‌توان شماره‌ای جدا از کد جامع تعیین کرد.'
                  : 'برای پرسنل جدید، همان کد جامع مبنای نمایش شماره است.'),
              value: overrideAllowed,
              onChanged:
                  busy ? null : (v) => setState(() => overrideAllowed = v)),
          if (message != null) Text(message!),
          FilledButton(
              onPressed: busy ? null : submit,
              child: const Text('ذخیرهٔ سیاست')),
        ]));
}
