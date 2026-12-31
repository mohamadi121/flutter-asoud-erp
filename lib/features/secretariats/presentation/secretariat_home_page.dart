import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/offline/offline_sync_service.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../hr/data/correspondence_repository.dart';
import '../../hr/presentation/pages/correspondence_page.dart';
import '../data/secretariat_registers.dart';
import '../data/secretariat_repository.dart';
import '../data/letter_repository.dart';
import 'letter_editor.dart';
import 'letter_pages.dart';
import 'secretariat_coverage_page.dart';
import 'secretariat_members_page.dart';
import 'secretariat_registers_page.dart';
import 'secretariat_settings_page.dart';
import 'secretariats_page.dart';

const _blue = AsoudColors.primaryDark;
const _green = AsoudColors.success;
const _purple = Color(0xFF7543A3);
const _amber = Color(0xFF996411);
const _teal = Color(0xFF087F88);
const _brick = Color(0xFFA65A37);
const _indigo = Color(0xFF505F9E);

enum _Action {
  directory,
  members,
  coverage,
  registers,
  correspondence,
  correspondenceDrafts,
  correspondenceArchive,
  incoming,
  outgoing,
  newIncoming, incomingLetters, pendingReferral, pendingRegistration,
  outgoingLetters, pendingSend, receive, send, deliveryHistory,
  pendingAction, awaitingResponse, deliveryFollowup, incomingArchive,
  outgoingArchive, report, performance, newOutgoing
}

typedef _Sub = (String, IconData, _Action?);
typedef _Group = (String, IconData, Color, List<_Sub>);

const _groups = <_Group>[
  (
    'نامه‌های وارده',
    Icons.mark_email_unread_outlined,
    _green,
    [
      ('ثبت نامه وارده', Icons.edit_note, _Action.newIncoming),
      ('فهرست نامه‌های وارده', Icons.list_alt_outlined, _Action.incomingLetters),
      ('در انتظار ارجاع', Icons.forward_to_inbox_outlined, _Action.pendingReferral),
    ]
  ),
  (
    'نامه‌های صادره',
    Icons.send_outlined,
    _blue,
    [
      ('پیش‌نویس نامه صادره', Icons.edit_note, _Action.newOutgoing),
      ('در انتظار ثبت رسمی', Icons.assignment_outlined, _Action.pendingRegistration),
      ('فهرست نامه‌های صادره', Icons.list_alt_outlined, _Action.outgoingLetters),
      ('در انتظار ارسال', Icons.outbox_outlined, _Action.pendingSend),
    ]
  ),
  (
    'مکاتبات داخلی',
    Icons.swap_horiz_rounded,
    _purple,
    [
      ('پیش‌نویس مکاتبات داخلی', Icons.assignment_outlined, _Action.correspondenceDrafts),
      ('مکاتبات داخلی', Icons.forum_outlined, _Action.correspondence),
    ]
  ),
  (
    'ثبت دریافت و ارسال',
    Icons.approval_outlined,
    _teal,
    [
      ('ثبت دریافت', Icons.move_to_inbox_outlined, _Action.receive),
      ('ثبت ارسال', Icons.outbox_outlined, _Action.send),
      ('سوابق دریافت و ارسال', Icons.history, _Action.deliveryHistory),
    ]
  ),
  (
    'پیگیری مکاتبات',
    Icons.checklist_rounded,
    _amber,
    [
      ('در انتظار اقدام', Icons.pending_actions_outlined, _Action.pendingAction),
      ('در انتظار پاسخ', Icons.reply_rounded, _Action.awaitingResponse),
      ('پیگیری تحویل نامه', Icons.local_shipping_outlined, _Action.deliveryFollowup),
    ]
  ),
  (
    'بایگانی مکاتبات',
    Icons.inventory_2_outlined,
    _brick,
    [
      ('بایگانی وارده', Icons.archive_outlined, _Action.incomingArchive),
      ('بایگانی صادره', Icons.inventory_2_outlined, _Action.outgoingArchive),
      ('بایگانی داخلی', Icons.folder_outlined, _Action.correspondenceArchive),
    ]
  ),
  (
    'دفاتر ثبت',
    Icons.menu_book_outlined,
    _indigo,
    [
      ('دفتر ثبت وارده', Icons.move_to_inbox_outlined, _Action.incoming),
      ('دفتر ثبت صادره', Icons.outbox_outlined, _Action.outgoing),
      ('دفتر ثبت داخلی', Icons.menu_book_outlined, null),
    ]
  ),
  (
    'گزارش‌ها و نظارت',
    Icons.bar_chart_rounded,
    _green,
    [
      ('گزارش مکاتبات', Icons.insert_chart_outlined, _Action.report),
      ('گزارش عملکرد دبیرخانه', Icons.analytics_outlined, _Action.performance),
    ]
  ),
  (
    'تنظیمات دبیرخانه',
    Icons.settings_outlined,
    _blue,
    [
      ('مدیریت دبیرخانه‌ها', Icons.domain_outlined, _Action.directory),
      ('مدیریت اعضا', Icons.groups_outlined, _Action.members),
      ('حوزه فعالیت', Icons.account_tree_outlined, _Action.coverage),
      ('مدیریت دفاتر ثبت', Icons.menu_book_outlined, _Action.registers),
    ]
  ),
];

