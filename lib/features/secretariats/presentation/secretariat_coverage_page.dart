import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../../core/widgets/states.dart';
import '../data/secretariat_repository.dart';
import 'secretariat_form_widgets.dart';

const _scopeMessage =
    'دفتر جاری تغییر کرده است. از «دفترهای من» دوباره دفتر را انتخاب کنید.';
const _effect =
    'تغییر حوزه فعالیت، اعضای دبیرخانه، سمت سازمانی، مجوزهای کاربران و سوابق قبلی مکاتبات را تغییر نمی‌دهد.';

String _issue(SecretariatCoverageUnit unit) => switch (unit.issue) {
      'disabled' => 'واحد غیرفعال است',
      'branch' => 'پوشش شعبهٔ قبلی',
      'unavailable' => 'حذف‌شده، خارج از دفتر یا غیرقابل‌مشاهده',
      _ => '',
    };

Widget _summary(bool whole, List<SecretariatCoverageUnit> units,
        {bool proposed = false}) =>
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (whole)
          Text(proposed ? 'تمام واحدهای سازمانی دفتر کار' : 'کل دفتر کار')
        else if (units.isEmpty)
          const Text('هنوز واحدی انتخاب نشده است.'),
        for (final unit in units)
          Text(
              _issue(unit).isEmpty
                  ? unit.title
                  : '${unit.title} — ${_issue(unit)}',
              style: TextStyle(
                  color: unit.issue == null ? null : AsoudColors.warning)),
      ],
    );

class _CoverageShell extends StatelessWidget {
  const _CoverageShell(this.title, this.subtitle, this.body,
      {this.footer, this.history = false});
  final String title, subtitle;
  final Widget body;
  final Widget? footer;
  final bool history;

  @override
  Widget build(BuildContext context) {
    final header = AsoudHeader(
        title: title,
        subtitle: subtitle,
        action: AsoudIconBox(
            icon: history ? Icons.history : Icons.account_tree_outlined,
            color: history ? AsoudColors.purple : AsoudColors.cyan));
    return Scaffold(
      backgroundColor: AsoudColors.background,
      appBar: PreferredSize(
        preferredSize: header.preferredSize,
        child: DecoratedBox(
          decoration: const BoxDecoration(
              color: AsoudColors.surface,
              border: Border(bottom: BorderSide(color: AsoudColors.border))),
          child: header,
        ),
      ),
      body: SafeArea(top: false, child: body),
      bottomNavigationBar: footer,
    );
  }
}

class SecretariatCoveragePage extends StatefulWidget {
  const SecretariatCoveragePage({
    required this.company,
    required this.id,
    required this.title,
    required this.repository,
    this.currentOffice,
    super.key,
  });
  final String company, id, title;
  final SecretariatCoverageRepository repository;
  final ValueListenable<String>? currentOffice;

  @override
  State<SecretariatCoveragePage> createState() =>
      _SecretariatCoveragePageState();
}

class _SecretariatCoveragePageState extends State<SecretariatCoveragePage> {
  SecretariatCoverageData? data;
  final search = TextEditingController();
  final selected = <String>{}, draft = <String>{};
  Map<String, SecretariatCoverageUnit> originals = {};
  bool whole = true,
      picker = false,
      loading = true,
      saving = false,
      confirming = false,
      allowExit = false,
      verify = false,
      refreshed = false;
  Object? failure;
  int ticket = 0;

  bool get current =>
      widget.currentOffice == null ||
      widget.currentOffice!.value == widget.company;
  bool get busy => saving || loading || confirming;
  bool get changed =>
      data != null &&
      (whole != data!.current.wholeOffice ||
          (!whole && !setEquals(selected, originals.keys.toSet())));
  Map<String, SecretariatChoice> get options =>
      {for (final unit in data!.options) unit.id: unit};
  bool get valid =>
      whole || (selected.isNotEmpty && selected.every(options.containsKey));
  List<SecretariatCoverageUnit> get proposed => [
        for (final key in selected)
          if (options[key] case final unit?)
            SecretariatCoverageUnit(unit.id, unit.title, null)
          else
            originals[key] ??
                const SecretariatCoverageUnit(
                    null, 'واحد دیگر قابل انتخاب نیست', 'unavailable'),
      ];

  @override
  void initState() {
    super.initState();
    widget.currentOffice?.addListener(officeChanged);
    unawaited(load());
  }

