import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/app_fields.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../../core/widgets/states.dart';
import '../data/secretariat_repository.dart';
import 'secretariat_form_widgets.dart';

const _filters = {'all': 'کل اعضا', 'Active': 'فعال', 'Ended': 'پایان‌یافته'};
const _searchHint = 'جست‌وجوی نام، سمت، واحد یا کد پرسنلی...';
const _scopeError =
    'دفتر جاری تغییر کرده است. از «دفترهای من» دوباره دفتر را انتخاب کنید.';
const _independent =
    'عضویت به‌تنهایی مجوز ثبت، مشاهده یا تأیید مکاتبات ایجاد نمی‌کند.';
const _reasons = {
  'none': 'عضو اداری؛ بدون امکان اقدام نرم‌افزاری.',
  'disabled': 'حساب غیرفعال؛ بدون امکان اقدام نرم‌افزاری.',
  'ended': 'عضویت پایان یافته؛ فاقد صلاحیت اقدام از طریق این عضویت.',
  'office': 'دسترسی معتبر به دفتر کار وجود ندارد.',
  'person': 'پرسنل فاقد شرایط فعالیت است.',
  'closed': 'دبیرخانه غیرفعال است.',
};

String _account(Map row) => switch (row['account']) {
      'active' => 'حساب فعال',
      'disabled' => 'حساب غیرفعال',
      'none' => 'فاقد حساب کاربری',
      _ => 'اطلاعات حساب در دسترس نیست',
    };
String _label(Map row, String key) => (row[key] as String?) ?? 'تعیین نشده';
String _status(Object? value) =>
    value == 'Active' ? 'عضویت فعال' : 'عضویت پایان‌یافته';
String _count(int value) => toPersianDigits(value);

Future<bool> _confirm(
        BuildContext context, String title, String message) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) =>
          AlertDialog(title: Text(title), content: Text(message), actions: [
        TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('انصراف')),
        FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('تأیید')),
      ]),
    ) ??
    false;

Widget _error(Object failure, VoidCallback retry) => ErrorState(
    failure: failureCanRetry(failure) || failureIsForbidden(failure)
        ? failure
        : failureDetail(failure),
    onRetry: failureCanRetry(failure) ? retry : null);

class _Scope {
  const _Scope(this.company, this.id, this.repository, this.office);
  final String company, id;
  final SecretariatMembershipRepository repository;
  final ValueListenable<String>? office;
  bool get current => office == null || office!.value == company;
  Future<Map> call(String method, [Map<String, dynamic> fields = const {}]) {
    if (!current) return Future.error(_scopeError);
    return repository.membership(method, company, id, fields);
  }
}

class SecretariatMembersPage extends StatelessWidget {
  const SecretariatMembersPage(
      {required this.company,
      required this.id,
      required this.title,
      required this.repository,
      this.currentOffice,
      super.key});
  final String company, id, title;
  final SecretariatMembershipRepository repository;
  final ValueListenable<String>? currentOffice;

  @override
  Widget build(BuildContext context) => _Members(
      scope: _Scope(company, id, repository, currentOffice), title: title);
}

class _Members extends StatefulWidget {
  const _Members({required this.scope, required this.title});
  final _Scope scope;
  final String title;
  @override
  State<_Members> createState() => _MembersState();
}

class _MemberShell extends StatelessWidget {
  const _MemberShell(
      {required this.title,
      required this.subtitle,
      required this.child,
      this.footer});
  final String title, subtitle;
  final Widget child;
  final Widget? footer;
  @override
  Widget build(BuildContext context) {
    final header = AsoudHeader(
        title: title,
        subtitle: subtitle,
        action: const AsoudIconBox(
            icon: Icons.people_outline, color: AsoudColors.purple));
    return Scaffold(
        backgroundColor: AsoudColors.background,
        appBar: PreferredSize(
            preferredSize: header.preferredSize,
            child: ColoredBox(color: AsoudColors.surface, child: header)),
        body: SafeArea(top: false, child: child),
        bottomNavigationBar: footer);
  }
}

