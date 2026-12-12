import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/app_fields.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../data/secretariat_repository.dart';

enum SecretariatSetting {
  directory('مدیریت دبیرخانه‌ها', 'ایجاد و ویرایش دبیرخانه',
      Icons.domain_outlined, AsoudColors.primary),
  members('مدیریت اعضا', 'مسئول و اعضای دبیرخانه',
      Icons.groups_outlined, AsoudColors.purple),
  coverage('حوزه فعالیت', 'واحدهای سازمانی تحت پوشش',
      Icons.account_tree_outlined, AsoudColors.success),
  registers('مدیریت دفاتر ثبت', 'تعریف و تنظیم دفاتر ثبت',
      Icons.menu_book_outlined, AsoudColors.warning),
  numbering('تنظیم شماره‌گذاری', 'الگوها و شمارنده شماره نامه‌ها',
      Icons.tag_rounded, AsoudColors.cyan);

  const SecretariatSetting(this.title, this.subtitle, this.icon, this.color);
  final String title, subtitle;
  final IconData icon;
  final Color color;
}

class SecretariatSettingsCards extends StatelessWidget {
  const SecretariatSettingsCards({
    required this.actions, this.includeDirectory = false, super.key,
  });

  final Map<SecretariatSetting, VoidCallback> actions;
  final bool includeDirectory;

  Widget _tile(SecretariatSetting setting) {
    final selected = actions[setting];
    final color = setting.color;
    return Card(
      color: Color.alphaBlend(color.withValues(alpha: .10), AsoudColors.surface),
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.withValues(alpha: .19))),
      child: InkWell(
        onTap: selected,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(setting.icon, color: color, size: 27),
            const SizedBox(height: 7),
            Text(setting.title, textAlign: TextAlign.center,
              style: const TextStyle(color: AsoudColors.text, fontSize: 13, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(setting.subtitle, textAlign: TextAlign.center,
              style: TextStyle(color: selected == null ? AsoudColors.muted : color, fontSize: 10)),
            if (selected == null)
              const Text('در دسترس نیست', textAlign: TextAlign.center,
                style: TextStyle(color: AsoudColors.muted, fontSize: 10)),
          ]),
        ),
      ),
    );
  }

  Widget _row(SecretariatSetting right, SecretariatSetting left) => IntrinsicHeight(
    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: _tile(right)),
      const SizedBox(width: 8),
      Expanded(child: _tile(left)),
    ]),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: includeDirectory ? [
      _row(SecretariatSetting.directory, SecretariatSetting.members),
      const SizedBox(height: 8),
      _row(SecretariatSetting.coverage, SecretariatSetting.registers),
      const SizedBox(height: 8),
      _tile(SecretariatSetting.numbering),
    ] : [
      _row(SecretariatSetting.members, SecretariatSetting.coverage),
      const SizedBox(height: 8),
      _row(SecretariatSetting.registers, SecretariatSetting.numbering),
    ],
  );
}

Widget secretariatActiveCheckbox(bool active, ValueChanged<bool>? onChanged) =>
    CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: const Text('دبیرخانه فعال باشد'),
      subtitle: Text(active ? 'قابل استفاده پس از تکمیل تنظیمات' : 'خارج از چرخه عملیات جدید'),
      value: active,
      onChanged: onChanged == null ? null : (value) => onChanged(value == true),
    );

