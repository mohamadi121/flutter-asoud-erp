import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/widgets/asoud_form.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import '../../data/generic_request_repository.dart';
import '../../domain/entities/request_models.dart';
import '../request_screen_registry.dart';
import 'request_status.dart';

/// Persian labels of the request priorities.
const requestPriorityLabels = {
  'Normal': 'عادی',
  'High': 'مهم',
  'Urgent': 'فوری',
};

/// The tabs of a request list: `status_group` and its label.
const requestListTabs = [
  ('all', 'همه'),
  ('pending', 'در انتظار بررسی'),
  ('approved', 'تأیید شده'),
  ('rejected', 'رد شده'),
];

const _personalCardShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(16)),
  side: BorderSide(color: AsoudColors.border),
);

/// The signed-in user's own requests (§6.4): search (debounced), a filter
/// sheet (priority, date range), the tabs «همه / در انتظار بررسی / تأیید شده /
/// رد شده» with the server's counts, pull-to-refresh and pagination (20 a
/// page). Requests waiting in the outbox come first. Empty and error states
/// have a retry. A full page (header, body).
class RequestListView extends StatefulWidget {
  const RequestListView({
    required this.repository,
    required this.title,
    this.templateKey,
    this.initialStatusGroup = 'all',
    this.subtitle,
    this.cardBuilder,
    this.emptyText = 'هنوز درخواستی ثبت نشده است.',
    this.searchHint = 'جستجو در درخواست‌ها ...',
    this.onCreate,
    this.createLabel,
    this.onOpen,
    this.header,
    this.personalWorkspace = false,
    this.documents = false,
    this.pageSize = 20,
    this.searchDebounce = const Duration(milliseconds: 400),
    this.retryInterval = const Duration(seconds: 20),
    super.key,
  });

  final GenericRequestRepository repository;
  final String title;
  final String? subtitle;

  /// Limits the list to one template (`template_key`); null lists everything.
  final String? templateKey;
  final String initialStatusGroup;

  /// Builds a card; the default is [RequestListCard]. Wrap the card in an
  /// `InkWell`/`Card` with `onTap` yourself, or use the default.
  final Widget Function(BuildContext context, RequestSummary summary)?
      cardBuilder;
  final String emptyText, searchHint;

  /// Adds the «+» button of the header, or an extended floating button
  /// labelled [createLabel] when that is given.
  final VoidCallback? onCreate;
  final String? createLabel;

  /// Opens a request; the default shows the registered detail page of its
  /// template (or the generic one) and reloads afterwards.
  final Future<void> Function(RequestSummary summary)? onOpen;

  /// Shown above the search box (e.g. a template filter).
  final Widget? header;
  final bool personalWorkspace;
  final bool documents;
  final int pageSize;
  final Duration searchDebounce, retryInterval;

  @override
  State<RequestListView> createState() => RequestListViewState();
}

class RequestListViewState extends State<RequestListView> {
  final _scroll = ScrollController();
  final _searchBox = TextEditingController();
  Timer? _debounce, _retryTimer;
  late String _tab = widget.personalWorkspace
      ? switch (widget.initialStatusGroup) {
          'pending' => 'processing',
          'approved' || 'rejected' => 'resolved',
          _ => 'all',
        }
      : widget.initialStatusGroup;
  String _search = '';
  String? _priority, _dateFrom, _dateTo;
  List<RequestSummary> _items = const [];
  int _total = 0, _local = 0;
  RequestListPage? _lastPage;
  Map<String, int> _counts = const {};
  List<Map<String, dynamic>> _filterOptions = const [];
  _PersonalFilters _personal = const _PersonalFilters();
  bool _loading = true, _loadingMore = false, _retrying = false;
  bool _cached = false;
  Object? _error;
  int _token = 0;