class _MembersState extends State<_Members> {
  final search = TextEditingController();
  final expanded = <String>{};
  String filter = 'all';
  List<Map> rows = [];
  Map? info, counts;
  int? next;
  int total = 0, ticket = 0;
  Timer? debounce;
  Object? failure;
  bool loading = true, paging = false, busy = false;

  _Scope get scope => widget.scope;

  @override
  void initState() {
    super.initState();
    scope.office?.addListener(officeChanged);
    unawaited(load());
  }

  void officeChanged() {
    ++ticket;
    debounce?.cancel();
    if (mounted) {
      setState(() {
        info = counts = null;
        rows = [];
        next = null;
      });
    }
    if (scope.current && mounted) unawaited(load());
  }

  @override
  void dispose() {
    scope.office?.removeListener(officeChanged);
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<void> load({bool more = false}) async {
    if (!scope.current || (more && (next == null || loading || paging))) return;
    final serial = ++ticket;
    final start = more ? next! : 0;
    setState(() {
      loading = !more;
      paging = more;
      failure = null;
    });
    try {
      final result = await scope.call('list_members',
          {'status': filter, 'search': search.text.trim(), 'start': start});
      if (!mounted || serial != ticket || !scope.current) return;
      setState(() {
        info = result['secretariat'] as Map;
        counts = result['counts'] as Map;
        total = result['total'] as int;
        next = result['next_start'] as int?;
        rows = [if (more) ...rows, ...(result['items'] as List).cast<Map>()];
      });
    } catch (e) {
      if (mounted && serial == ticket && scope.current) {
        setState(() {
          failure = e;
          rows = [];
          next = null;
        });
      }
    } finally {
      if (mounted && serial == ticket) setState(() => loading = paging = false);
    }
  }

  Future<void> add() async {
    final header = info;
    if (busy || !scope.current || header == null) return;
    setState(() => busy = true);
    final added = await Navigator.of(context).push<int>(MaterialPageRoute(
        builder: (_) => _AddMembers(scope: scope, info: header)));
    if (!mounted) return;
    setState(() => busy = false);
    if (added == null || !scope.current) return;
    debounce?.cancel();
    search.clear();
    filter = 'all';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('${_count(added)} عضو ثبت شد.')));
    await load();
  }

  Future<void> change(Map member) async {
    if (busy || !scope.current) return;
    final ending = member['status'] == 'Active';
    setState(() => busy = true);
    try {
      final accept = await _confirm(
          context,
          ending ? 'پایان عضویت' : 'فعال‌سازی مجدد',
          ending
              ? 'آیا از پایان عضویت ${member['title']} اطمینان دارید؟ سوابق قبلی حذف نخواهند شد.'
              : 'عضویت ${member['title']} مجدداً فعال شود؟ این اقدام مجوز جدیدی ایجاد نمی‌کند.');
      if (!mounted || !accept || !scope.current) return;
      await scope.call(ending ? 'end_membership' : 'reactivate_membership',
          {'member_id': member['id'], 'modified': member['modified']});
      if (!mounted || !scope.current) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text(ending ? 'عضویت پایان یافت.' : 'عضویت دوباره فعال شد.')));
      await load();
    } catch (e) {
      if (mounted && scope.current) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failureDetail(e))));
        await load();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void history(Map member) {
    final header = info;
    if (!scope.current || header == null) return;
    unawaited(Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => _History(scope: scope, info: header, member: member))));
  }

  @override
  Widget build(BuildContext context) => _MemberShell(
        title: 'اعضا و مسئولان',
        subtitle: info?['title'] as String? ?? widget.title,
        child: !scope.current
            ? const ErrorState(failure: _scopeError)
            : info == null
                ? (failure == null
                    ? const Center(child: CircularProgressIndicator())
                    : Center(child: _error(failure!, load)))
                : ListView.builder(
                    key: const PageStorageKey('secretariat-members'),
                    padding: const EdgeInsets.all(14),
                    itemCount: rows.length + 2,
                    itemBuilder: (_, index) {
                      if (index == 0) return heading();
                      if (index <= rows.length) {
                        return memberCard(rows[index - 1]);
                      }
                      if (loading || paging) {
                        return const LinearProgressIndicator();
                      }
                      if (failure != null) return _error(failure!, load);
                      if (rows.isEmpty) {
                        return EmptyState(
                            icon: Icons.people_outline,
                            title: counts?['total'] == 0
                                ? 'هنوز عضوی ثبت نشده است.'
                                : 'عضوی یافت نشد.',
                            description: counts?['total'] == 0
                                ? _independent
                                : 'جست‌وجو یا فیلتر را تغییر دهید.');
                      }
                      if (next != null) {
                        return TextButton(
                            onPressed: () => load(more: true),
                            child: const Text('نمایش موارد بیشتر'));
                      }
                      return const SizedBox.shrink();
                    },
                  ),
      );

  Widget heading() {
    final main = info!['primary_contact'] as String?;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      secretariatSection(info!['title'] as String, Icons.domain_outlined,
          AsoudColors.primary, [
        Text(
            '${info!['code']} · ${(info!['active'] as bool) ? 'فعال' : 'غیرفعال'}'),
        const SizedBox(height: 7),
        const Text('مسئول اصلی دبیرخانه'),
        Text(main ?? 'تعیین نشده',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        if (main != null)
          Text(info!['primary_active'] == true
              ? 'عضویت فعال در دبیرخانه'
              : 'فاقد عضویت فعال در دبیرخانه'),
      ]),
      Row(children: [
        for (final (key, countKey, icon, color) in [
          ('all', 'total', Icons.people_outline, AsoudColors.primary),
          ('Active', 'active', Icons.person_outline, AsoudColors.success),
          ('Ended', 'ended', Icons.person_remove_outlined, AsoudColors.warning),
        ])
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Material(
                    color: color.withValues(alpha: .08),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                            color: filter == key ? color : AsoudColors.border)),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        debounce?.cancel();
                        filter = key;
                        unawaited(load());
                      },
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(children: [
                            Icon(icon, color: color, size: 19),
                            Text(_count(counts![countKey] as int)),
                            Text(_filters[key]!,
                                style: const TextStyle(fontSize: 11)),
                          ])),
                    ),
                  ))),
      ]),
      const SizedBox(height: 8),
      if (info!['can_manage'] == true)
        FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AsoudColors.primary),
            onPressed: busy ? null : add,
            icon: const Icon(Icons.person_add_outlined),
            label: const Text('افزودن عضو جدید')),
      const SizedBox(height: 8),
      AppTextField(
          label: '',
          hint: _searchHint,
          controller: search,
          maxLength: 120,
          counterText: '',
          prefixIcon: const Icon(Icons.search),
          onChanged: (_) {
            ++ticket;
            debounce?.cancel();
            setState(() {
              rows = [];
              next = null;
              loading = true;
            });
            debounce = Timer(
                const Duration(milliseconds: 300), () => unawaited(load()));
          }),
      const SizedBox(height: 10),
      AsoudSectionTitle(
          title: 'فهرست اعضا', subtitle: '${_count(total)} نتیجه'),
    ]);
  }

  Widget memberCard(Map member) {
    final id = member['id'] as String;
    final active = member['status'] == 'Active';
    final reasons = (member['reasons'] as List).cast<String>();
    return secretariatSection(
        member['title'] as String, Icons.person_outline, AsoudColors.purple, [
      Text('کد پرسنلی: ${toPersianDigits(_label(member, 'code'))}'),
      Align(
          alignment: AlignmentDirectional.centerStart,
          child: Chip(
              label: Text(_status(member['status'])),
              backgroundColor: active
                  ? AsoudColors.successSurface
                  : AsoudColors.warningSurface)),
      Text('واحد سازمانی: ${_label(member, 'unit')}'),
      Text('سمت سازمانی: ${_label(member, 'designation')}'),
      Text('وضعیت حساب: ${_account(member)}'),
      const SizedBox(height: 6),
      if (reasons.isEmpty)
        const Text('شرایط پایه عضویت و حساب برقرار است.')
      else
        for (final reason in reasons)
          if (_reasons.containsKey(reason)) Text(_reasons[reason]!),
      const SizedBox(height: 8),
      Wrap(spacing: 6, children: [
        OutlinedButton(
            onPressed: () => setState(() {
                  if (!expanded.remove(id)) expanded.add(id);
                }),
            child: const Text('جزئیات عضویت')),
        if (info!['can_manage'] == true)
          FilledButton.tonal(
              style: FilledButton.styleFrom(
                  backgroundColor: active
                      ? AsoudColors.warningSurface
                      : AsoudColors.primary.withValues(alpha: .09),
                  foregroundColor:
                      active ? AsoudColors.warning : AsoudColors.primary),
              onPressed: busy ? null : () => change(member),
              child: Text(active ? 'پایان عضویت' : 'فعال‌سازی مجدد')),
      ]),
      if (expanded.contains(id)) ...[
        const Divider(),
        Text('دبیرخانه: ${info!['title']}'),
        Text('دفتر کار: ${info!['company_name']}'),
        Text(_status(member['status'])),
        const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text(_independent)),
        OutlinedButton(
            onPressed: () => history(member),
            child: const Text('مشاهده تاریخچه عضویت')),
      ],
    ]);
  }
}