const _stats = [
  ('در انتظار ثبت', Icons.assignment_outlined, _blue),
  ('در انتظار ارجاع', Icons.fast_forward_rounded, _amber),
  ('در انتظار ارسال', Icons.send_outlined, _purple),
  ('دریافتی امروز', Icons.inbox_outlined, _green),
];

class SecretariatHomePage extends StatefulWidget {
  const SecretariatHomePage({
    required this.company,
    required this.repository,
    this.syncService,
    super.key,
  });

  final String company;
  final SecretariatRepository repository;
  final OfflineSyncService? syncService;

  @override
  State<SecretariatHomePage> createState() => _SecretariatHomePageState();
}

class _SecretariatHomePageState extends State<SecretariatHomePage> {
  late final _office = ValueNotifier(widget.company);
  List<SecretariatEntry> _entries = const [];
  SecretariatEntry? _selected;
  Future<SecretariatDetails>? _details;
  Object? _error;
  bool _loading = true;
  bool _canSettings = false, _canLetters = false, _canInternal = false, _canDraft = false;
  int _loadVersion = 0;
  Map<String, dynamic>? _metrics;
  Object? _metricsError;
  StreamSubscription<bool>? _session;

  @override
  void initState() {
    super.initState();
    final repository = widget.repository;
    if (repository is ServerSecretariatRepository) {
      _session = LetterRepository(repository.client, widget.company).accessChanges.listen((_) {
        if (mounted) {
          setState(() {
            _loadVersion++;
            _entries = [];
            _selected = null;
            _details = null;
            _canSettings = _canLetters = _canInternal = _canDraft = false;
            _metrics = null;
          });
        }
      });
    }
    _load();
  }