  bool get _filtered =>
      _priority != null || _dateFrom != null || _dateTo != null || _personal.active;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients &&
          _scroll.position.extentAfter < 240 &&
          _hasMore &&
          !_loading &&
          !_loadingMore) {
        loadMore();
      }
    });
    if (!widget.documents) {
      _retryTimer = Timer.periodic(widget.retryInterval, (_) async {
        if (_retrying || !mounted) return;
        _retrying = true;
        try {
          if ((await widget.repository.pending()).isNotEmpty) await reload();
        } catch (_) {
          // The pending requests stay on the device; the next tick retries.
        } finally {
          _retrying = false;
        }
      });
    }
    _load();
  }

  @override
  void didUpdateWidget(covariant RequestListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.templateKey != widget.templateKey) reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _retryTimer?.cancel();
    _scroll.dispose();
    _searchBox.dispose();
    super.dispose();
  }

  bool get _hasMore => (!widget.personalWorkspace || _error == null) &&
      (_lastPage?.cursorPagination == true ? _lastPage!.hasMore : _items.length < _total);
  bool get _showLiveCounts => !_loading && _error == null && !_cached;

  Future<RequestListPage> _page({int offset = 0, String? cursor, _PersonalFilters? personal}) {
    final filter = personal ?? _personal;
    if (widget.personalWorkspace) {
      return widget.repository.workspacePage(
        group: filter.status.isEmpty ? _tab : 'all', search: _search,
        module: filter.module, type: filter.type, status: filter.status,
        oldest: filter.oldest, offset: offset, limit: widget.pageSize, cursor: cursor,
        documents: widget.documents, dateFrom: filter.from,
        dateTo: filter.to, validOn: filter.validOn,
      );
    }
    return widget.repository.listPage(
      templateKey: widget.templateKey, statusGroup: _tab, search: _search,
      offset: offset, limit: widget.pageSize, priority: _priority,
      dateFrom: _dateFrom, dateTo: _dateTo,
    );
  }

  Future<void> _load({bool keepItems = false}) async {
    final token = ++_token;
    if (!keepItems) setState(() => _loading = true);
    try {
      final page = await _page();
      var lastPage = page;
      final refreshed = [...page.items];
      final previousLength = _items.length;
      if (widget.personalWorkspace && keepItems) {
        while (mounted && token == _token && refreshed.isNotEmpty &&
            refreshed.length < previousLength && lastPage.hasMore) {
          final next = await _page(offset: refreshed.length, cursor: lastPage.nextCursor);
          lastPage = next;
          if (next.items.isEmpty) break;
          refreshed.addAll(next.items);
        }
      }
      if (!mounted || token != _token) return;
      setState(() {
        _items = refreshed;
        _lastPage = lastPage;
        _total = page.total;
        _local = page.localCount;
        _counts = page.counts;
        _filterOptions = page.filterOptions;
        _cached = page.cached;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || token != _token) return;
      setState(() => _listFailed(error));
    }
  }

  void _listFailed(Object error) {
    final lostAccess = error is ApiException &&
        (error.kind == ApiFailureKind.forbidden || error.kind == ApiFailureKind.unauthenticated);
    if (widget.documents || (widget.personalWorkspace && lostAccess)) {
      _items = const [];
      _lastPage = null;
      _counts = const {};
      _total = 0;
      _local = 0;
      _filterOptions = const [];
    }
    _error = error;
    _loading = false;
  }

  /// Loads the first page again (after an edit, a retry or pull-to-refresh).
  Future<void> reload() => _load(keepItems: _items.isNotEmpty);

  /// Preserve the user's filters when returning to documents, but recheck
  /// access before showing the prior tab's rows again.
  void revalidateDocuments() {
    if (!widget.documents) return;
    setState(() {
      _items = const [];
      _lastPage = null;
      _counts = const {};
      _total = 0;
      _filterOptions = const [];
      _error = null;
    });
    unawaited(_load());
  }

  Future<void> loadMore() async {
    if (_loadingMore || !_hasMore) return;
    final token = _token;
    setState(() => _loadingMore = true);
    try {
      final stored = _items.length - _local;
      final page = await _page(offset: stored, cursor: _lastPage?.nextCursor);
      if (!mounted || token != _token) return;
      setState(() {
        final seen = _items.map((item) => item.name).toSet();
        _lastPage = page;
        _items = [..._items, ...page.items.where((item) =>
            !widget.personalWorkspace || seen.add(item.name))];
        _total = page.total + _local;
        _counts = page.counts.isEmpty ? _counts : page.counts;
        if (widget.personalWorkspace) _cached = _cached || page.cached;
      });
    } catch (error) {
      if (mounted && token == _token && (widget.personalWorkspace || widget.documents)) {
        setState(() => _listFailed(error));
      } else if (mounted && token == _token) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('دریافت ادامه فهرست ممکن نشد.')));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(widget.searchDebounce, () {
      if (!mounted || text.trim() == _search) return;
      _search = text.trim();
      _load();
    });
  }

  void _setTab(String tab) {
    if (tab == _tab && _personal.status.isEmpty) return;
    _tab = tab;
    _personal = _personal.withoutStatus();
    _load();
  }

  Future<void> _filter() async {
    if (widget.personalWorkspace) {
      final result = await showModalBottomSheet<_PersonalFilters>(
        context: context, isScrollControlled: true, useSafeArea: true,
        showDragHandle: true,
        builder: (_) => Directionality(textDirection: TextDirection.rtl,
            child: _PersonalFilterSheet(
              initial: _personal, options: _filterOptions,
              documents: widget.documents,
              count: (filter) async => (await _page(personal: filter)).total,
            )),
      );
      if (result == null || !mounted) return;
      if (result.status.isNotEmpty) _tab = 'all';
      _personal = result;
      await _load();
      return;
    }
    final result = await showModalBottomSheet<_Filter>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: _FilterSheet(initial: _Filter(_priority, _dateFrom, _dateTo))),
    );
    if (result == null || !mounted) return;
    _priority = result.priority;
    _dateFrom = result.dateFrom;
    _dateTo = result.dateTo;
    await _load();
  }

  Future<void> _open(RequestSummary summary) async {
    if (widget.onOpen != null) {
      await widget.onOpen!(summary);
    } else {
      await RequestScreenRegistry.openDetail(
          context, widget.repository, summary.name,
          templateKey: summary.templateKey);
    }
    if (mounted) await reload();
  }

  Future<void> _retryNow() async {
    try {
      await widget.repository.sync(retry: true);
      await reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('اتصال برقرار نشد؛ داده‌ها محفوظ‌اند.')));
      }
    }
  }

  Widget _tabs() => Row(children: [
        for (final (group, label) in requestListTabs)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: InkWell(
                key: ValueKey('request-tab:$group'),
                onTap: () => _setTab(group),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
                  decoration: BoxDecoration(
                    color: _tab == group
                        ? AsoudColors.primary
                        : AsoudColors.surface,
                    border: Border.all(
                        color: _tab == group
                            ? AsoudColors.primary
                            : AsoudColors.border),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: _tab == group
                                ? Colors.white
                                : AsoudColors.text)),
                    if (_counts.containsKey(group))
                      Text(toPersianDigits(_counts[group]!),
                          style: TextStyle(
                              fontSize: 10,
                              color: _tab == group
                                  ? Colors.white70
                                  : AsoudColors.muted)),
                  ]),
                ),
              ),
            ),
          ),
      ]);

  Widget _controls() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Column(children: [
          TextField(
            controller: _searchBox,
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: widget.searchHint,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                tooltip: 'فیلتر',
                onPressed: _filter,
                icon: Badge(
                    isLabelVisible: _filtered,
                    smallSize: 8,
                    child: Icon(widget.personalWorkspace ? Icons.tune_rounded : Icons.filter_alt_outlined,
                        color: widget.personalWorkspace && _filtered ? AsoudColors.primary : null)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (!widget.personalWorkspace) _tabs(),
        ]),
      );

  void _clearPersonal() {
    _debounce?.cancel();
    _searchBox.clear();
    _search = '';
    _tab = 'all';
    _personal = const _PersonalFilters();
    _load();
  }

  Widget _personalTabs() {
    final tiles = widget.documents ? const [
      ('all', 'همه اسناد', Icons.description_outlined, AsoudColors.primary),
      ('processing', 'در حال صدور', Icons.schedule_rounded, AsoudColors.warning),
      ('correction', 'نیازمند اقدام من', Icons.edit_document, AsoudColors.purple),
      ('resolved', 'صادر شده', Icons.check_circle_outline, AsoudColors.success),
    ] : const [
      ('all', 'همه درخواست‌ها', Icons.assignment_outlined, AsoudColors.primary),
      ('processing', 'در حال رسیدگی', Icons.schedule_rounded, AsoudColors.warning),
      ('correction', 'نیازمند اصلاح', Icons.edit_document, AsoudColors.purple),
      ('resolved', 'تعیین تکلیف شده', Icons.check_circle_outline, AsoudColors.success),
    ];
    Widget tile(int index) {
      final (key, label, icon, color) = tiles[index];
      final selected = _tab == key && _personal.status.isEmpty;
      return Expanded(child: Semantics(
        button: true, selected: selected,
        child: Material(
          color: AsoudColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: selected ? AsoudColors.primary : AsoudColors.border,
                  width: selected ? 2 : 1)),
          child: InkWell(
            key: ValueKey('request-workspace:$key'),
            borderRadius: BorderRadius.circular(16),
            onTap: () => _setTab(key),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(!_showLiveCounts || _counts[key] == null
                      ? '—' : toPersianDigits(_counts[key]!),
                      style: TextStyle(color: color, fontSize: 23, fontWeight: FontWeight.w800)),
                  AsoudIconBox(icon: icon, color: color, size: 34),
                ]),
                const SizedBox(height: 12),
                Text(label, style: const TextStyle(color: AsoudColors.text, fontSize: 12)),
              ]),
            ),
          ),
        ),
      ));
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(children: [
        Row(children: [tile(0), const SizedBox(width: 8), tile(1)]),
        const SizedBox(height: 8),
        Row(children: [tile(2), const SizedBox(width: 8), tile(3)]),
      ]),
    );
  }

  Widget _state(IconData icon, String text,
          {String? action, VoidCallback? onAction}) =>
      Padding(
        padding: const EdgeInsets.all(32),
        child: Column(children: [
          Icon(icon, size: 44, color: AsoudColors.muted),
          const SizedBox(height: 10),
          Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AsoudColors.muted)),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final hasPending = _items.any((row) => row.pendingSync);
    final searching = _search.isNotEmpty || _filtered || _tab != 'all';
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AsoudHeader(
          title: widget.title,
          subtitle: widget.subtitle,
          action: widget.personalWorkspace || widget.onCreate == null || widget.createLabel != null
              ? null
              : IconButton.filled(
                  tooltip: 'درخواست جدید',
                  onPressed: widget.onCreate,
                  icon: const Icon(Icons.add_rounded)),
        ),
        body: RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (widget.header != null)
                Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: widget.header),
              if (widget.personalWorkspace) _personalTabs(),
              _controls(),
              if (widget.personalWorkspace)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Expanded(child: Text(widget.documents ? 'فهرست اسناد' : 'فهرست درخواست‌ها',
                        style: const TextStyle(fontWeight: FontWeight.w800))),
                    if (_showLiveCounts)
                      Flexible(child: Text('${toPersianDigits(_total)} مورد',
                          textAlign: TextAlign.end, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ]),
                ),
              if (widget.personalWorkspace && !widget.documents && widget.onCreate != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Material(
                    color: AsoudColors.surface,
                    shape: _personalCardShape,
                    child: InkWell(
                      key: const ValueKey('new-request-card'),
                      borderRadius: const BorderRadius.all(Radius.circular(16)),
                      onTap: widget.onCreate,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Row(children: [
                          AsoudIconBox(icon: Icons.add_rounded, color: AsoudColors.primary, size: 38),
                          SizedBox(width: 10),
                          Expanded(child: Text('ثبت درخواست جدید',
                              style: TextStyle(color: AsoudColors.primary, fontWeight: FontWeight.w700))),
                          Icon(Icons.chevron_left_rounded, color: AsoudColors.primary, size: 20),
                        ]),
                      ),
                    ),
                  ),
                ),
              if (widget.personalWorkspace && _error != null && _items.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(children: [
                    Text('${failureMessage(_error)} آخرین فهرست موفق نمایش داده می‌شود.',
                        textAlign: TextAlign.center),
                    TextButton(onPressed: reload, child: const Text('تلاش دوباره')),
                  ]),
                ),
              if (widget.personalWorkspace && _cached && _error == null)
                TextButton(onPressed: reload, child: const Text('آخرین اطلاعات ذخیره‌شده نمایش داده می‌شود؛ تلاش دوباره')),
              if (hasPending)
                TextButton(
                    onPressed: _retryNow,
                    child: const Text('تلاش مجدد برای همگام‌سازی')),
              if (_loading && _items.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: CircularProgressIndicator()))
              else if (_error case final failure? when _items.isEmpty)
                ErrorState(failure: failure, onRetry: () => _load())
              else if (widget.personalWorkspace && _cached && _items.isEmpty)
                _state(Icons.cloud_off_outlined, 'فهرست تازه در دسترس نیست.')
              else if (_items.isEmpty)
                _state(
                    searching ? Icons.search_off_rounded : Icons.inbox_outlined,
                    searching
                        ? widget.personalWorkspace
                            ? widget.documents
                                ? _tab == 'correction' && _search.isEmpty && !_filtered
                                    ? 'اقدام شخصی قابل انجامی برای اسناد نمایش‌داده‌شده ثبت نشده است.'
                                    : 'سندی مطابق جست‌وجو یا فیلتر انتخاب‌شده یافت نشد.'
                                : 'درخواستی مطابق جست‌وجو یا فیلتر انتخاب‌شده یافت نشد.'
                            : 'موردی با این جستجو یا فیلتر پیدا نشد.'
                        : widget.emptyText,
                    action: searching && widget.personalWorkspace ? 'پاک کردن جست‌وجو و فیلترها' : null,
                    onAction: _clearPersonal)
              else ...[
                for (final summary in _items)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: widget.cardBuilder != null
                        ? InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _open(summary),
                            child: widget.cardBuilder!(context, summary))
                        : RequestListCard(
                            summary: summary, onTap: () => _open(summary)),
                  ),
                if (_hasMore)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: OutlinedButton(
                        onPressed: _loadingMore ? null : loadMore,
                        child: _loadingMore
                            ? const SizedBox.square(
                                dimension: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Text('نمایش بیشتر')),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class PersonalRequestCard extends StatelessWidget {
  const PersonalRequestCard(this.request, {this.document = false, super.key});
  final RequestSummary request;
  final bool document;

  @override
  Widget build(BuildContext context) {
    final row = request.raw;
    final visual = workspaceStatus(row);
    final color = document ? switch (row['status_key']) {
      'issued' => AsoudColors.success,
      'issuing' || 'expired' => AsoudColors.warning,
      'voided' => AsoudColors.danger,
      _ => AsoudColors.muted,
    } : visual?.$2 ?? AsoudColors.muted;
    final module = '${row['module_label'] ?? ''}';
    final status = request.endOutcome == 'Stopped' ? request.statusLabel :
        visual?.$1 ?? request.statusLabel;
    final stage = '${row['execution_label'] ?? ''}'.trim().isNotEmpty
        ? '${row['execution_label']}'
        : '${row['stage_title'] ?? ''}'.trim();
    final number = document ? '${row['display_number'] ?? ''}' : requestTrackingNumber(row);
    final issued = '${row['issued_on'] ?? ''}';
    final applicant = '${row['applicant_name'] ?? ''}'.trim();
    final (typeIcon, typeColor) = switch ('${document ? row['type_key'] : row['builtin_key'] ?? request.templateKey}') {
      'leave' || 'traffic_correction' || 'shift_change' => (Icons.calendar_month_outlined, AsoudColors.primary),
      'employment_certificate' => (Icons.task_outlined, AsoudColors.cyan),
      'mission' => (Icons.work_outline, AsoudColors.purple),
      'salary_advance' || 'loan' => (Icons.payments_outlined, AsoudColors.success),
      'equipment' || 'purchase' || 'supply' => (Icons.inventory_2_outlined, AsoudColors.warning),
      'contract' || 'renewal' || 'addendum' => (Icons.description_outlined, AsoudColors.purple),
      _ => (Icons.assignment_outlined, AsoudColors.primary),
    };
    Widget info(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(label, style: const TextStyle(color: AsoudColors.muted, fontSize: 11))),
        const SizedBox(width: 8),
        Expanded(flex: 2, child: Text(value, textAlign: TextAlign.end,
          textDirection: label == 'متقاضی' ? TextDirection.rtl : TextDirection.ltr,
          style: const TextStyle(fontSize: 12))),
      ]),
    );
    return Container(
      decoration: const ShapeDecoration(color: AsoudColors.surface, shape: _personalCardShape),
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          AsoudIconBox(icon: typeIcon, color: typeColor, size: 38),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(request.subject.isEmpty ? request.requestType : request.subject,
                style: const TextStyle(color: AsoudColors.text, fontWeight: FontWeight.w700)),
            if (module.isNotEmpty)
              Text(module, style: const TextStyle(color: AsoudColors.muted, fontSize: 11)),
          ])),
          const Icon(Icons.chevron_left_rounded, color: AsoudColors.muted, size: 20),
        ]),
        const Divider(height: 21, color: AsoudColors.border),
        if (!document)
          info('متقاضی', applicant.isEmpty ? 'اطلاعات متقاضی در دسترس نیست' : applicant),
        info(document ? 'شماره سند' : 'شماره پیگیری',
            number.isEmpty ? 'تخصیص نیافته' : toPersianDigits(number)),
        info(issued.isEmpty ? 'تاریخ ثبت' : 'تاریخ صدور',
            formatJalaliIso((issued.isEmpty ? request.creation : issued).split(' ').first)),
        Row(children: [
          if (!document || stage.isNotEmpty) ...[
            const Icon(Icons.account_tree_outlined, size: 15, color: AsoudColors.muted),
            const SizedBox(width: 5),
          ],
          Expanded(child: Text(stage.isNotEmpty ? stage :
              document ? '' : (row['workflow_instance'] ?? '').toString().isNotEmpty
                  ? 'اطلاعات مرحله در دسترس نیست'
                  : row['tracking_state'] == 'recorded_only' ? 'فقط ثبت'
                  : row['workspace_status'] == 'draft' ? 'هنوز ارسال نشده'
                  : 'اطلاعات گردش‌کار در دسترس نیست',
              style: const TextStyle(color: AsoudColors.muted, fontSize: 11))),
          const SizedBox(width: 6),
          DecoratedBox(
            decoration: BoxDecoration(color: color.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(8)),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: Text(status, style: TextStyle(color: color, fontSize: 11))),
          ),
        ]),
      ]),
    );
  }
}