List<Widget> secretariatUnitPicker({
  required List<SecretariatChoice> units,
  required Set<String> departments,
  required Set<String> draftDepartments,
  required bool unitOpen,
  required bool saving,
  required TextEditingController unitSearch,
  required void Function(VoidCallback change) setState,
  required VoidCallback togglePicker,
  required VoidCallback confirmSelection,
  bool coverageStyle = false,
}) =>
    [
      const SizedBox(height: 10),
      AppSelectField(
          label: 'واحدهای سازمانی *',
          labelOutside: true,
          value: departments.isEmpty ? '' : departments.length.toString(),
          displayValue: departments.isEmpty
              ? ''
              : '${toPersianDigits(departments.length)} واحد انتخاب شده',
          hint: 'انتخاب واحدهای سازمانی',
          enabled: !saving,
          onPick: () async {
            togglePicker();
            return null;
          }),
      if (departments.isNotEmpty)
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (final unit in units.where((row) => departments.contains(row.id)))
            InputChip(
                label: Text(unit.title),
                backgroundColor: coverageStyle ? const Color(0xFFE4F6F3) : null,
                onDeleted: saving
                    ? null
                    : () => setState(() {
                          departments.remove(unit.id);
                          draftDepartments.remove(unit.id);
                        })),
        ]),
      if (unitOpen) ...[
        AppTextField(
            label: coverageStyle ? '' : 'جست‌وجوی واحد',
            hint: coverageStyle ? 'جست‌وجوی واحد سازمانی...' : null,
            controller: unitSearch,
            enabled: !saving,
            onChanged: (_) => setState(() {})),
        ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 225),
            child: ListView(primary: false, shrinkWrap: true, children: [
              if (units.isEmpty)
                const ListTile(
                    title: Text('واحد سازمانی قابل انتخاب وجود ندارد.'))
              else if (!units
                  .any((unit) => _unitMatches(unit, unitSearch.text)))
                const ListTile(title: Text('واحدی یافت نشد.')),
              for (final unit
                  in units.where((unit) => _unitMatches(unit, unitSearch.text)))
                CheckboxListTile(
                    dense: true,
                    title: Text(unit.title),
                    value: draftDepartments.contains(unit.id),
                    onChanged: saving
                        ? null
                        : (checked) => setState(() {
                              if (checked == true) {
                                draftDepartments.add(unit.id);
                              } else {
                                draftDepartments.remove(unit.id);
                              }
                            })),
            ])),
        FilledButton(
            onPressed: saving ? null : confirmSelection,
            child: const Text('تأیید انتخاب')),
      ],
    ];

bool _unitMatches(SecretariatChoice unit, String query) {
  String fold(String input) => toLatinDigits(input)
      .toLowerCase()
      .replaceAll('ي', 'ی')
      .replaceAll('ى', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll(RegExp(r'[\s\u200c\u200d]'), '');
  return fold(unit.title).contains(fold(query)) ||
      (unit.code != null && fold(unit.code!).contains(fold(query)));
}

Widget secretariatSection(
        String heading, IconData icon, Color color, List<Widget> children) =>
    Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: const BorderSide(color: AsoudColors.border)),
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              AsoudIconBox(icon: icon, color: color, size: 32),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(heading,
                      style: const TextStyle(
                          color: AsoudColors.text,
                          fontWeight: FontWeight.w800)))
            ]),
            const Divider(color: AsoudColors.border, height: 21),
            ...children,
          ])),
    );

class SecretariatContactPicker extends StatefulWidget {
  const SecretariatContactPicker(
      {required this.search,
      required this.contact,
      required this.onChanged,
      required this.enabled,
      super.key});
  final Future<SecretariatPeople> Function(String query, {required int start})
      search;
  final SecretariatChoice? contact;
  final ValueChanged<SecretariatChoice?> onChanged;
  final bool enabled;

  @override
  State<SecretariatContactPicker> createState() =>
      _SecretariatContactPickerState();
}

class _SecretariatContactPickerState extends State<SecretariatContactPicker> {
  final peopleSearch = TextEditingController();
  List<SecretariatChoice> people = [];
  bool peopleOpen = false, peopleLoading = false;
  Object? peopleError;
  Timer? debounce;
  int peopleGeneration = 0;
  int? nextPeople;

  @override
  void dispose() {
    debounce?.cancel();
    peopleSearch.dispose();
    super.dispose();
  }

