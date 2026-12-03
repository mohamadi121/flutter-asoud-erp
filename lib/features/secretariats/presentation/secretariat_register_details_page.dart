import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../../core/widgets/states.dart';
import '../data/secretariat_registers.dart';
import 'create_secretariat_register_page.dart';
import 'secretariat_form_widgets.dart';
import 'secretariat_numbering_page.dart';

class SecretariatRegisterDetailsPage extends StatelessWidget {
  const SecretariatRegisterDetailsPage({
    required this.parent,
    required this.id,
    required this.repository,
    required this.onEdited,
    this.currentOffice,
    super.key,
  });
  final RegisterSecretariat parent;
  final String id;
  final SecretariatRegistersRepository repository;
  final ValueListenable<String>? currentOffice;
  final VoidCallback onEdited;

  Future<RegisterDetails> load() =>
      repository.register(parent.company, parent.id, id);

  @override
  Widget build(BuildContext context) => _ReadPage<RegisterDetails>(
        company: parent.company,
        office: currentOffice,
        load: load,
        title: 'جزئیات دفتر ثبت',
        subtitle: (data) => data.secretariat.title,
        icon: Icons.menu_book_outlined,
        color: AsoudColors.warning,
        content: (context, details, reload) {
          final register = details.register, owner = details.secretariat;
          final incoming = register.type == RegisterType.incoming;
          final editRepo = repository;
          final numberingRepo = repository;
          final hasNumbering = numberingRepo is SecretariatNumberingRepository;
          final manage = editRepo is SecretariatRegisterEditRepository;
          return [
            secretariatSection(
                register.title,
                incoming ? Icons.mark_email_read_outlined : Icons.send_outlined,
                incoming ? AsoudColors.success : AsoudColors.primary, [
              Row(children: [
                Expanded(
                    child: Text(register.code,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.right)),
                Chip(
                    label: Text(register.active ? 'فعال' : 'غیرفعال',
                        style: TextStyle(
                            color: register.active
                                ? AsoudColors.success
                                : AsoudColors.muted)),
                    side: BorderSide.none,
                    backgroundColor: register.active
                        ? AsoudColors.successSurface
                        : const Color(0xFFEFF1F4)),
              ]),
              _info(Icons.layers_outlined, 'نوع دفتر ثبت', register.type.label),
              _info(Icons.domain_outlined, 'دبیرخانه', owner.title),
              _info(Icons.tag, 'کد دبیرخانه', owner.code),
              _info(Icons.apartment_outlined, 'دفتر کار', owner.office),
              if (!owner.active) const _Notice('دبیرخانه مالک غیرفعال است.'),
              if (manage && details.canEdit) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor:
                          AsoudColors.primary.withValues(alpha: .09),
                      foregroundColor: AsoudColors.primary),
                  onPressed: () async {
                    final edited = await Navigator.of(context)
                        .push<SecretariatRegister>(MaterialPageRoute(
                            builder: (_) => CreateSecretariatRegisterPage.edit(
                                header: owner,
                                editRepository: editRepo,
                                registerId: id,
                                currentOffice: currentOffice)));
                    if (edited == null || !context.mounted) return;
                    onEdited();
                    reload();
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content:
                            Text('مشخصات دفتر ثبت با موفقیت به‌روزرسانی شد.')));
                  },
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('ویرایش مشخصات'),
                ),
              ],
            ]),
            if ((hasNumbering && details.canViewNumbering) ||
                (manage && details.canViewHistory))
              const AsoudSectionTitle(title: 'مدیریت دفتر ثبت'),
            if (hasNumbering && details.canViewNumbering)
              _action(
                  'تنظیمات شماره‌گذاری',
                  details.numberingYear == null
                      ? 'تنظیم الگو و دوره شماره رسمی'
                      : 'تنظیمات دوره ${toPersianDigits(details.numberingYear!)} ذخیره شده است.',
                  Icons.tag,
                  AsoudColors.warning, () async {
                final saved =
                    await Navigator.of(context).push<bool>(MaterialPageRoute(
                  builder: (_) => SecretariatNumberingPage(
                      parent: owner,
                      id: id,
                      repository:
                          numberingRepo as SecretariatNumberingRepository,
                      currentOffice: currentOffice),
                ));
                if (saved != true || !context.mounted) return;
                reload();
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('تنظیمات شماره‌گذاری با موفقیت ذخیره شد.')));
              }),
            if (manage && details.canViewHistory)
              _action(
                  'تاریخچه تغییرات',
                  'مشاهده تغییرات مشخصات دفتر ثبت',
                  Icons.history,
                  AsoudColors.purple,
                  () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                            builder: (_) => _History(
                                  parent: owner,
                                  id: id,
                                  repository: editRepo,
                                  office: currentOffice,
                                )),
                      )),
          ];
        },
      );
}