class _PersonalFilters {
  const _PersonalFilters({this.module = '', this.type = '', this.status = '', this.oldest = false,
    this.from, this.to, this.validOn});
  final String module, type, status;
  final bool oldest;
  final String? from, to, validOn;
  bool get active => module.isNotEmpty || type.isNotEmpty || status.isNotEmpty || oldest ||
      from != null || to != null || validOn != null;
  _PersonalFilters withoutStatus() =>
      _PersonalFilters(module: module, type: type, oldest: oldest, from: from, to: to, validOn: validOn);
}

class _PersonalFilterSheet extends StatefulWidget {
  const _PersonalFilterSheet({required this.initial, required this.options, required this.count,
    required this.documents});
  final _PersonalFilters initial;
  final List<Map<String, dynamic>> options;
  final Future<int> Function(_PersonalFilters) count;
  final bool documents;

  @override
  State<_PersonalFilterSheet> createState() => _PersonalFilterSheetState();
}

class _PersonalFilterSheetState extends State<_PersonalFilterSheet> {
  late _PersonalFilters filter = widget.initial;
  late Future<int> count = widget.count(filter);
  late final _from = TextEditingController(text: widget.initial.from ?? '');
  late final _to = TextEditingController(text: widget.initial.to ?? '');
  late final _valid = TextEditingController(text: widget.initial.validOn ?? '');
  final _form = GlobalKey<FormState>();
  Timer? _dateDebounce;