  Future<void> fetchPeople({bool more = false}) async {
    if (more && (nextPeople == null || peopleLoading)) return;
    final start = more ? nextPeople! : 0;
    final generation = ++peopleGeneration;
    setState(() {
      peopleLoading = true;
      peopleError = null;
      if (!more) {
        people = [];
        nextPeople = null;
      }
    });
    try {
      final page = await widget.search(peopleSearch.text.trim(), start: start);
      if (!mounted || generation != peopleGeneration) return;
      setState(() {
        people = [...people, ...page.items];
        nextPeople = page.next;
      });
    } catch (failure) {
      if (mounted && generation == peopleGeneration) {
        setState(() => peopleError = failure);
      }
    } finally {
      if (mounted && generation == peopleGeneration) {
        setState(() => peopleLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSelectField(
            label: 'مسئول اصلی (اختیاری)',
            labelOutside: true,
            value: widget.contact?.id ?? '',
            displayValue: widget.contact?.title ?? '',
            hint: 'انتخاب از پرسنل دفتر جاری',
            enabled: widget.enabled,
            onPick: () async {
              setState(() => peopleOpen = !peopleOpen);
              debounce?.cancel();
              if (peopleOpen) {
                await fetchPeople();
              }
              return null;
            }),
        if (peopleOpen) ...[
          const SizedBox(height: 8),
          AppTextField(
              label: 'نام، کد پرسنلی یا واحد',
              controller: peopleSearch,
              maxLength: 120,
              counterText: '',
              enabled: widget.enabled,
              onChanged: (_) {
                debounce?.cancel();
                ++peopleGeneration;
                setState(() {
                  people = [];
                  nextPeople = null;
                  peopleError = null;
                  peopleLoading = true;
                });
                debounce = Timer(const Duration(milliseconds: 300),
                    () => unawaited(fetchPeople()));
              }),
          ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 250),
              child: ListView(primary: false, shrinkWrap: true, children: [
                for (final person in people)
                  ListTile(
                      dense: true,
                      leading: const AsoudIconBox(
                          icon: Icons.person_outline,
                          color: AsoudColors.purple,
                          size: 28),
                      title: Text(person.title),
                      subtitle: Text([
                        if (person.unit != null) person.unit!,
                        if (person.code != null) toPersianDigits(person.code!)
                      ].join(' · ')),
                      trailing: widget.contact?.id == person.id
                          ? const Icon(Icons.check, color: AsoudColors.primary)
                          : null,
                      onTap: !widget.enabled
                          ? null
                          : () => setState(() {
                                widget.onChanged(person);
                                peopleOpen = false;
                              })),
                if (peopleLoading)
                  const LinearProgressIndicator()
                else if (peopleError != null)
                  ListTile(
                      title: Text(failureDetail(peopleError)),
                      trailing: failureCanRetry(peopleError)
                          ? IconButton(
                              tooltip: 'تلاش دوباره',
                              onPressed: fetchPeople,
                              icon: const Icon(Icons.refresh))
                          : null)
                else if (nextPeople != null)
                  TextButton(
                      onPressed: () => fetchPeople(more: true),
                      child: const Text('نمایش موارد بیشتر'))
                else if (people.isEmpty)
                  ListTile(
                      title: Text(peopleSearch.text.trim().isEmpty
                          ? 'پرسنل قابل انتخاب وجود ندارد.'
                          : 'پرسنلی یافت نشد.')),
              ])),
        ],
        if (peopleOpen || widget.contact != null)
          OutlinedButton(
              onPressed: !widget.enabled
                  ? null
                  : () => setState(() {
                        widget.onChanged(null);
                        peopleOpen = false;
                      }),
              child: const Text('بدون تعیین مسئول اصلی')),
        const SizedBox(height: 4),
        const Text('فقط پرسنل فعال دفتر کار جاری قابل انتخاب‌اند.',
            style: TextStyle(color: AsoudColors.muted, fontSize: 11)),
      ]);
}