  @override
  void didUpdateWidget(covariant SecretariatHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.company != oldWidget.company ||
        widget.repository != oldWidget.repository) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _office.value = widget.company;
      });
      _load(keepSelection: false);
    }
  }

  @override
  void dispose() {
    _session?.cancel();
    _office.dispose();
    super.dispose();
  }

  Future<void> _load({bool keepSelection = true}) async {
    final oldId = keepSelection ? _selected?.id : null;
    final company = widget.company;
    final repository = widget.repository;
    final version = ++_loadVersion;
    setState(() {
      _loading = true;
      _canSettings = _canLetters = _canInternal = _canDraft = false;
      _error = null;
      _entries = const [];
      _selected = null;
      _details = null;
      _metrics = null;
      _metricsError = null;
    });
    try {
      SecretariatPageData? scope;
      final entries = await loadActiveSecretariats(repository, company,
          onScope: (value) => scope = value,
          isCurrent: () => mounted && version == _loadVersion);
      if (!mounted || version != _loadVersion || entries == null) return;
      setState(() {
        _loading = false;
        _canSettings = scope?.canManageSettings == true;
        _canLetters = scope?.canReadLetters == true;
        _canInternal = scope?.canReadInternal == true;
        _canDraft = scope?.canCreateLetterDrafts == true;
        _entries = entries;
        _choose(entries.where((item) => item.id == oldId).firstOrNull ??
            (_entries.length == 1 ? _entries.single : null));
      });
    } catch (error) {
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _loading = false;
        _error = error;
      });
    }
  }

  void _choose(SecretariatEntry? entry) {
    _selected = entry;
    final repository = widget.repository;
    _details = entry != null && repository is SecretariatDetailsRepository
        ? (repository as SecretariatDetailsRepository)
            .details(widget.company, entry.id)
        : null;
    _metrics = null;
    _metricsError = null;
    if (_canLetters && entry != null && repository is ServerSecretariatRepository) {
      _loadMetrics(LetterRepository(repository.client, widget.company), entry.id, _loadVersion);
    } else if (_canDraft && entry != null && _details != null) {
      _loadDraftCapabilities(_details!, entry.id, _loadVersion);
    }
  }

  Future<void> _loadDraftCapabilities(Future<SecretariatDetails> details, String id, int version) async {
    try {
      final result = await details;
      if (mounted && version == _loadVersion && _selected?.id == id) {
        setState(() => _metrics = {'capabilities': result.letterCapabilities});
      }
    } catch (error) {
      if (mounted && version == _loadVersion && _selected?.id == id) {
        setState(() => _metricsError = error);
      }
    }
  }

  Future<void> _loadMetrics(LetterRepository repository, String id, int version) async {
    try {
      final result = await repository.call('get_metrics', {'secretariat': id});
      if (mounted && version == _loadVersion && _selected?.id == id) {
        setState(() => _metrics = result);
      }
    } catch (error) {
      if (mounted && version == _loadVersion && _selected?.id == id) {
        setState(() => _metricsError = error);
      }
    }
  }

  String? _statValue(String title) {
    const keys = ['pending_registration', 'pending_referral', 'pending_send', 'received_today'];
    final value = _metrics?[keys[_stats.indexWhere((s) => s.$1 == title)]];
    return value == null ? null : toPersianDigits('$value');
  }

  bool _available(_Group group) {
    if (widget.repository is! ServerSecretariatRepository) return true;
    final capabilities = _metrics?['capabilities'] as Map? ?? {};
    return group.$4.any((item) => switch (item.$3) {
      _Action.directory || _Action.members || _Action.coverage ||
      _Action.registers || _Action.incoming || _Action.outgoing => _canSettings,
      _Action.correspondence || _Action.correspondenceDrafts ||
      _Action.correspondenceArchive => _canInternal,
      _Action.report || _Action.performance => capabilities['correspondence.report'] == true,
      _Action.newIncoming || _Action.newOutgoing => _canDraft && capabilities['draft.create'] == true,
      null => false,
      _ => _canLetters,
    });
  }

  Widget? _destination(_Action action, SecretariatDetails? details) {
    final repository = widget.repository;
    final company = widget.company;
    if (repository is ServerSecretariatRepository && _canInternal &&
        (action == _Action.correspondence || action == _Action.correspondenceDrafts ||
         action == _Action.correspondenceArchive)) {
      return CorrespondencePage(repository: CorrespondenceRepository(repository.client, company),
        initialBox: action == _Action.correspondenceDrafts ? 'drafts'
            : action == _Action.correspondenceArchive ? 'archive' : 'inbox');
    }
    if (action == _Action.directory && _canSettings && !_loading && _error == null) {
      return SecretariatsPage(
          company: company,
          repository: repository,
          syncService: widget.syncService);
    }
    if (details == null ||
        !details.entry.active ||
        details.entry.id != _selected?.id) {
      return null;
    }
    final entry = details.entry;
    if (repository is ServerSecretariatRepository && action.index >= _Action.newIncoming.index) {
      final capabilities = _metrics?['capabilities'] as Map? ?? {};
      final required = switch (action) {
        _Action.newIncoming || _Action.newOutgoing => 'draft.create',
        _Action.receive => 'delivery.receive',
        _Action.send => 'delivery.send',
        _Action.report || _Action.performance => 'correspondence.report',
        _ => 'registration.read',
      };
      if (capabilities[required] != true) return null;
      final letters = LetterRepository(repository.client, company);
      if (action == _Action.newIncoming || action == _Action.newOutgoing) {
        return LetterEditor(repository: letters, direction: action == _Action.newIncoming ? 'Incoming' : 'Outgoing', secretariat: entry.id,
            canMarkConfidential: capabilities['correspondence.confidential.read'] == true);
      }
      final filters = <String, dynamic>{'secretariat': entry.id};
      switch (action) {
        case _Action.incomingLetters: filters['direction'] = 'Incoming';
        case _Action.outgoingLetters: filters['direction'] = 'Outgoing';
        case _Action.pendingRegistration: filters.addAll({'direction': 'Outgoing', 'view': 'pending_registration'});
        case _Action.pendingReferral: filters['view'] = 'pending_referral';
        case _Action.pendingSend || _Action.deliveryFollowup: filters['view'] = 'pending_send';
        case _Action.pendingAction: filters['view'] = 'pending_action';
        case _Action.awaitingResponse: filters['view'] = 'awaiting_response';
        case _Action.receive || _Action.send: filters['state'] = 'Registered';
        case _Action.deliveryHistory: filters['view'] = 'delivery';
        case _Action.incomingArchive: filters.addAll({'direction': 'Incoming', 'state': 'Archived'});
        case _Action.outgoingArchive: filters.addAll({'direction': 'Outgoing', 'state': 'Archived'});
        default: break;
      }
      return LetterListPage(repository: letters, title: action == _Action.performance ? 'عملکرد و وضعیت مکاتبات' : 'مکاتبات دبیرخانه',
        filters: filters, report: action == _Action.report || action == _Action.performance);
    }
    if (!_canSettings || !details.canManageSettings) return null;
    return switch (action) {
      _Action.members
          when details.canManageMembers &&
              repository is SecretariatMembershipRepository =>
        SecretariatMembersPage(
            company: company,
            id: entry.id,
            title: entry.title,
            currentOffice: _office,
            repository: repository as SecretariatMembershipRepository),
      _Action.coverage when repository is SecretariatCoverageRepository =>
        SecretariatCoveragePage(
            company: company,
            id: entry.id,
            title: entry.title,
            currentOffice: _office,
            repository: repository as SecretariatCoverageRepository),
      _Action.registers ||
      _Action.incoming ||
      _Action.outgoing
          when repository is SecretariatRegistersRepository =>
        SecretariatRegistersPage(
            company: company,
            secretariatId: entry.id,
            title: entry.title,
            currentOffice: _office,
            repository: repository as SecretariatRegistersRepository,
            initialType: switch (action) {
              _Action.incoming => RegisterType.incoming,
              _Action.outgoing => RegisterType.outgoing,
              _ => RegisterType.all,
            }),
      _ => null,
    };
  }

  Future<void> _openGroup(_Group group) async {
    final version = _loadVersion;
    if (!_available(group)) return;
    if (group.$1 == _groups.last.$1) {
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => SecretariatSettingsPage(
          company: widget.company, currentOffice: _office,
          repository: widget.repository, syncService: widget.syncService,
          initialId: _selected?.id,
        ),
      ));
      if (mounted && version == _loadVersion) await _load();
      return;
    }
    final detailFuture = _details;
    var changed = false;
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AsoudColors.background,
          appBar: AsoudHeader(
              title: group.$1, subtitle: _selected?.title ?? widget.company),
          body: FutureBuilder<SecretariatDetails>(
            future: detailFuture,
            builder: (_, state) => SafeArea(
                top: false,
                child: ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    _grid(2, 114, [
                      for (final (label, icon, action) in group.$4)
                        if (widget.repository is! ServerSecretariatRepository ||
                            (action != null && version == _loadVersion &&
                                _destination(action, state.data) != null))
                        Builder(builder: (tileContext) {
                          final detail =
                              state.connectionState == ConnectionState.done
                                  ? state.data
                                  : null;
                          final page = action != null && version == _loadVersion
                              ? _destination(action, detail)
                              : null;
                          return _Tile(
                            title: label,
                            icon: icon,
                            color: group.$3,
                            note: action == null
                                ? 'نیازمند تعیین سیاست ثبت داخلی'
                                : (page == null ? 'در دسترس نیست' : null),
                            onTap: page == null
                                ? null
                                : () async {
                                    if (!mounted || version != _loadVersion) {
                                      return;
                                    }
                                    await Navigator.of(tileContext)
                                        .push<Object?>(MaterialPageRoute(
                                            builder: (_) => page));
                                    changed = true;
                                  },
                          );
                        }),
                    ]),
                  ],
                )),
          ),
        ),
      ),
    ));
    if (mounted && changed && version == _loadVersion) await _load();
  }

  Widget _selector(SecretariatDetails? details, bool detailLoading,
          Object? detailError) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: AsoudColors.surface,
            border: Border.all(color: AsoudColors.border),
            borderRadius: BorderRadius.circular(18)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Row(children: [
            Icon(Icons.domain_outlined, color: _teal, size: 22),
            SizedBox(width: 8),
            Text('دبیرخانه فعال',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 10),
          if (_loading)
            const LinearProgressIndicator(
                semanticsLabel: 'در حال دریافت دبیرخانه‌ها')
          else if (_error case final error?) ...[
            Text(failureMessage(error)),
            if (failureCanRetry(error))
              TextButton(onPressed: _load, child: const Text('تلاش دوباره')),
          ] else if (_entries.isEmpty)
            const Text('دبیرخانهٔ فعال و مجازی در این دفتر یافت نشد.')
          else
            DropdownButtonFormField<String>(
              key: ValueKey((widget.company, _selected?.id)),
              initialValue: _selected?.id,
              isExpanded: true,
              hint: const Text('انتخاب دبیرخانه'),
              decoration: InputDecoration(
                isDense: true,
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(30)),
              ),
              items: [
                for (final entry in _entries)
                  DropdownMenuItem(
                      value: entry.id,
                      child:
                          Text(entry.title, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: _entries.length == 1
                  ? null
                  : (id) {
                      if (id != null) {
                        setState(() => _choose(
                            _entries.firstWhere((item) => item.id == id)));
                      }
                    },
            ),
          if (!_loading && detailLoading) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(
                semanticsLabel: 'در حال دریافت اطلاعات دبیرخانه'),
          ],
          if (detailError != null) ...[
            const SizedBox(height: 8),
            Text(failureMessage(detailError)),
            if (failureCanRetry(detailError))
              TextButton(
                  onPressed: () => setState(() => _choose(_selected)),
                  child: const Text('بازخوانی اطلاعات دبیرخانه')),
          ],
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.location_on_outlined,
                color: AsoudColors.muted, size: 16),
            const SizedBox(width: 5),
            Expanded(
                child: Text(
                    'دفتر کار: ${details?.officeName ?? widget.company}',
                    style: const TextStyle(
                        fontSize: 12, color: AsoudColors.muted))),
          ]),
          if (details?.letterScopeIssue != null) Text(details!.letterScopeIssue!),
        ]),
      );

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AsoudColors.background,
          appBar: const AsoudHeader(
              title: 'دبیرخانه',
              subtitle: 'آسود ERP',
              action: AsoudIconBox(icon: Icons.domain_outlined, color: _teal)),
          body: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  FutureBuilder<SecretariatDetails>(
                      future: _details,
                      builder: (_, state) => _selector(
                          state.connectionState == ConnectionState.done
                              ? state.data
                              : null,
                          state.connectionState == ConnectionState.waiting,
                          state.error)),
                  const SizedBox(height: 12),
                  if (_canLetters) _grid(2, 108, [
                    for (final (title, icon, color) in _stats)
                      _Tile(
                          title: title,
                          icon: icon,
                          color: color,
                          value: _statValue(title),
                          note: _metrics == null ? (_metricsError != null ? 'دریافت ناموفق' : 'آمار در دسترس نیست') : null,
                          statistic: true),
                  ]),
                  if (_metricsError != null) ...[
                    Text(failureMessage(_metricsError!)),
                    TextButton(onPressed: () => setState(() => _choose(_selected)), child: const Text('بازخوانی آمار')),
                  ],
                  const SizedBox(height: 18),
                  const Row(children: [
                    Icon(Icons.grid_view_rounded, color: _blue),
                    SizedBox(width: 8),
                    Text('عملیات دبیرخانه',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AsoudColors.text)),
                  ]),
                  const SizedBox(height: 10),
                  _grid(3, 112, [
                    for (final group in _groups.where(_available))
                      _Tile(
                          title: group.$1,
                          icon: group.$2,
                          color: group.$3,
                          note: group.$4.every((tile) => tile.$3 == null)
                              ? 'به‌زودی'
                              : null,
                          onTap: () => _openGroup(group)),
                  ]),
                ],
              )),
        ),
      );
}