class _AddMembers extends StatefulWidget {
  const _AddMembers({required this.scope, required this.info});
  final _Scope scope;
  final Map info;
  @override
  State<_AddMembers> createState() => _AddMembersState();
}

class _AddMembersState extends State<_AddMembers> {
  final search = TextEditingController();
  final selected = <String, Map>{};
  List<Map> rows = [];
  int? next;
  int ticket = 0;
  Timer? debounce;
  Object? failure, saveError;
  bool loading = true, saving = false, asking = false, canPop = false;
  _Scope get scope => widget.scope;

  @override
  void initState() {
    super.initState();
    scope.office?.addListener(officeChanged);
    unawaited(load());
  }

  void officeChanged() {
    ++ticket;
    debounce?.cancel();
    if (mounted) {
      setState(() {
        rows = [];
        next = null;
      });
    }
    if (scope.current && mounted) unawaited(load());
  }

  @override
  void dispose() {
    scope.office?.removeListener(officeChanged);
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<void> load({bool more = false}) async {
    if (!scope.current || (more && (next == null || loading))) return;
    final serial = ++ticket;
    final start = more ? next! : 0;
    setState(() {
      loading = true;
      failure = null;
    });
    try {
      final response = await scope.call(
          'list_candidates', {'search': search.text.trim(), 'start': start});
      if (!mounted || serial != ticket || !scope.current) return;
      setState(() {
        rows = [if (more) ...rows, ...(response['items'] as List).cast<Map>()];
        next = response['next_start'] as int?;
      });
    } catch (e) {
      if (mounted && serial == ticket) setState(() => failure = e);
    } finally {
      if (mounted && serial == ticket) setState(() => loading = false);
    }
  }

  void leave([int? added]) {
    setState(() => canPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(added);
    });
  }