  String? _dateValue(TextEditingController c) => c.text.isEmpty ? null : c.text;

  bool get _invalidRange => _from.text.isNotEmpty && _to.text.isNotEmpty &&
      _from.text.compareTo(_to.text) > 0;

  @override
  void initState() {
    super.initState();
    _from.addListener(_dateChanged);
    _to.addListener(_dateChanged);
    _valid.addListener(_dateChanged);
  }

  void _dateChanged() {
    _dateDebounce?.cancel();
    _dateDebounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) change(filter);
    });
  }

  @override
  void dispose() {
    _dateDebounce?.cancel();
    _from.removeListener(_dateChanged);
    _to.removeListener(_dateChanged);
    _valid.removeListener(_dateChanged);
    _from.dispose();
    _to.dispose();
    _valid.dispose();
    super.dispose();
  }

  void change(_PersonalFilters value) => setState(() {
    filter = _PersonalFilters(module: value.module, type: value.type,
        status: value.status, oldest: value.oldest, from: _dateValue(_from),
        to: _dateValue(_to), validOn: widget.documents ? _dateValue(_valid) : null);
    count = _invalidRange ? Future<int>.value(0) : widget.count(filter);
  });

  Widget select(String label, String value, Map<String, String> options, ValueChanged<String> change) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, contentPadding: const EdgeInsets.symmetric(horizontal: 12)),
        child: DropdownButtonHideUnderline(child: DropdownButton<String>(
          isExpanded: true,
          value: options.containsKey(value) ? value : '',
          items: [for (final option in options.entries)
            DropdownMenuItem(value: option.key,
                child: Text(option.value, maxLines: 1, overflow: TextOverflow.ellipsis))],
          onChanged: (next) { if (next != null) change(next); },
        )),
      ),
    );

  @override
  Widget build(BuildContext context) {
    final modules = <String, String>{'': 'همه'};
    final types = <String, String>{'': 'همه'};
    for (final option in widget.options) {
      final module = '${option['module_key'] ?? ''}';
      if (module.isNotEmpty) modules[module] = '${option['module_label']}';
      if (filter.module.isEmpty || filter.module == module) {
        types['${option['type_key']}'] = '${option['request_type']}';
      }
    }
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.documents ? 'فیلتر اسناد' : 'فیلتر درخواست‌ها',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        select('ماژول', filter.module, modules,
            (v) => change(_PersonalFilters(module: v, status: filter.status, oldest: filter.oldest))),
        select(widget.documents ? 'نوع سند' : 'نوع درخواست', filter.type, types,
            (v) => change(_PersonalFilters(module: filter.module, type: v, status: filter.status, oldest: filter.oldest))),
        select('وضعیت', filter.status, widget.documents ? const {
          '': 'همه', 'draft': 'پیش‌نویس', 'issuing': 'در حال صدور',
          'issued': 'صادر شده', 'expired': 'منقضی', 'voided': 'باطل شده', 'rejected': 'رد شده',
        } : {'': 'همه', for (final s in workspaceStatuses.entries) s.key: s.value.$1},
            (v) => change(_PersonalFilters(module: filter.module, type: filter.type, status: v, oldest: filter.oldest))),
        select('ترتیب', filter.oldest ? 'oldest' : 'newest', const {'newest': 'جدیدترین', 'oldest': 'قدیمی‌ترین'},
            (v) => change(_PersonalFilters(module: filter.module, type: filter.type, status: filter.status, oldest: v == 'oldest'))),
        AsoudFormDateField(controller: _from,
            label: widget.documents ? 'از تاریخ صدور' : 'از تاریخ ثبت', clearable: true),
        AsoudFormDateField(controller: _to,
            label: widget.documents ? 'تا تاریخ صدور' : 'تا تاریخ ثبت', clearable: true),
        if (widget.documents)
          AsoudFormDateField(controller: _valid, label: 'معتبر در تاریخ', clearable: true),
        TextButton(onPressed: () {
          _from.clear();
          _to.clear();
          _valid.clear();
          change(const _PersonalFilters());
        }, child: const Text('پاک کردن فیلترها')),
        if (_invalidRange)
          const Text('تاریخ شروع نباید پس از تاریخ پایان باشد.',
              style: TextStyle(color: AsoudColors.danger)),
        FutureBuilder<int>(future: count, builder: (context, snapshot) => FilledButton(
          onPressed: _invalidRange ? null : () {
            if (!_form.currentState!.validate()) return;
            String? value(TextEditingController c) => c.text.isEmpty ? null : c.text;
            Navigator.pop(context, _PersonalFilters(
              module: filter.module, type: filter.type, status: filter.status, oldest: filter.oldest,
              from: value(_from), to: value(_to), validOn: value(_valid)));
          },
          child: Text(!widget.documents && snapshot.hasData
              ? 'نمایش نتایج (${toPersianDigits(snapshot.data!)})' : 'نمایش نتایج'),
        )),
      ])),
    );
  }
}