  @override
  void dispose() {
    widget.currentOffice?.removeListener(officeChanged);
    search.dispose();
    super.dispose();
  }

  void officeChanged() {
    ++ticket;
    setState(() {
      data = null;
      originals = {};
      selected.clear();
      draft.clear();
      failure = null;
      picker = saving = verify = false;
    });
    if (current) unawaited(load());
  }

  Future<void> load({bool rebase = false}) async {
    if (!current) return;
    final serial = ++ticket;
    setState(() => loading = true);
    try {
      final next = await widget.repository.coverage(widget.company, widget.id);
      if (!mounted || !current || serial != ticket) return;
      setState(() {
        refreshed |= rebase && next.revision != data?.revision;
        data = next;
        originals = {
          for (final (i, unit) in next.current.units.indexed)
            unit.id ?? 'legacy:$i': unit,
        };
        if (!rebase) {
          whole = next.current.wholeOffice;
          selected
            ..clear()
            ..addAll(originals.keys);
        } else {
          // Do not silently reinterpret unresolved IDs after a refresh.
          selected.removeWhere((key) => key.startsWith('legacy:'));
          selected
              .addAll(originals.keys.where((key) => key.startsWith('legacy:')));
        }
        draft
          ..clear()
          ..addAll(selected);
        picker = verify = false;
        failure = rebase
            ? 'اطلاعات فعلی سرور دریافت شد؛ انتخاب‌ها را قبل از ذخیره دوباره بررسی کنید.'
            : null;
      });
    } catch (error) {
      if (mounted && current && serial == ticket) {
        setState(() => failure = error);
      }
    } finally {
      if (mounted && serial == ticket) setState(() => loading = false);
    }
  }