  Future<void> cancel() async {
    if (saving || asking || canPop) return;
    if (selected.isEmpty) return leave();
    asking = true;
    final accept = await _confirm(
        context, 'انصراف از افزودن اعضا؟', 'افراد انتخاب‌شده ثبت نخواهند شد.');
    asking = false;
    if (mounted && accept) leave();
  }

  Future<void> save() async {
    if (saving || asking || canPop || selected.isEmpty || !scope.current) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      saving = true;
      saveError = null;
    });
    try {
      final result = await scope
          .call('add_members', {'employees': selected.keys.toList()});
      if (!mounted) return;
      setState(() => saving = false);
      if (scope.current) leave(result['added'] as int);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          saveError = e;
        });
      }
    }
  }

  void toggle(Map row) {
    final id = row['id'] as String;
    if (saving) return;
    if (!selected.containsKey(id) && selected.length == 30) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('حداکثر ۳۰ نفر را در یک نوبت انتخاب کنید.')));
      return;
    }
    setState(() {
      if (selected.remove(id) == null) selected[id] = row;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope<int>(
        canPop: canPop,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(cancel());
        },
        child: _MemberShell(
          title: 'افزودن اعضا',
          subtitle: widget.info['title'] as String,
          footer: !scope.current
              ? null
              : SafeArea(
                  top: false,
                  child: Container(
                    color: AsoudColors.surface,
                    padding: const EdgeInsets.all(12),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      if (saveError != null)
                        Text(failureDetail(saveError),
                            style: const TextStyle(color: AsoudColors.danger)),
                      Row(children: [
                        Expanded(
                            child: OutlinedButton(
                                onPressed: saving ? null : cancel,
                                child: const Text('انصراف'))),
                        const SizedBox(width: 8),
                        Expanded(
                            flex: 2,
                            child: FilledButton(
                                style: FilledButton.styleFrom(
                                    backgroundColor: AsoudColors.primary),
                                onPressed:
                                    selected.isEmpty || saving ? null : save,
                                child: saving
                                    ? const SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2))
                                    : Text(selected.length < 2
                                        ? 'افزودن عضو'
                                        : 'افزودن ${_count(selected.length)} عضو'))),
                      ]),
                    ]),
                  )),
          child: !scope.current
              ? const ErrorState(failure: _scopeError)
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: rows.length + 2,
                  itemBuilder: (_, i) {
                    if (i == 0) {
                      return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            secretariatSection(widget.info['title'] as String,
                                Icons.domain_outlined, AsoudColors.primary, [
                              Text('دفتر کار: ${widget.info['company_name']}'),
                            ]),
                            AppTextField(
                                label: '',
                                hint: _searchHint,
                                controller: search,
                                enabled: !saving,
                                maxLength: 120,
                                counterText: '',
                                prefixIcon: const Icon(Icons.search),
                                onChanged: (_) {
                                  ++ticket;
                                  debounce?.cancel();
                                  setState(() {
                                    rows = [];
                                    next = null;
                                    loading = true;
                                  });
                                  debounce = Timer(
                                      const Duration(milliseconds: 300),
                                      () => unawaited(load()));
                                }),
                            const SizedBox(height: 8),
                            secretariatSection(
                                'افراد انتخاب‌شده · ${_count(selected.length)}',
                                Icons.people_outline,
                                AsoudColors.primary, [
                              if (selected.isEmpty)
                                const Text('هنوز شخصی انتخاب نشده است.')
                              else
                                Wrap(spacing: 5, runSpacing: 4, children: [
                                  for (final person in selected.values)
                                    InputChip(
                                        label: Text(person['title'] as String),
                                        onDeleted: saving
                                            ? null
                                            : () => toggle(person)),
                                ]),
                            ]),
                          ]);
                    }
                    if (i <= rows.length) {
                      final row = rows[i - 1];
                      final picked = selected.containsKey(row['id']);
                      return Card(
                          color: AsoudColors.surface,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                  color: picked
                                      ? AsoudColors.primary
                                      : AsoudColors.border)),
                          child: CheckboxListTile(
                            value: picked,
                            onChanged: saving ? null : (_) => toggle(row),
                            secondary: const AsoudIconBox(
                                icon: Icons.person_outline,
                                color: AsoudColors.purple,
                                size: 30),
                            title: Text(row['title'] as String),
                            subtitle: Text([
                              'کد پرسنلی: ${toPersianDigits(_label(row, 'code'))}',
                              'واحد: ${_label(row, 'unit')} · سمت: ${_label(row, 'designation')}',
                              _account(row),
                              if (row['is_primary'] == true)
                                'مسئول اصلی دبیرخانه',
                            ].join('\n')),
                          ));
                    }
                    if (loading) return const LinearProgressIndicator();
                    if (failure != null) return _error(failure!, load);
                    if (next != null) {
                      return TextButton(
                          onPressed: saving ? null : () => load(more: true),
                          child: const Text('نمایش موارد بیشتر'));
                    }
                    if (rows.isEmpty) {
                      return const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text('پرسنل قابل افزودن پیدا نشد.'));
                    }

                    return const SizedBox.shrink();
                  }),
        ),
      );
}