/// The default list card: status chip and number, subject, requester, date,
/// item and attachment counts.
class RequestListCard extends StatelessWidget {
  const RequestListCard({required this.summary, this.onTap, super.key});
  final RequestSummary summary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final error = '${summary.raw['error'] ?? ''}';
    Widget meta(IconData icon, String text) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: AsoudColors.muted),
          const SizedBox(width: 4),
          Flexible(
              child: Text(text,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(fontSize: 11, color: AsoudColors.muted))),
        ]);
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Flexible(child: RequestStatusChip(summary.raw)),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(summary.number,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11, color: AsoudColors.muted))),
            ]),
            const SizedBox(height: 8),
            Text(summary.subject,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            if (summary.requestType.isNotEmpty && summary.templateKey.isEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(summary.requestType,
                      style: const TextStyle(
                          fontSize: 11, color: AsoudColors.muted))),
            if (summary.requesterName.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: meta(
                      Icons.person_outline_rounded, summary.requesterName)),
            const SizedBox(height: 6),
            Wrap(spacing: 14, runSpacing: 4, children: [
              if (summary.creation.isNotEmpty)
                meta(Icons.calendar_today_outlined,
                    formatJalaliIso(summary.creation)),
              if (summary.itemCount > 0)
                meta(Icons.inventory_2_outlined,
                    '${toPersianDigits(summary.itemCount)} قلم'),
              if (summary.attachmentCount > 0)
                meta(Icons.attach_file_rounded,
                    toPersianDigits(summary.attachmentCount)),
            ]),
            if (summary.pendingSync && error.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(error,
                      style: const TextStyle(
                          fontSize: 11, color: AsoudColors.danger))),
          ]),
        ),
      ),
    );
  }
}