  void leave([String? result]) {
    setState(() => allowExit = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.of(context).pop(result ?? (refreshed ? 'refresh' : null));
      }
    });
  }

  Future<bool> confirm(String title, Widget content, String accept) async =>
      await showDialog<bool>(
          context: context,
          builder: (dialog) =>
              AlertDialog(title: Text(title), content: content, actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialog, false),
                    child: const Text('ادامه ویرایش')),
                FilledButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: Text(accept)),
              ])) ??
      false;

  Future<void> cancel() async {
    if (saving || confirming || allowExit) return;
    if (!changed && (!picker || setEquals(selected, draft))) return leave();
    confirming = true;
    final discard = await confirm('انصراف از تغییرات؟',
        const Text('تغییرات ذخیره‌نشده از بین خواهند رفت.'), 'انصراف');
    confirming = false;
    if (mounted && discard) leave();
  }

  Future<void> save() async {
    final baseline = data;
    if (busy ||
        baseline == null ||
        !baseline.canEdit ||
        !changed ||
        !valid ||
        !current ||
        picker ||
        verify ||
        allowExit) {
      return;
    }
    confirming = true;
    final serial = ticket;
    final accept = await confirm(
        'تأیید تغییر حوزه فعالیت',
        SingleChildScrollView(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              const Text('پوشش قبلی:',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              _summary(baseline.current.wholeOffice, baseline.current.units),
              const SizedBox(height: 8),
              const Text('پوشش جدید:',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              _summary(whole, proposed, proposed: true),
              const SizedBox(height: 8),
              const Text('آیا از تغییر محدوده پوشش دبیرخانه اطمینان دارید؟'),
            ])),
        'تأیید تغییر');
    confirming = false;
    if (!mounted || !accept || !current || serial != ticket) return;
    setState(() {
      saving = true;
      failure = null;
    });
    try {
      await widget.repository.updateCoverage(widget.company, widget.id,
          revision: baseline.revision,
          wholeOffice: whole,
          departments: whole ? [] : selected.toList());
      if (mounted && current && serial == ticket) leave('saved');
    } catch (error) {
      if (!mounted || !current || serial != ticket) return;
      setState(() {
        failure = error;
        verify = error is ApiException &&
            (error.code == 'SECRETARIAT_COVERAGE_CONFLICT' ||
                error.kind == ApiFailureKind.conflict ||
                {
                  ApiFailureKind.timeout,
                  ApiFailureKind.network,
                  ApiFailureKind.server,
                  ApiFailureKind.protocol,
                  ApiFailureKind.cancelled
                }.contains(error.kind));
      });
    } finally {
      if (mounted && serial == ticket) setState(() => saving = false);
    }
  }

  Widget option(bool value, String label, String description, IconData icon) =>
      Material(
        color: whole == value ? const Color(0xFFF0F7FF) : Colors.white,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
                color:
                    whole == value ? AsoudColors.primary : AsoudColors.border)),
        child: ListTile(
          dense: true,
          selected: whole == value,
          leading: Icon(icon, color: AsoudColors.cyan),
          title: Text(label),
          subtitle: Text(description),
          trailing: Icon(
              whole == value
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 18),
          onTap: busy
              ? null
              : () => setState(() {
                    whole = value;
                    picker = false;
                  }),
        ),
      );

  void history(SecretariatCoverageData item) {
    unawaited(Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => _HistoryPage(widget: widget, title: item.title),
    )));
  }

  @override
  Widget build(BuildContext context) {
    final item = data;
    return PopScope<String>(
      canPop: allowExit,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) unawaited(cancel());
      },
      child: _CoverageShell(
        'حوزه فعالیت',
        item?.title ?? widget.title,
        !current
            ? const ErrorState(failure: _scopeMessage)
            : item == null
                ? (loading
                    ? const Center(child: CircularProgressIndicator())
                    : ErrorState(
                        failure: failureDetail(failure),
                        onRetry: failureCanRetry(failure) ? load : null))
                : ListView(padding: const EdgeInsets.all(14), children: [
                    secretariatSection(item.title, Icons.domain_outlined,
                        AsoudColors.primary, [
                      Text(item.code),
                      Text(item.active ? 'فعال' : 'غیرفعال'),
                      Text(item.office),
                    ]),
                    if (item.canEdit)
                      secretariatSection('نوع پوشش دبیرخانه',
                          Icons.account_tree_outlined, AsoudColors.cyan, [
                        option(
                            true,
                            'کل دفتر کار',
                            'پوشش تمام واحدهای سازمانی دفتر جاری',
                            Icons.domain_outlined),
                        const SizedBox(height: 7),
                        option(
                            false,
                            'پوشش انتخابی',
                            'پوشش واحدهای سازمانی مشخص',
                            Icons.account_tree_outlined),
                        if (!whole) ...[
                          ...secretariatUnitPicker(
                            units: item.options,
                            departments: selected,
                            draftDepartments: draft,
                            unitOpen: picker,
                            saving: busy,
                            unitSearch: search,
                            setState: setState,
                            coverageStyle: true,
                            togglePicker: () => setState(() {
                              picker = !picker;
                              search.clear();
                              draft
                                ..clear()
                                ..addAll(selected);
                            }),
                            confirmSelection: () => setState(() {
                              selected
                                ..clear()
                                ..addAll(draft);
                              picker = false;
                            }),
                          ),
                          for (final key in selected
                              .where((key) => !options.containsKey(key)))
                            InputChip(
                              backgroundColor: AsoudColors.warningSurface,
                              label: Text(originals[key]?.title ??
                                  'واحد دیگر قابل انتخاب نیست'),
                              onDeleted: busy
                                  ? null
                                  : () => setState(() {
                                        selected.remove(key);
                                        draft.remove(key);
                                      }),
                            ),
                          if (selected.isEmpty)
                            const Text('حداقل یک واحد سازمانی انتخاب کنید.'),
                          if (selected.isNotEmpty && !valid)
                            const Text(
                                'پیش از ذخیره، واحدهای نامعتبر را از انتخاب پیشنهادی بردارید.'),
                        ],
                      ]),
                    if (item.hasBranch)
                      const Text(
                          'به‌دلیل وجود پوشش شعبهٔ قبلی، تغییر پوشش در این فرم ممکن نیست. هیچ ردیفی حذف نمی‌شود.',
                          style: TextStyle(color: AsoudColors.warning)),
                    secretariatSection('محدوده پوشش', Icons.list_alt_outlined,
                        AsoudColors.primary, [
                      const Text('پوشش ثبت‌شده فعلی',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      _summary(item.current.wholeOffice, item.current.units),
                      if (item.current.wholeOffice &&
                          item.current.units.isNotEmpty)
                        _summary(false, item.current.units),
                      if (changed) ...[
                        const Divider(),
                        const Text('پوشش پیشنهادی جدید',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        _summary(whole, proposed, proposed: true),
                      ],
                      const SizedBox(height: 8),
                      const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline,
                                color: AsoudColors.primary, size: 18),
                            SizedBox(width: 6),
                            Expanded(
                                child: Text(_effect,
                                    style: TextStyle(
                                        color: AsoudColors.muted,
                                        fontSize: 12))),
                          ]),
                    ]),
                    Card(
                      color: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                          side: const BorderSide(color: AsoudColors.border)),
                      child: ListTile(
                        onTap: busy ? null : () => history(item),
                        leading: const AsoudIconBox(
                            icon: Icons.history, color: AsoudColors.purple),
                        title: const Text('تاریخچه تغییرات حوزه فعالیت'),
                        subtitle: const Text('مشاهده تغییرات ثبت‌شده'),
                        trailing: const Icon(Icons.chevron_left),
                      ),
                    ),
                    if (failure != null)
                      Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(failureDetail(failure))),
                    if (verify)
                      OutlinedButton(
                          onPressed: busy ? null : () => load(rebase: true),
                          child: const Text('بررسی وضعیت فعلی سرور')),
                  ]),
        footer: !current || item == null || !item.canEdit
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                  child: Row(children: [
                    Expanded(
                        child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: AsoudColors.primary),
                      onPressed: changed && valid && !busy && !verify && !picker
                          ? save
                          : null,
                      icon: saving
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.check),
                      label: const Text('ذخیره تغییرات'),
                    )),
                    const SizedBox(width: 8),
                    OutlinedButton(
                        onPressed: saving ? null : cancel,
                        child: const Text('انصراف')),
                  ]),
                ),
              ),
      ),
    );
  }
}

