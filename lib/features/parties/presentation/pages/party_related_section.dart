import 'package:flutter/material.dart';

import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/utils/identity_request_id.dart';
import '../../domain/entities/party_profile.dart';
import '../../domain/repositories/party_repository.dart';
import 'party_scope_guard.dart';

/// Native contacts, addresses, accounts and history inside the existing file.
/// Sensitive results live only in this widget's memory.
class PartyRelatedSection extends StatefulWidget {
  const PartyRelatedSection(
      {required this.profile, required this.repository, super.key});
  final PartyProfile profile;
  final PartyDirectoryRepository repository;

  @override
  State<PartyRelatedSection> createState() => _PartyRelatedSectionState();
}

class _PartyRelatedSectionState extends State<PartyRelatedSection> {
  static const titles = {
    'contacts': 'مخاطبان و نمایندگان',
    'addresses': 'نشانی‌ها و شعب طرف‌حساب',
    'banks': 'حساب‌های بانکی',
    'categories': 'گروه‌بندی طرف‌حساب',
    'history': 'سابقه تغییرات'
  };
  static const fields = <String, Map<String, String>>{
    'categories': {'party_type': 'نوع ارتباط', 'group': 'گروه'},
    'contacts': {
      'first_name': 'نام',
      'last_name': 'نام خانوادگی',
      'designation': 'سمت یا نمایندگی',
      'department': 'واحد',
      'email_id': 'ایمیل',
      'phone': 'تلفن',
      'mobile_no': 'موبایل'
    },
    'addresses': {
      'address_title': 'عنوان نشانی یا شعبه',
      'address_type': 'نوع نشانی',
      'address_line1': 'نشانی',
      'address_line2': 'ادامه نشانی',
      'city': 'شهر',
      'state': 'استان',
      'country': 'کشور',
      'pincode': 'کد پستی',
      'email_id': 'ایمیل',
      'phone': 'تلفن'
    },
    'banks': {
      'account_name': 'نام حساب',
      'party_type': 'ارتباط حساب',
      'bank': 'بانک',
      'iban': 'شبا',
      'bank_account_no': 'شماره حساب'
    },
  };
  static const checks = <String, Map<String, String>>{
    'categories': {},
    'contacts': {'is_primary_contact': 'مخاطب اصلی'},
    'addresses': {
      'is_primary_address': 'نشانی اصلی',
      'is_shipping_address': 'نشانی ارسال',
      'disabled': 'غیرفعال'
    },
    'banks': {'is_default': 'حساب اصلی', 'disabled': 'غیرفعال'},
  };
  String section = 'contacts';
  int version = 0;
  int start = 0;
  int? next;
  bool loading = false;
  String? error;
  List<Map> items = [];
  Map actions = {};
  Map options = {};
  List<String> warnings = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PartyRelatedSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.profile.id != oldWidget.profile.id ||
        widget.profile.revision != oldWidget.profile.revision) {
      _load();
    }
  }

  Future<void> _load({int offset = 0}) async {
    final request = ++version;
    setState(() {
      loading = true;
      error = null;
      items = [];
      actions = {};
      start = offset;
      next = null;
    });
    try {
      final result = await widget.repository.related(
          widget.profile.company!, widget.profile.id!, section,
          start: offset);
      if (!mounted || request != version) return;
      setState(() {
        items = (result['items'] as List).whereType<Map>().toList();
        actions = result['allowed_actions'] as Map? ?? {};
        options = result['options'] as Map? ?? {};
        warnings = (result['warnings'] as List? ?? [])
            .map((value) => '$value')
            .toList();
        next = (result['next_start'] as num?)?.toInt();
      });
    } catch (failure) {
      if (mounted && request == version) {
        setState(() => error = failureMessage(failure));
      }
    } finally {
      if (mounted && request == version) setState(() => loading = false);
    }
  }

  Future<void> _edit([Map? row]) async {
    if (loading) return;
    final selected = section;
    final requestId =
        row == null && const {'contacts', 'addresses'}.contains(selected)
            ? newIdentityRequestId()
            : null;
    final choices = selected == 'categories'
        ? <String, dynamic>{
            'party_type': [row?['party_type']],
            'group': options[row?['party_type']] ?? [],
          }
        : options;
    final controls = {
      for (final key in fields[selected]!.keys) key: row?[key]?.toString() ?? ''
    };
    final toggles = {
      for (final key in checks[selected]!.keys)
        key: row?[key] == 1 || row?[key] == true
    };
    String? saveError;
    var busy = false;
    final changed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialog) => StatefulBuilder(
            builder: (dialog, update) => PopScope(
                  canPop: !busy,
                  child: PartyScopeGuard(
                      child: AlertDialog(
                    title: Text(row == null
                        ? 'افزودن ${titles[selected]}'
                        : 'ویرایش ${titles[selected]}'),
                    content: SizedBox(
                        width: 440,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              for (final entry in controls.entries)
                                if (choices.containsKey(entry.key))
                                  Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 12),
                                      child: DropdownButtonFormField<String>(
                                        initialValue: entry.value.isEmpty
                                            ? null
                                            : entry.value,
                                        isExpanded: true,
                                        decoration: InputDecoration(
                                            labelText:
                                                fields[selected]![entry.key]),
                                        items: {
                                          if (entry.value.isNotEmpty)
                                            entry.value,
                                          ...(choices[entry.key] as List)
                                              .map((value) => '$value')
                                        }
                                            .map((value) => DropdownMenuItem(
                                                value: value,
                                                child: Text(_optionTitle(value),
                                                    overflow:
                                                        TextOverflow.ellipsis)))
                                            .toList(),
                                        onChanged: busy ||
                                                (entry.key == 'party_type' &&
                                                    row != null)
                                            ? null
                                            : (value) => controls[entry.key] =
                                                value ?? '',
                                      ))
                                else
                                  Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 12),
                                      child: TextFormField(
                                          initialValue: entry.value,
                                          enabled: !busy,
                                          onChanged: (value) =>
                                              controls[entry.key] = value,
                                          decoration: InputDecoration(
                                              labelText: fields[selected]![
                                                  entry.key]))),
                              for (final entry in toggles.entries)
                                CheckboxListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(checks[selected]![entry.key]!),
                                    value: entry.value,
                                    onChanged: busy
                                        ? null
                                        : (value) => update(() =>
                                            toggles[entry.key] =
                                                value == true)),
                              if (saveError != null)
                                Text(saveError!,
                                    style: TextStyle(
                                        color: Theme.of(dialog)
                                            .colorScheme
                                            .error)),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed:
                              busy ? null : () => Navigator.pop(dialog, false),
                          child: const Text('انصراف')),
                      FilledButton(
                          onPressed: busy
                              ? null
                              : () async {
                                  update(() {
                                    busy = true;
                                    saveError = null;
                                  });
                                  try {
                                    await widget.repository.saveRelated(
                                        widget.profile.company!,
                                        widget.profile.id!,
                                        selected,
                                        {
                                          for (final entry in controls.entries)
                                            entry.key: entry.value.trim(),
                                          for (final entry in toggles.entries)
                                            entry.key: entry.value ? 1 : 0
                                        },
                                        record: row?['name']?.toString(),
                                        revision: row?['modified']?.toString(),
                                        requestId: requestId);
                                    if (dialog.mounted) {
                                      Navigator.pop(dialog, true);
                                    }
                                  } catch (failure) {
                                    if (dialog.mounted) {
                                      update(() {
                                        busy = false;
                                        saveError = failureMessage(failure);
                                      });
                                    }
                                  }
                                },
                          child: Text(busy ? 'در حال ذخیره…' : 'ذخیره')),
                    ],
                  )),
                )));
    if (mounted && changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final entry in titles.entries)
                  if (entry.key != 'banks' || !widget.profile.bankHidden)
                    ChoiceChip(
                        label: Text(entry.value),
                        selected: section == entry.key,
                        onSelected: loading
                            ? null
                            : (_) {
                                setState(() => section = entry.key);
                                _load();
                              }),
              ]),
              if (loading) const LinearProgressIndicator(),
              for (final warning in warnings) Text(warning),
              if (error != null) ...[
                Text(error!),
                TextButton(onPressed: _load, child: const Text('تلاش دوباره'))
              ],
              if (!loading && error == null && items.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('رکوردی ثبت نشده است.')),
              for (final row in items)
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    isThreeLine: false,
                    title: Text(
                        '${row['full_name'] ?? row['first_name'] ?? row['address_title'] ?? row['account_name'] ?? row['actor_name'] ?? ''}'),
                    subtitle: Text(section == 'history'
                        ? '${formatJalaliIso('${row['creation'] ?? ''}')}\n${(row['change_labels'] as List? ?? []).join('، ')}'
                        : [
                            for (final key in fields[section]!.keys)
                              if (row[key] != null && '${row[key]}'.isNotEmpty)
                                '${fields[section]![key]}: ${_optionTitle('${row[key]}')}'
                          ].join('\n')),
                    trailing: actions['write'] == true &&
                            section != 'history' &&
                            (section != 'categories' ||
                                row['can_write'] == true)
                        ? IconButton(
                            onPressed: () => _edit(row),
                            icon: const Icon(Icons.edit_outlined))
                        : null),
              if (actions['create'] == true && section != 'history')
                TextButton.icon(
                    onPressed: _edit,
                    icon: const Icon(Icons.add),
                    label: const Text('افزودن')),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                TextButton(
                    onPressed: !loading && start > 0
                        ? () =>
                            _load(offset: (start - 30).clamp(0, start).toInt())
                        : null,
                    child: const Text('قبلی')),
                TextButton(
                    onPressed: !loading && next != null
                        ? () => _load(offset: next!)
                        : null,
                    child: const Text('بعدی')),
              ]),
            ],
          )));

  String _optionTitle(String value) =>
      const {
        'Customer': 'مشتری',
        'Supplier': 'تأمین‌کننده',
        'Iran': 'ایران',
        'Billing': 'صورتحساب',
        'Shipping': 'ارسال',
        'Office': 'دفتر',
        'Personal': 'شخصی',
        'Plant': 'کارخانه',
        'Postal': 'پستی',
        'Shop': 'فروشگاه',
        'Subsidiary': 'شعبه طرف‌حساب',
        'Warehouse': 'انبار',
        'Current': 'فعلی',
        'Permanent': 'دائمی',
        'Other': 'سایر',
      }[value] ??
      value;
}