Widget _action(String title, String subtitle, IconData icon, Color color,
        VoidCallback onTap) =>
    Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 9),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: const BorderSide(color: AsoudColors.border)),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        leading: AsoudIconBox(icon: icon, color: color, size: 34),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle,
            style: const TextStyle(color: AsoudColors.muted, fontSize: 12)),
        trailing: const Icon(Icons.chevron_left),
        onTap: onTap,
      ),
    );

Widget _info(IconData icon, String title, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: AsoudColors.primary, size: 18),
        const SizedBox(width: 7),
        Expanded(
            child: Text(title,
                style:
                    const TextStyle(color: AsoudColors.muted, fontSize: 13))),
        const SizedBox(width: 8),
        Flexible(child: Text(value, textAlign: TextAlign.end)),
      ]),
    );

class _Notice extends StatelessWidget {
  const _Notice(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: AsoudColors.warningSurface,
            borderRadius: BorderRadius.circular(9)),
        child: Text(text,
            style: const TextStyle(fontSize: 12, color: AsoudColors.warning)),
      );
}

class _ReadPage<T> extends StatefulWidget {
  const _ReadPage({
    required this.company,
    required this.office,
    required this.load,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.content,
    super.key,
  });
  final String company, title;
  final ValueListenable<String>? office;
  final Future<T> Function() load;
  final String Function(T) subtitle;
  final IconData icon;
  final Color color;
  final List<Widget> Function(BuildContext, T, VoidCallback) content;

  @override
  State<_ReadPage<T>> createState() => _ReadPageState<T>();
}

class _ReadPageState<T> extends State<_ReadPage<T>> {
  T? data;
  Object? failure;
  bool invalid = false;
  int epoch = 0;

  @override
  void initState() {
    super.initState();
    invalid = widget.office != null && widget.office!.value != widget.company;
    widget.office?.addListener(scopeChanged);
    if (!invalid) unawaited(reload());
  }

  @override
  void dispose() {
    widget.office?.removeListener(scopeChanged);
    super.dispose();
  }

  void scopeChanged() {
    if (widget.office?.value == widget.company) return;
    ++epoch;
    setState(() {
      invalid = true;
      data = null;
    });
  }