class _HistoryPage extends StatefulWidget {
  const _HistoryPage({required this.widget, required this.title});
  final SecretariatCoveragePage widget;
  final String title;
  @override
  State<_HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<_HistoryPage> {
  late Future<Map> result = load();
  bool get current =>
      widget.widget.currentOffice == null ||
      widget.widget.currentOffice!.value == widget.widget.company;
  Future<Map> load() => widget.widget.repository
      .coverageHistory(widget.widget.company, widget.widget.id);

  @override
  void initState() {
    super.initState();
    widget.widget.currentOffice?.addListener(officeChanged);
  }

  void officeChanged() => setState(() {
        if (current) result = load();
      });

  @override
  void dispose() {
    widget.widget.currentOffice?.removeListener(officeChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _CoverageShell(
      'تاریخچه حوزه فعالیت',
      widget.title,
      !current
          ? const ErrorState(failure: _scopeMessage)
          : FutureBuilder<Map>(
              future: result,
              builder: (_, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return ErrorState(
                      failure: failureDetail(snapshot.error),
                      onRetry: failureCanRetry(snapshot.error)
                          ? () => setState(() {
                                result = load();
                              })
                          : null);
                }
                final wire = snapshot.requireData;
                final events = wire['events'] as List;
                return ListView(padding: const EdgeInsets.all(14), children: [
                  secretariatSection(wire['title'] as String, Icons.history,
                      AsoudColors.purple, [Text(wire['code'] as String)]),
                  if (wire['partial'] == true)
                    const Text(
                        'بخشی از تاریخچه از منبع معتبر قابل بازیابی نیست.'),
                  if (events.isEmpty && wire['partial'] != true)
                    const Text(
                        'در تاریخچهٔ در دسترس، تغییری برای حوزه فعالیت پیدا نشد.'),
                  for (final event in events)
                    secretariatSection('تغییر حوزه فعالیت', Icons.history,
                        AsoudColors.purple, [
                      Text(formatJalaliDateTimeIso(
                          (event['at'] as String).replaceFirst(' ', 'T'))),
                      Text('انجام‌دهنده: ${event['actor']}'),
                      for (final (key, label) in const [
                        ('before', 'پوشش قبلی'),
                        ('after', 'پوشش جدید')
                      ]) ...[
                        const SizedBox(height: 7),
                        Text(label,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        _historySide(event[key] as Map),
                      ],
                    ]),
                  const Text(
                      'فقط سوابق در دسترس Version نمایش داده می‌شوند. عنوان واحدها عنوان فعلی است؛ نام تاریخی ذخیره نشده است.'),
                ]);
              },
            ),
      history: true);

  Widget _historySide(Map row) {
    final snapshot = SecretariatCoverageSnapshot.fromMap(row);
    return _summary(snapshot.wholeOffice, snapshot.units);
  }
}