class _Filter {
  const _Filter(this.priority, this.dateFrom, this.dateTo);
  final String? priority, dateFrom, dateTo;
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial});
  final _Filter initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String? priority = widget.initial.priority;
  late final from = TextEditingController(text: widget.initial.dateFrom ?? '');
  late final to = TextEditingController(text: widget.initial.dateTo ?? '');

  @override
  void dispose() {
    from.dispose();
    to.dispose();
    super.dispose();
  }

  String? _iso(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty || asoudDateValidator(text) != null ? null : text;
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(
            16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('فیلتر درخواست‌ها',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 14),
            const Text('اولویت',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, children: [
              ChoiceChip(
                  label: const Text('همه'),
                  selected: priority == null,
                  onSelected: (_) => setState(() => priority = null)),
              for (final entry in requestPriorityLabels.entries)
                ChoiceChip(
                    label: Text(entry.value),
                    selected: priority == entry.key,
                    onSelected: (_) => setState(() => priority = entry.key)),
            ]),
            const SizedBox(height: 14),
            AsoudFormDateField(
                controller: from, label: 'از تاریخ', clearable: true),
            AsoudFormDateField(
                controller: to, label: 'تا تاریخ', clearable: true),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                  child: OutlinedButton(
                      onPressed: () => Navigator.pop(
                          context, const _Filter(null, null, null)),
                      child: const Text('حذف فیلتر'))),
              const SizedBox(width: 10),
              Expanded(
                  flex: 2,
                  child: FilledButton(
                      onPressed: () => Navigator.pop(
                          context, _Filter(priority, _iso(from), _iso(to))),
                      child: const Text('اعمال فیلتر'))),
            ]),
          ]),
        ),
      );
}