class _History extends StatefulWidget {
  const _History(
      {required this.scope, required this.info, required this.member});
  final _Scope scope;
  final Map info, member;
  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  List<Map> events = [];
  bool loading = true;
  int? next;
  int ticket = 0;
  Object? failure;
  _Scope get scope => widget.scope;

  @override
  void initState() {
    super.initState();
    scope.office?.addListener(officeChanged);
    unawaited(load());
  }

  @override
  void dispose() {
    scope.office?.removeListener(officeChanged);
    super.dispose();
  }

  void officeChanged() {
    ++ticket;
    if (mounted) {
      setState(() {
        events = [];
        next = null;
      });
    }
    if (scope.current && mounted) unawaited(load());
  }

  Future<void> load({bool more = false}) async {
    if (!scope.current || (more && (next == null || loading))) return;
    final serial = ++ticket;
    setState(() {
      loading = true;
      failure = null;
    });
    try {
      final data = await scope.call('get_history',
          {'member_id': widget.member['id'], 'start': more ? next : 0});
      if (!mounted || serial != ticket || !scope.current) return;
      setState(() {
        events = [if (more) ...events, ...(data['events'] as List).cast<Map>()];
        next = data['next_start'] as int?;
      });
    } catch (e) {
      if (mounted && serial == ticket) setState(() => failure = e);
    } finally {
      if (mounted && serial == ticket) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => _MemberShell(
        title: 'تاریخچه عضویت',
        subtitle: widget.member['title'] as String,
        child: !scope.current
            ? const ErrorState(failure: _scopeError)
            : ListView.builder(
                padding: const EdgeInsets.all(14),
                itemCount: events.length + 2,
                itemBuilder: (_, i) {
                  if (i == 0) {
                    return secretariatSection(
                        widget.member['title'] as String,
                        Icons.person_outline,
                        AsoudColors.purple,
                        [Text('دبیرخانه: ${widget.info['title']}')]);
                  }
                  if (i <= events.length) {
                    final event = events[i - 1];
                    final heading = switch (event['event']) {
                      'ended' => 'پایان عضویت',
                      'reactivated' => 'فعال‌سازی مجدد',
                      _ => 'ایجاد عضویت',
                    };
                    return secretariatSection(
                        heading, Icons.history, AsoudColors.primary, [
                      Text(formatJalaliDateTimeIso(
                          (event['at'] as String).replaceFirst(' ', 'T'))),
                      Text('انجام‌دهنده: ${event['actor']}'),
                      if (event['before'] != null)
                        Text(
                            'از ${_status(event['before'])} به ${_status(event['after'])}'),
                    ]);
                  }
                  if (loading) return const LinearProgressIndicator();
                  if (failure != null) return _error(failure!, load);
                  if (next != null) {
                    return TextButton(
                        onPressed: () => load(more: true),
                        child: const Text('نمایش موارد بیشتر'));
                  }
                  return const Text(
                      'نمایش تغییرات قبلی به تاریخچهٔ ثبت‌شده در سرور محدود است.');
                }),
      );
}