Widget _grid(int columns, double height, List<Widget> children) =>
    GridView.count(
      crossAxisCount: columns,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 8,
      mainAxisSpacing: 8,
      mainAxisExtent: height,
      children: children,
    );

class _Tile extends StatelessWidget {
  const _Tile(
      {required this.title,
      required this.icon,
      required this.color,
      this.note,
      this.value,
      this.onTap,
      this.statistic = false});

  final String title;
  final IconData icon;
  final Color color;
  final String? note;
  final String? value;
  final VoidCallback? onTap;
  final bool statistic;

  @override
  Widget build(BuildContext context) => Material(
        color: statistic ? AsoudColors.surface : color.withValues(alpha: .10),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
                color: statistic
                    ? AsoudColors.border
                    : color.withValues(alpha: .14))),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (statistic)
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(children: [
                      const Spacer(),
                      Text(value ?? '—',
                          semanticsLabel: value == null ? 'آمار در دسترس نیست' : null,
                          style: TextStyle(
                              color: color,
                              fontSize: 22,
                              fontWeight: FontWeight.w800)),
                      const Spacer(),
                      AsoudIconBox(icon: icon, color: color, size: 35),
                    ]))
              else
                Icon(icon, size: 29, color: color),
              const SizedBox(height: 5),
              Flexible(
                  child: Text(title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AsoudColors.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w700))),
              if (note case final text?)
                Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AsoudColors.muted, fontSize: 10)),
            ]),
          ),
        ),
      );
}