  Future<void> reload() async {
    if (invalid || !mounted) return;
    final request = ++epoch;
    setState(() {
      data = null;
      failure = null;
    });
    try {
      final loaded = await widget.load();
      if (mounted && !invalid && request == epoch) {
        setState(() => data = loaded);
      }
    } catch (error) {
      if (mounted && !invalid && request == epoch) {
        setState(() => failure = error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = data;
    final header = AsoudHeader(
        title: widget.title,
        subtitle: result == null ? '' : widget.subtitle(result),
        action: AsoudIconBox(icon: widget.icon, color: widget.color));
    return Scaffold(
      backgroundColor: AsoudColors.background,
      appBar: PreferredSize(
          preferredSize: header.preferredSize,
          child: DecoratedBox(
              decoration: const BoxDecoration(
                  color: Colors.white,
                  border:
                      Border(bottom: BorderSide(color: AsoudColors.border))),
              child: header)),
      body: SafeArea(
          top: false,
          child: invalid
              ? const ErrorState(
                  failure:
                      'دفتر جاری تغییر کرده است. از «دفترهای من» دوباره دفتر را انتخاب کنید.')
              : result != null
                  ? ListView(
                      padding: const EdgeInsets.all(14),
                      children: widget.content(context, result, reload))
                  : failure != null
                      ? ErrorState(
                          failure: failureDetail(failure),
                          onRetry: failureCanRetry(failure) ? reload : null)
                      : const Center(child: CircularProgressIndicator())),
    );
  }
}

class _History extends StatefulWidget {
  const _History(
      {required this.parent,
      required this.id,
      required this.repository,
      this.office});
  final RegisterSecretariat parent;
  final String id;
  final SecretariatRegisterEditRepository repository;
  final ValueListenable<String>? office;
  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  int start = 0;
  bool numbering = false;
  final previous = <int>[];
  static const fields = {
    'register_name': 'نام دفتر ثبت',
    'register_code': 'کد دفتر ثبت',
    'register_type': 'نوع دفتر ثبت',
    'is_active': 'وضعیت',
    'numbering_abbreviation': 'علامت اختصاری مشترک',
    'register_abbreviation': 'علامت دفتر ثبت',
    'separator': 'جداکننده',
    'digit_width': 'حداقل تعداد ارقام',
    'start_number': 'شماره شروع',
  };
  static const kinds = {
    'created': 'ایجاد دفتر ثبت',
    'edited': 'ویرایش مشخصات دفتر',
    'activated': 'فعال‌سازی دفتر ثبت',
    'deactivated': 'غیرفعال‌سازی دفتر ثبت',
    'numbering_created': 'ایجاد تنظیمات شماره‌گذاری',
    'numbering_edited': 'ویرایش تنظیمات شماره‌گذاری',
    'numbering_shared': 'تعریف اولیه علامت مشترک دبیرخانه',
  };

  String value(Object? field, Object? input) => switch ((field, input)) {
        ('is_active', true) => 'فعال',
        ('is_active', false) => 'غیرفعال',
        ('register_type', 'Incoming') => 'نامه‌های وارده',
        ('register_type', 'Outgoing') => 'نامه‌های صادره',
        (_, final String text) => text,
        (_, final num number) => toPersianDigits(number),
        _ => '—',
      };

  @override
  Widget build(BuildContext context) => _ReadPage<RegisterHistory>(
        key: ValueKey((start, numbering)),
        company: widget.parent.company,
        office: widget.office,
        load: () => numbering
            ? (widget.repository as SecretariatNumberingRepository)
                .numberingHistory(
                    widget.parent.company, widget.parent.id, widget.id,
                    start: start)
            : widget.repository.registerHistory(
                widget.parent.company, widget.parent.id, widget.id,
                start: start),
        title: 'تاریخچه دفتر ثبت',
        subtitle: (data) => data.details.register.title,
        icon: Icons.history,
        color: AsoudColors.purple,
        content: (_, history, __) => [
          secretariatSection(history.details.register.title, Icons.history,
              AsoudColors.purple, [
            Text(history.details.register.code,
                textDirection: TextDirection.ltr, textAlign: TextAlign.right),
          ]),
          if (widget.repository is SecretariatNumberingRepository)
            Wrap(spacing: 8, children: [
              ChoiceChip(
                  label: const Text('مشخصات دفتر'),
                  selected: !numbering,
                  onSelected: (_) => section(false)),
              ChoiceChip(
                  label: const Text('شماره‌گذاری'),
                  selected: numbering,
                  onSelected: (_) => section(true)),
            ]),
          if (history.partial)
            const _Notice(
                'بخشی از تاریخچه قابل بازیابی یا تأیید نیست. فقط رویدادهای معتبر نمایش داده می‌شوند.')
          else if (numbering && history.events.isEmpty)
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Text('هنوز تاریخچهٔ تنظیمات شماره‌گذاری ثبت نشده است.'))
          else if (!numbering &&
              start == 0 &&
              history.events.every((row) => row['kind'] == 'created'))
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Text('هنوز تغییری در مشخصات دفتر ثبت ایجاد نشده است.')),
          for (final row in history.events)
            if (kinds[row['kind']] case final label?)
              secretariatSection(
                  row['year'] is int
                      ? '$label — دوره ${toPersianDigits(row['year'])}'
                      : label,
                  Icons.history,
                  AsoudColors.purple,
                  [
                    Text(formatJalaliDateTimeIso((row['at'] as String?) ?? '')),
                    Text('انجام‌دهنده: ${row['actor'] ?? 'نامشخص'}'),
                    for (final change
                        in (row['changes'] as List).whereType<Map>())
                      if (fields[change['field']] case final title?) ...[
                        const Divider(),
                        Text(title,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                            'مقدار قبلی: ${value(change['field'], change['before'])}'),
                        Text(
                            'مقدار جدید: ${value(change['field'], change['after'])}'),
                      ],
                  ]),
          if (history.next case final next?)
            OutlinedButton(
                onPressed: () => setState(() {
                      previous.add(start);
                      start = next;
                    }),
                child: const Text('صفحه بعد')),
          if (previous.isNotEmpty)
            TextButton(
                onPressed: () => setState(() => start = previous.removeLast()),
                child: const Text('صفحه قبل')),
        ],
      );

  void section(bool selected) {
    if (selected == numbering) return;
    setState(() {
      numbering = selected;
      start = 0;
      previous.clear();
    });
  }
}
