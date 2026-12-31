import '../../../form_builder/form_editor/editor_widgets.dart' show formModules;
import '../../../calendar/calendar_page.dart';
import '../../../../core/widgets/asoud_form.dart';
import 'dart:async';
import '../../../../core/network/api_exception.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/frappe_client.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/utils/persian_server_values.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../office_setup/domain/repositories/office_repository.dart';
import '../../domain/entities/workflow_task.dart';
import '../../domain/repositories/workflow_task_repository.dart';
import '../widgets/request_status.dart' show stoppedOutcomeLabel;
import '../../data/task_recovery_api.dart';
import 'workflow_instance_detail_page.dart';
import 'workflow_task_detail_page.dart';
import 'workflow_tasks_page.dart';
import '../../../directives/data/directive_repository.dart';
import '../../../directives/presentation/directive_pages.dart';
import '../../../directives/presentation/widgets/directive_widgets.dart' show directiveError, directiveRequestKey;
import '../../../directives/presentation/widgets/directive_people_picker.dart';
import '../../../directives/directive_navigation.dart';

/// Shared cartable route. The independent needs-action page remains unchanged.
class CartablePage extends StatefulWidget {
  const CartablePage({super.key, this.company = '', this.embedded = false});

  final String company;
  final bool embedded;

  @override
  State<CartablePage> createState() => _CartablePageState();
}

enum _Box { incoming, sent, inprogress, archive }

enum _Metric { open, action, overdue }

enum _Sort { newest, oldest, priority, due }

const _noDocument = '__no_document__';
const _directiveType = 'دستورات مدیر';

class _CartablePageState extends State<CartablePage> with WidgetsBindingObserver {
  /// The «همه دفاتر مجاز» scope marker for the office selector.
  static const _allOffices = '__all_offices__';

  final _search = TextEditingController();
  final _scroll = ScrollController();
  List<_Item> _items = [];
  List<String> _warnings = [];
  String? _error;
  String _name = '';
  bool _loading = true;
  int _loadGeneration = 0;
  bool _started = false;
  final _taskPages = <String, WorkflowPage<WorkflowTask>>{};
  WorkflowPage<WorkflowInstanceSummary>? _sentPage;
  bool _loadingMore = false;
  List<Map<String, dynamic>> _directives = [];
  String? _directiveCursor;
  bool _directivesLoaded = false;
  Map<String, int>? _directiveCounts;
  String? _pageError;
  final _failedPages = <String>{};
  Timer? _searchDebounce;
  StreamSubscription<bool>? _authentication;

  bool _securityFailure(Object error) => error is ApiException &&
      {ApiFailureKind.forbidden, ApiFailureKind.unauthenticated, ApiFailureKind.conflict}.contains(error.kind);

  void _clearProtectedData() {
    _items = [];
    _taskPages.clear();
    _sentPage = null;
    _directives = [];
    _directiveCursor = null;
    _directivesLoaded = false;
    _directiveCounts = null;
    _documentTypes.clear();
    _documentTypeLabels.clear();
    _modules.clear();
    _canIssue = false;
    _recovery = null;
    _directiveRecoveryPage = null;
    ++_directiveRecoveryGeneration;
    _pendingDirectiveReceipts = 0;
    _hasDirectiveRecovery = false;
  }

  void _searchChanged(String value) {
    _searchDebounce?.cancel();
    ++_loadGeneration;
    setState(() => _loading = true);
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _load();
    });
  }
  bool get _hasMore => _taskPages.values.any((p) => p.nextCursor != null) ||
      _sentPage?.nextCursor != null || _directiveCursor != null || _failedPages.isNotEmpty;

  void _onScroll() {
    if (_scroll.hasClients && _scroll.position.extentAfter < 300 &&
        _pageError == null) { _loadMore(); }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    await _load(more: true);
  }

  bool _partial = false;
  bool _canIssue = false;
  bool _filtersOpen = false;
  String _view = 'all';
  final _queryFilters = <String, String>{};
  String get _queryView => _metric == _Metric.action ? 'mine'
      : _metric == _Metric.overdue ? 'overdue' : _metric == _Metric.open ? 'active'
      : _view != 'all' ? _view : _box == _Box.archive ? 'archive'
      : _box == _Box.inprogress ? 'active' : 'all';
  List<String> get _taskStatuses => _box == _Box.sent || {'others', 'referrals'}.contains(_queryView)
      ? const [] : {'mine', 'overdue', 'drafts'}.contains(_queryView) ? const ['Open']
      : _queryView == 'done' ? const ['Completed', 'Rejected']
      : _queryView == 'archive' ? const ['Any'] : const ['Open', 'Completed', 'Rejected', 'Cancelled'];
  _Box _box = _Box.incoming;
  _Metric? _metric;
  _Sort _sort = _Sort.newest;
  String? _type, _directiveState;
  final _documentTypes = <String>{};
  final _documentTypeLabels = <String, String>{};
  final _modules = <String>{};
  bool _serverFilters = false;
  // Office scope: the active office by default, or _allOffices. Empty means
  // "no active office" (the server resolves the authenticated office).
  String _officeScope = '';
  List<String> _offices = [];
  final _recoverySearch = TextEditingController();
  Map<String, dynamic>? _recovery;
  bool _recoverySelected = false;
  bool _recoveryError = false;
  int _recoveryGeneration = 0;
  int _recoveryStart = 0;
  String _recoveryQuery = '';

  int _pendingDirectiveReceipts = 0;
  bool _hasDirectiveRecovery = false;
  Map<String, dynamic>? _directiveRecoveryPage;
  int _directiveRecoveryGeneration = 0;
  int? _directiveRecoveryLoading;

  Future<void> _loadDirectiveRecovery() async {
    final generation = _directiveRecoveryGeneration;
    if (widget.company.isEmpty || _directiveRecoveryLoading == generation) return;
    _directiveRecoveryLoading = generation;
    try {
      final result = await ApiDirectiveRepository(context.read<FrappeApiClient>())
          .recoverable(widget.company);
      if (mounted && generation == _directiveRecoveryGeneration) {
        setState(() {
          _directiveRecoveryPage = result;
          _hasDirectiveRecovery = result['available'] == true;
        });
      }
    } catch (_) {
      if (mounted && generation == _directiveRecoveryGeneration) {
        setState(() { _hasDirectiveRecovery = false; _directiveRecoveryPage = null; });
      }
    } finally {
      if (_directiveRecoveryLoading == generation) _directiveRecoveryLoading = null;
    }
  }

  Future<void> _showDirectiveRecovery() async {
    final company = widget.company;
    final api = ApiDirectiveRepository(context.read<FrappeApiClient>(), recoveryPeople: true);
    String? cursor;
    try {
      while (mounted && company == widget.company) {
        final page = cursor == null && _directiveRecoveryPage != null
            ? _directiveRecoveryPage! : await api.recoverable(company, cursor: cursor);
        if (!mounted || company != widget.company || page['available'] != true) return;
        final rows = directiveRows(page['items']);
        final picked = await showDialog<Map<String, dynamic>>(context: context,
          builder: (context) => AlertDialog(
            title: const Text('دستورات نیازمند مدیر جانشین'),
            content: SizedBox(width: 440, child: ListView(shrinkWrap: true, children: [
              if (rows.isEmpty) Text(page['next_cursor'] == null
                  ? 'دستور بلاتکلیف یافت نشد.' : 'در این صفحه موردی نیست؛ صفحه بعد را بررسی کنید.'),
              for (final row in rows) ListTile(
                title: Text('دستور ${row['id']}'),
                subtitle: Text('مدیر قبلی: ${row['manager']}'),
                onTap: () => Navigator.pop(context, row)),
              if (page['next_cursor'] != null)
                TextButton(onPressed: () => Navigator.pop(context, {'next': page['next_cursor']}),
                    child: const Text('صفحه بعد')),
            ])),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('بستن'))],
          ));
        if (picked == null || !mounted || company != widget.company) return;
        if (picked['next'] != null) {
          cursor = picked['next'] as String;
          continue;
        }
        final managers = await pickPagedDirectivePeople(context, api, company, directive: picked['id'] as String);
        if (!mounted || company != widget.company || managers == null || managers.length != 1) {
          if (mounted && managers != null && managers.length > 1) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('فقط یک مدیر جانشین انتخاب کنید.')));
          }
          return;
        }
        final reason = TextEditingController();
        String? entered;
        try {
          entered = await showDialog<String>(context: context, builder: (context) => AlertDialog(
            title: Text('تعیین ${managers.single.name} به عنوان جانشین'),
            content: TextField(controller: reason, maxLines: 4, maxLength: 4000,
              decoration: const InputDecoration(labelText: 'دلیل تغییر مدیر *')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
              FilledButton(onPressed: () {
                if (reason.text.trim().isNotEmpty) Navigator.pop(context, reason.text.trim());
              }, child: const Text('ثبت جانشینی')),
            ]));
        } finally {
          reason.dispose();
        }
        if (entered == null || !mounted || company != widget.company) return;
        await api.recover(company, picked['id'] as String, managers.single.id,
            (picked['version'] as num).toInt(), entered, requestKey: directiveRequestKey());
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('مدیر جانشین ثبت شد؛ سوابق حفظ شدند.')));
        }
        return;
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(directiveError(error))));
    } finally {
      if (mounted && company == widget.company) {
        _loadDirectiveRecovery();
        _loadDirectiveReceipts();
        _load();
      }
    }
  }

  Future<void> _loadDirectiveReceipts() async {
    final generation = _recoveryGeneration;
    try {
      final entries = await ApiDirectiveRepository(context.read<FrappeApiClient>())
          .pendingReceipts(widget.company);
      if (mounted && generation == _recoveryGeneration) {
        setState(() => _pendingDirectiveReceipts = entries.length);
      }
    } catch (_) {
      if (mounted && generation == _recoveryGeneration) {
        setState(() => _pendingDirectiveReceipts = 0);
      }
    }
  }

  Future<void> _showDirectiveReceipts() async {
    final company = widget.company;
    final api = ApiDirectiveRepository(context.read<FrappeApiClient>());
    try {
      final entries = await api.pendingReceipts(company);
      if (!mounted || company != widget.company) return;
      final selected = await showDialog<String>(context: context, builder: (context) =>
        AlertDialog(title: const Text('نتیجه ارسال‌های نامشخص'),
          content: SizedBox(width: 440, child: ListView(shrinkWrap: true, children: [
            const Text('ابتدا وضعیت ثبت در سرور را بررسی کنید؛ ارسال مجدد خودکار انجام نمی‌شود.'),
            for (final entry in entries.entries)
              ListTile(title: Text(_receiptActionLabel(entry.value)),
                subtitle: Text('شناسه: ${entry.key.substring(0, entry.key.length < 12 ? entry.key.length : 12)}'),
                trailing: const Icon(Icons.sync),
                onTap: () => Navigator.pop(context, entry.key)),
          ])), actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('بستن')),
          ]));
      if (selected == null || !mounted || company != widget.company) return;
      final result = await api.receiptStatus(company, selected);
      if (!mounted || company != widget.company) return;
      final completed = result['state'] == 'completed';
      final unavailable = result['state'] == 'unavailable';
      final canOpen = completed && result['id'] is String && (result['id'] as String).isNotEmpty;
      if (completed) {
        await api.forgetReceipt(company, selected);
        await _loadDirectiveReceipts();
      }
      if (!mounted || company != widget.company) return;
      final choice = await showDialog<String>(context: context, builder: (context) =>
        AlertDialog(title: Text(completed ? 'ثبت در سرور تأیید شد' : 'نتیجه قابل تأیید نیست'),
          content: Text(completed ? (canOpen ? 'عملیات دوباره انجام نمی‌شود. دستور ثبت‌شده را باز کنید.'
              : 'عملیات با موفقیت ثبت شده است؛ اطلاعات دستور با دسترسی فعلی قابل نمایش نیست.')
              : unavailable ? 'دسترسی فعلی به نتیجه ممکن نیست. مجوز و دفتر را بررسی کنید.'
              : 'رسید ثبت‌شده هنوز پیدا نشد؛ این پیام به معنی ناموفق بودن قطعی نیست. قبل از ارسال دوباره فهرست را بررسی کنید.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('بعداً')),
            if (canOpen) FilledButton(onPressed: () => Navigator.pop(context, 'open'),
                child: const Text('مشاهده دستور')),
            TextButton(onPressed: () => Navigator.pop(context, 'forget'),
                child: const Text('کنارگذاری از این فهرست')),
          ]));
      if (!mounted || company != widget.company || choice == null) return;
      if (choice == 'open') {
        await _openPage(DirectiveDetailPage(company: company, id: result['id'] as String));
      }
      await api.forgetReceipt(company, selected);
      await _loadDirectiveReceipts();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(directiveError(error))));
    }
  }

  String _receiptActionLabel(String action) => const {
    'save_draft': 'ذخیره پیش‌نویس', 'issue': 'ابلاغ دستور', 'report': 'ارسال گزارش',
    'review': 'بررسی گزارش', 'transfer': 'انتقال مسئولیت', 'start': 'شروع کار',
    'close': 'اختتام', 'upload_attachment': 'بارگذاری پیوست', 'discard_staged_attachment': 'کنارگذاری پیوست',
    'mark_directive_read': 'ثبت مشاهده', 'archive_directive': 'بایگانی',
    'discard_directive_draft': 'کنارگذاری پیش‌نویس', 'cancel_directive': 'لغو دستور',
    'extend_directive': 'تمدید مهلت', 'recover_directive': 'تعیین جانشین',
  }[action] ?? 'اقدام روی دستور';

  Future<void> _loadRecovery({int start = 0}) async {
    final generation = ++_recoveryGeneration;
    final office = widget.company;
    if (office.isEmpty) return;
    try {
      final client = context.read<FrappeApiClient>();
      final data = await TaskRecoveryApi(client, office).call(
        'list_task_recovery', {'query': _recoveryQuery, 'start': start},
      );
      if (!mounted || generation != _recoveryGeneration) return;
      setState(() {
        _recovery = data['available'] == true ? data : null;
        _recoveryStart = start;
        _recoveryError = false;
        if (_recovery == null) _recoverySelected = false;
      });
    } catch (_) {
      if (!mounted || generation != _recoveryGeneration) return;
      setState(() {
        _recovery = null;
        _recoveryError = true;
      });
    }
  }

  void _refreshRecovery() {
    setState(() {
      _recovery = null;
      _recoveryError = false;
    });
    _loadRecovery();
    _loadDirectiveReceipts();
    _loadDirectiveRecovery();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load();
      _refreshRecovery();
    }
  }

  @override
  void didUpdateWidget(covariant CartablePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company == widget.company) return;
    ++_directiveRecoveryGeneration;
    _directiveRecoveryPage = null;
    _hasDirectiveRecovery = false;
    _recovery = null;
    _recoverySelected = false;
    _recoveryError = false;
    _recoveryQuery = '';
    _recoverySearch.clear();
    _switchOffice(widget.company);
    _loadRecovery();
    _loadDirectiveReceipts();
    _loadDirectiveRecovery();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      // Default to the active office; the selector appears when the user has
      // more than one permitted office.
      _officeScope = widget.company;
      _authentication = context.read<FrappeApiClient>().authenticationChanges.listen((_) {
        if (!mounted) return;
        ++_loadGeneration;
        ++_recoveryGeneration;
        setState(_clearProtectedData);
        _load();
        _loadDirectiveReceipts();
        _loadDirectiveRecovery();
      });
      _loadOffices();
      _load();
      _loadRecovery();
      _loadDirectiveReceipts();
      _loadDirectiveRecovery();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _authentication?.cancel().ignore();
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    _scroll.dispose();
    _recoverySearch.dispose();
    super.dispose();
  }

  /// The office scope for the task calls: the active office by default, or
  /// every permitted office when the user chose «همه دفاتر مجاز».
  ({String? company, bool allOffices}) get _scope {
    if (_officeScope == _allOffices) return (company: null, allOffices: true);
    final office = _officeScope.isEmpty ? null : _officeScope;
    return (company: office, allOffices: false);
  }

  Future<void> _loadOffices() async {
    try {
      final offices = await context.read<OfficeRepository>().listOffices();
      if (!mounted) return;
      setState(() => _offices = offices.map((o) => o.name).toList());
    } catch (_) {
      // The selector is optional; a failure keeps the active office only.
    }
  }

  Future<void> _load({bool more = false}) async {
    _searchDebounce?.cancel();
    final retryPages = more ? {..._failedPages} : <String>{};
    _failedPages.clear();
    final generation = ++_loadGeneration;
    final scope = _scope;
    final activeOffice = widget.company;
    final query = _search.text.trim();
    final type = _type;
    if (more) {
      setState(() { _loadingMore = true; _pageError = null; });
    } else {
      _taskPages.clear();
      _sentPage = null;
      _directives = [];
      _directiveCursor = null;
      _directivesLoaded = false;
      _directiveCounts = null;
      setState(() { _loading = true; _loadingMore = false; _pageError = null; });
    }
    final warnings = <String>[];
    try {
      final repository = context.read<WorkflowTaskRepository>();
      final client = context.read<FrappeApiClient>();
      if (!client.isAuthenticated || repository.isOfflinePreview) {
        throw StateError('برای دریافت کارتابل واقعی به نشست آنلاین نیاز است.');
      }
      final user = await client.getCurrentUser();
      if (!mounted || generation != _loadGeneration) return;
      final failures = <Object>[];
      if (repository is WorkflowPagedRepository) {
        final paged = repository as WorkflowPagedRepository;
        await Future.wait([
          for (final status in _taskStatuses)
            () async {
              final previous = _taskPages[status];
              if (more && previous != null && previous.nextCursor == null) return;
              try {
                final page = await paged.getTasksPage(status: status,
                    company: scope.company, allOffices: scope.allOffices,
                    cursor: more ? previous?.nextCursor ?? '0' : '0', query: query,
                    cartableCounts: false, documentType: type, sortOrder: _sort.name, view: _queryView, filters: _queryFilters);
                if (!mounted || generation != _loadGeneration) return;
                _documentTypeLabels.addAll(page.documentTypes);
                _modules.addAll(page.documentModules.values.where((module) => module.isNotEmpty));
                _documentTypes.addAll(page.documentTypes.keys);
                final rows = {for (final t in previous?.items ?? <WorkflowTask>[]) t.id: t};
                for (final t in page.items) { rows[t.id] = t; }
                _taskPages[status] = WorkflowPage(rows.values.toList(),
                    nextCursor: page.nextCursor, total: page.total ?? (more ? previous?.total : null), counts: page.counts ?? previous?.counts);
              } catch (error) {
                if (!mounted || generation != _loadGeneration) return;
                if (_securityFailure(error)) _taskPages.remove(status);
                _failedPages.add(status); failures.add(error);
              }
            }(),
          () async {
            final previous = _sentPage;
            if (more && previous != null && previous.nextCursor == null) return;
            try {
              final page = await paged.getInstancesPage(cursor: more ? previous?.nextCursor ?? '0' : '0',
                  company: scope.company, allOffices: scope.allOffices, query: query,
                  documentType: type, sortOrder: _sort.name, view: _queryView, filters: _queryFilters);
              if (!mounted || generation != _loadGeneration) return;
              _documentTypeLabels.addAll(page.documentTypes);
                _modules.addAll(page.documentModules.values.where((module) => module.isNotEmpty));
              _documentTypes.addAll(page.documentTypes.keys);
              final rows = {for (final i in previous?.items ?? <WorkflowInstanceSummary>[]) i.id: i};
              for (final i in page.items) { rows[i.id] = i; }
              _sentPage = WorkflowPage(rows.values.toList(), nextCursor: page.nextCursor, total: page.total ?? (more ? previous?.total : null), counts: page.counts ?? previous?.counts);
            } catch (error) {
              if (!mounted || generation != _loadGeneration) return;
              if (_securityFailure(error)) _sentPage = null;
              _failedPages.add('sent'); failures.add(error);
            }
          }(),
        ]);
        if (!mounted || generation != _loadGeneration) return;
        if (failures.isNotEmpty) {
          warnings.add('بخشی از کارتابل دریافت نشد؛ برای دریافت همان بخش دوباره تلاش کنید.');
        }
      }
      final groups = repository is WorkflowPagedRepository
          ? _taskPages.values.map((p) => p.items).toList()
          : await Future.wait([
              for (final status in ['Open', 'Completed', 'Rejected', 'Cancelled'])
                repository.getMyTasks(status: status, company: scope.company,
                    allOffices: scope.allOffices),
            ]);
      final sent = repository is WorkflowPagedRepository
          ? (_sentPage?.items ?? <WorkflowInstanceSummary>[])
          : await repository.getMyInstances();
      if (!mounted || generation != _loadGeneration) return;
      final complete = repository is CompleteWorkflowLists &&
          (repository as CompleteWorkflowLists).listsAreComplete;
      final capped = repository is! WorkflowPagedRepository && !complete &&
          (groups.any((group) => group.length >= 200) || sent.length >= 200);
      var partial = capped || failures.isNotEmpty;
      var canIssue = false;
      var directives = <Map<String, dynamic>>[];
      try {
        final api = ApiDirectiveRepository(client);
        if (!more || _directiveCursor != null || retryPages.contains('directives')) {
          final page = await api.listPage(scope.company, allOffices: scope.allOffices,
              cursor: more ? _directiveCursor : null, query: query, view: _queryView,
              box: _box.name, sortOrder: _sort.name, filters: _queryFilters,
              directiveState: _type == _directiveType ? _directiveState : null);
          if (!mounted || generation != _loadGeneration) return;
          _directives = {for (final row in [..._directives, ...directiveRows(page['items'])])
            row['id'] as String: row}.values.toList();
          _directiveCursor = page['next_cursor'] as String?;
          _directivesLoaded = true;
          if (page['cartable_counts'] case final Map counts) {
            _directiveCounts = {for (final entry in counts.entries) '${entry.key}': (entry.value as num).toInt()};
          }
        }
        directives = _directives;
        if (!mounted || generation != _loadGeneration) return;
        canIssue = (await api.options(activeOffice))
            .allowedActions
            .contains('issue');
      } catch (error) {
        if (!mounted || generation != _loadGeneration) return;
        if (_securityFailure(error)) {
          _directives = []; _directiveCursor = null; _directivesLoaded = false; _directiveCounts = null;
        }
        directives = _directives;
        _failedPages.add('directives');
        failures.add(error);
        partial = true;
        warnings.add(
            'دستورات مدیر دریافت نشد؛ اتصال، مجوز سازمان یا استقرار سرویس دستورات را بررسی کنید.');
      }
      final tasks = <String, List<WorkflowTask>>{};
      for (final task in groups.expand((group) => group)) {
        final key = task.instance.isEmpty ? 'task:${task.id}' : task.instance;
        final bucket = tasks.putIfAbsent(key, () => []);
        if (!bucket.any((existing) => existing.id == task.id)) bucket.add(task);
      }
      final summaries = {for (final item in sent) item.id: item};
      // Task completion is not instance completion. Resolve the real lifecycle
      // for incoming records in one batch call (PA-032) instead of one request
      // per instance; repositories without the batch method keep the old loop.
      final missing = tasks.keys
          .where((id) => !summaries.containsKey(id) && !id.startsWith('task:'))
          .toList();
      var unavailable = 0;
      if (repository is WorkflowInstanceSummariesRepository) {
        try {
          final fetched = await (repository as WorkflowInstanceSummariesRepository)
              .getInstanceSummaries(missing);
          for (final summary in fetched) {
            summaries[summary.id] = summary;
          }
          // Inaccessible or missing instances are omitted, not an error.
          final visible = fetched.map((summary) => summary.id).toSet();
          for (final id in missing.where((id) => !visible.contains(id))) { tasks.remove(id); }
          unavailable = missing.length - fetched.length;
        } catch (error) {
          if (_securityFailure(error)) {
            for (final id in missing) { tasks.remove(id); }
          }
          // A successful task page must remain visible even if its optional
          // summaries fail; the cards already support the task-title fallback.
          unavailable = missing.length;
        }
      } else {
        for (var offset = 0; offset < missing.length; offset += 6) {
          await Future.wait(missing.skip(offset).take(6).map((id) async {
            try {
              summaries[id] = (await repository.getInstance(id)).summary;
            } catch (error) {
              if (_securityFailure(error)) tasks.remove(id);
              unavailable++;
            }
          }));
        }
      }
      if (unavailable > 0) {
        warnings.add(
            'وضعیت گردش برخی دریافتی‌ها قابل دریافت نیست؛ آمار باز و در جریان ممکن است ناقص باشد.');
      }
      if (capped) {
        warnings.add(
            'سقف ۲۰۰ رکورد یکی از فهرست‌های سرور پر شده است. آمار فقط مربوط به داده‌های دریافت‌شده است، نه کل کارتابل.');
      }
      final sentIds = sent.map((item) => item.id).toSet();
      final ids = {...summaries.keys, ...tasks.keys};
      final items = [
        for (final id in ids)
          if (!directives.any((d) => d['workflow_instance'] == id))
            _Item.workflow(
                id, summaries[id], tasks[id] ?? [], sentIds.contains(id)),
        for (final directive in directives) _Item.directive(directive),
      ];
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _name = user.fullName.isNotEmpty ? user.fullName : user.userId;
        _items = items;
        if (type == null) _documentTypes.addAll(items.map((item) => item.typeKey));
        _serverFilters = repository is WorkflowPagedRepository;
        _warnings = warnings;
        _partial = partial || unavailable > 0;
        _canIssue = canIssue;
        _error = null;
        _loading = false;
        _loadingMore = false;
        _pageError = failures.isEmpty ? null : failureMessage(failures.first);
      });
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      if (more) {
        if (_securityFailure(error)) setState(_clearProtectedData);
        setState(() { _loadingMore = false; _pageError = failureMessage(error); });
        return;
      }
      setState(() {
        // Do not retain possibly revoked records after an access/session error.
        _items = [];
        _name = '';
        _error = error is StateError
            ? error.message.toString()
            : failureMessage(error);
        _loading = false;
      });
    }
  }

  Future<void> _openPage(Widget page) async {
    final repository = context.read<WorkflowTaskRepository>();
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => RepositoryProvider<WorkflowTaskRepository>.value(
        value: repository,
        child: page,
      ),
    ));
    // Filters, selected tab, search and scroll controller survive navigation.
    if (mounted) {
      await _load();
      await _loadDirectiveReceipts();
      await _loadDirectiveRecovery();
    }
  }

  Future<void> _open(_Item item) async {
    if (item.directiveData != null) {
      return _openPage(
          DirectiveDetailPage(company: item.directiveData!['company'] as String, id: item.id));
    }
    final tasks = item.tasks;
    if (_box == _Box.sent && item.summary != null) {
      return _openPage(WorkflowInstanceDetailPage(instance: item.id));
    }
    if (tasks.length == 1) {
      return _openPage(WorkflowTaskDetailPage(task: tasks.single.id));
    }
    if (tasks.length > 1) {
      final task = await showModalBottomSheet<WorkflowTask>(
        context: context,
        isScrollControlled: true,
        builder: (context) => Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * .65,
              child: ListView(children: [
                const ListTile(title: Text('اقدام‌ها و پیش‌نویس‌های این گردش')),
                for (final task in tasks)
                  ListTile(
                    title: Text(persianWorkflowStageTitle(task.title)),
                    subtitle: Text(
                        persianWorkflowStatus(task.status)),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => Navigator.pop(context, task),
                  ),
              ]),
            ),
          ),
        ),
      );
      if (task != null && mounted) {
        await _openPage(WorkflowTaskDetailPage(task: task.id));
      }
      return;
    }
    await _openPage(WorkflowInstanceDetailPage(instance: item.id));
  }

  List<_Item> get _visible {
    final query = _normalize(_search.text.trim());
    final rows = _items.where((item) {
      final inBox = {'others', 'referrals'}.contains(_queryView) || (switch (_box) {
        _Box.incoming => item.incoming && !item.archived,
        _Box.sent => item.sent && !item.archived,
        _Box.inprogress => item.open && !item.archived,
        _Box.archive => item.archived,
      });
      return inBox &&
          (_metric == null || item.matches(_metric!)) &&
          ((_serverFilters && (item.directiveData == null ? _type != _directiveType : _type == null || _type == _directiveType)) ||
            ((!_serverFilters && (_type == null || item.typeKey == _type)) &&
            (query.isEmpty ||
              _normalize(
                      '${item.id} ${item.title} ${item.type} ${item.sender} ${item.recipients}')
                  .contains(query))));
    }).toList();
    rows.sort((a, b) {
      if (_sort == _Sort.due) {
        final dueOrder = _compareDates(a.due, b.due);
        if (dueOrder != 0) return dueOrder;
      }
      if (_sort == _Sort.priority) {
        final priorityOrder = (b.priority ?? -1).compareTo(a.priority ?? -1);
        if (priorityOrder != 0) return priorityOrder;
        final dueOrder = _compareDates(a.due, b.due);
        if (dueOrder != 0) return dueOrder;
      }
      // Missing dates remain last in either direction.
      if (a.date == null && b.date != null) return 1;
      if (b.date == null && a.date != null) return -1;
      final dateOrder = a.date == null ? 0 : a.date!.compareTo(b.date!);
      final order = _sort == _Sort.oldest ? dateOrder : -dateOrder;
      return order != 0 ? order : a.id.compareTo(b.id);
    });
    return rows;
  }

  int _compareDates(DateTime? first, DateTime? second) {
    if (first == null) return second == null ? 0 : 1;
    return second == null ? -1 : first.compareTo(second);
  }

  void _clearFilters() {
    setState(() {
        _search.clear();
        _type = null;
        _directiveState = null;
        _metric = null;
        _sort = _Sort.newest;
        _view = 'all';
        _queryFilters.clear();
      });
    _load();
  }

  /// Switches the office scope and reloads the list, counters and filters
  /// together. The previous office's rows are cleared first so nothing stale
  /// lingers while the new scope loads.
  void _switchOffice(String scope) {
    setState(() {
      _officeScope = scope;
      _queryFilters.clear();
      _view = 'all';
      _metric = null;
      _search.clear();
      _items = [];
      _documentTypes.clear();
      _documentTypeLabels.clear();
    _modules.clear();
      _warnings = [];
      _error = null;
      _canIssue = false;
      _partial = false;
      _type = null;
      _directiveState = null;
      _loading = true;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AsoudColors.background,
        bottomNavigationBar: widget.embedded
            ? null
            : DirectiveBottomBar(company: widget.company),
        appBar: AsoudHeader(
          title: 'کارتابل من',
          subtitle: _name.isEmpty ? 'کارتابل سازمانی' : _name,
          action: IconButton(
            tooltip: 'تازه‌سازی',
            onPressed: _loading ? null : () { _load(); _refreshRecovery(); },
            icon: const Icon(Icons.refresh, color: AsoudColors.primary),
          ),
        ),
        body: _recoverySelected ? _recoveryBody() : SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: () async {
              if (!_loading) {
                _refreshRecovery();
                await _load();
              }
            },
            child: CustomScrollView(
              key: const PageStorageKey('unified-cartable'),
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  sliver: SliverList.list(children: [
                    if (_loading) const LinearProgressIndicator(),
                    const SizedBox(height: 12),
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _metricCard(_Metric.open, 'موارد باز',
                              Icons.folder_open, AsoudColors.primary),
                          const SizedBox(width: 6),
                          _metricCard(_Metric.action, 'نیازمند اقدام',
                              Icons.pending_actions, AsoudColors.warning),
                          const SizedBox(width: 6),
                          _metricCard(_Metric.overdue, 'معوق', Icons.schedule,
                              AsoudColors.danger),
                        ]),
                    if (_offices.length > 1) ...[
                      const SizedBox(height: 10),
                      _officeSelector(),
                    ],
                    const SizedBox(height: 6),
                    if (_recovery != null)
                      _recoveryButton(),
                    if (_hasDirectiveRecovery)
                      TextButton.icon(onPressed: _showDirectiveRecovery,
                        icon: const Icon(Icons.manage_accounts_outlined),
                        label: const Text('تعیین مدیر جانشین دستورات')),
                    if (_pendingDirectiveReceipts > 0)
                      TextButton.icon(onPressed: _showDirectiveReceipts,
                        icon: const Icon(Icons.sync_problem),
                        label: Text('بررسی ارسال‌های نامشخص دستورات ($_pendingDirectiveReceipts)')),
                    Text(
                        _partial
                            ? 'بخشی از اطلاعات در دسترس نیست · مستقل از تب و فیلتر'
                            : 'آمار موارد مرتبط · مستقل از تب و فیلتر',
                        style: const TextStyle(
                            fontSize: 10, color: AsoudColors.muted)),
                    const SizedBox(height: 12),
                    _tabs(),
                    if (_canIssue)
                      Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: FilledButton.icon(
                              onPressed: () => _openPage(
                                  DirectiveCreatePage(company: widget.company)),
                              icon: const Icon(Icons.add),
                              label: const Text('دستور جدید'))),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                          child: TextField(
                        controller: _search,
                        onChanged: _searchChanged,
                        decoration: InputDecoration(
                          hintText: 'جست‌وجوی کارتابل',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'پاک کردن جست‌وجو',
                                  icon: const Icon(Icons.close),
                                  onPressed: () { _search.clear(); _load(); },
                                ),
                          filled: true,
                          fillColor: AsoudColors.surface,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      )),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: _filtersOpen
                            ? 'بستن فیلترها'
                            : 'نوع سند و مرتب‌سازی',
                        isSelected: _filtersOpen ||
                            _type != null ||
                            _sort != _Sort.newest,
                        onPressed: () =>
                            setState(() => _filtersOpen = !_filtersOpen),
                        icon: const Icon(Icons.tune),
                      ),
                    ]),
                    if (_filtersOpen) _filterPanel(),
                    if (_metric != null ||
                        _type != null ||
                        _search.text.isNotEmpty ||
                        _sort != _Sort.newest)
                      Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                              onPressed: _clearFilters,
                              icon: const Icon(Icons.filter_alt_off_outlined,
                                  size: 18),
                              label: const Text('پاک کردن فیلترهای فعال'))),
                    TextButton.icon(
                      onPressed: () => _openPage(
                          WorkflowTasksPage(company: _officeScope)),
                      icon: const Icon(Icons.fact_check_outlined),
                      label: const Text('نیازمند اقدام من و ادامه پیش‌نویس‌ها'),
                    ),
                    if (widget.company.isNotEmpty)
                      TextButton.icon(icon: const Icon(Icons.event_note),
                        label: const Text('یادآور شخصی در تقویم'),
                        onPressed: () => _openPage(AsoudCalendar(company: widget.company, createReminder: true))),
                    if (_error != null) _notice(_error!, error: true),
                    if (_error == null && !_loading)
                      for (final warning in _warnings) _notice(warning),
                    if (!_loading && _error == null && visible.isEmpty && !_hasMore)
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Column(children: [
                            const Icon(Icons.inbox_outlined,
                                size: 48, color: AsoudColors.muted),
                            const SizedBox(height: 12),
                            Text(_box == _Box.archive
                                ? 'مورد بایگانی‌شده‌ای دریافت نشد'
                                : 'موردی با این شرایط پیدا نشد'),
                            const SizedBox(height: 6),
                            const Text('تب یا فیلترها را تغییر دهید.',
                                style: TextStyle(color: AsoudColors.muted)),
                          ])),
                  ]),
                ),
                if (_loadingMore)
                  const SliverToBoxAdapter(child: LinearProgressIndicator()),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverList.builder(
                    itemCount: visible.length,
                    itemBuilder: (_, index) => _card(visible[index]),
                  ),
                ),
                if (_hasMore && !_loadingMore)
                  SliverToBoxAdapter(child: TextButton(
                    onPressed: _loadMore, child: Text(_pageError ?? 'ادامه'))),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// A compact office selector shown when the user may access more than one
  /// office. The active office is the default; «همه دفاتر مجاز» covers all.
  Widget _officeSelector() {
    final options = [
      for (final office in _offices) (office, office),
      (_allOffices, 'همه دفاتر مجاز'),
    ];
    final current = options.any((o) => o.$1 == _officeScope)
        ? _officeScope
        : (options.first.$1);
    return Container(
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AsoudColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AsoudColors.border),
      ),
      child: Row(children: [
        const Icon(Icons.business_outlined,
            size: 18, color: AsoudColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              key: ValueKey('cartable-office:$_officeScope'),
              value: current,
              isExpanded: true,
              isDense: true,
              icon: const Icon(Icons.expand_more, size: 18),
              items: [
                for (final option in options)
                  DropdownMenuItem(
                      value: option.$1,
                      child: Text(option.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12))),
              ],
              onChanged: _loading ? null : (value) {
                if (value != null) _switchOffice(value);
              },
            ),
          ),
        ),
      ]),
    );
  }

  Widget _recoveryButton() => Card(
    color: AsoudColors.surface,
    child: ListTile(
      leading: const Icon(Icons.admin_panel_settings_outlined, color: AsoudColors.warning),
      title: const Text('تعیین تکلیف'),
      trailing: Text('${_recovery?['count'] ?? 0}'),
      onTap: () {
        setState(() {
          _recoverySelected = true;
          _recovery = null;
        });
        _loadRecovery();
      },
    ),
  );

  Widget _recoveryBody() {
    final data = _recovery;
    final rows = data?['items'] as List? ?? const [];
    return SafeArea(
      child: ListView(
        key: const PageStorageKey('cartable-recovery'),
        padding: const EdgeInsets.all(16),
        children: [
          TextButton(onPressed: () => setState(() => _recoverySelected = false),
            child: const Text('بازگشت به کارتابل')),
          const Card(child: ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('وظایفی که مجاز به مدیریت آن‌ها هستید؛ نه وظایف تخصیص‌یافته به شما.'),
          )),
          TextField(
            controller: _recoverySearch,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(labelText: 'جست‌وجوی وظایف تعیین تکلیف'),
            onSubmitted: (value) {
              _recoveryQuery = value;
              setState(() { _recovery = null; _recoveryError = false; });
              _loadRecovery();
            },
          ),
          if (_recoveryError)
            TextButton(onPressed: _loadRecovery, child: const Text('دریافت اطلاعات انجام نشد. تلاش دوباره')),
          if (data == null && !_recoveryError) const LinearProgressIndicator(),
          if (data != null && rows.isEmpty) const ListTile(title: Text('وظیفه‌ای برای تعیین تکلیف وجود ندارد.')),
          for (final row in rows.whereType<Map>())
            Card(color: AsoudColors.surface, child: ListTile(
              leading: const Icon(Icons.assignment_ind_outlined, color: AsoudColors.warning),
              title: Text('${row['action_label']}'),
              subtitle: Text(
                '${row['secretariat']} · ${row['assignee']}\nنیازمند تعیین تکلیف'
                '${_recoveryDate(row)}',
              ),
              onTap: () async {
                final office = widget.company;
                // Drop live metadata until the same-context list is refreshed.
                setState(() => _recovery = null);
                final transferred = await Navigator.of(context).push<bool>(MaterialPageRoute(
                  builder: (_) => WorkflowTaskDetailPage(task: '${row['task']}', recoveryCompany: office),
                ));
                if (mounted && office == widget.company) {
                  if (transferred == true) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('مسئول وظیفه تغییر کرد.')),
                    );
                  }
                  await _loadRecovery(start: transferred == true ? 0 : _recoveryStart);
                }
              },
            )),
          if (data?['next_start'] case final int next)
            TextButton(onPressed: () => _loadRecovery(start: next), child: const Text('صفحه بعد')),
          if (data != null && _recoveryStart > 0)
            TextButton(
              onPressed: () => _loadRecovery(start: (_recoveryStart - 25).clamp(0, _recoveryStart)),
              child: const Text('صفحه قبل'),
            ),
        ],
      ),
    );
  }

  String _recoveryDate(Map row) {
    final due = row['due_on'];
    final raw = due ?? row['assigned_on'];
    if (raw is! String || DateTime.tryParse(raw) == null) return '';
    return '\n${due == null ? 'تاریخ تخصیص' : 'مهلت'}: ${formatJalaliDateTimeIso(raw)}';
  }

  Widget _metricCard(_Metric metric, String label, IconData icon, Color color) {
    final selected = _metric == metric;
    final serverCount = _type == _directiveType ? 0
        : _sentPage?.counts?[metric.name] ??
            (_taskPages['Open'] ?? _taskPages.values.firstOrNull)?.counts?[metric.name];
    final directiveCount = _type != null && _type != _directiveType ? 0 : _directiveCounts?[metric.name] ??
        (_directivesLoaded && _directiveCursor == null
            ? _items.where((item) => item.directiveData != null && item.matches(metric)).length : null);
    final count = _partial || directiveCount == null ? null : serverCount == null
        ? (_serverFilters ? null : _items.where((item) => item.matches(metric) && (_type == null || item.typeKey == _type)).length)
        : serverCount + directiveCount;
    return Expanded(
        child: Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: color.withValues(alpha: .08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
              color: selected ? color : Colors.transparent, width: 2),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            setState(() {
              _metric = selected ? null : metric;
              _box = _Box.inprogress;
              _view = 'all';
            });
            _load();
          },
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Column(children: [
                Icon(icon, color: color, size: 23),
                const SizedBox(height: 5),
                Text(_loading || _error != null || count == null ? '—' : toPersianDigits(count),
                    style: TextStyle(
                        color: color,
                        fontSize: 23,
                        fontWeight: FontWeight.w900)),
                Text(label,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: color, fontSize: 11)),
              ])),
        ),
      ),
    ));
  }

  Widget _tabs() {
    const tabs = [
      (_Box.incoming, 'دریافتی', Icons.move_to_inbox_outlined),
      (_Box.sent, 'ارسالی', Icons.outbox_outlined),
      (_Box.inprogress, 'در جریان', Icons.autorenew),
      (_Box.archive, 'بایگانی', Icons.archive_outlined),
    ];
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final tab in tabs)
        Expanded(
            child: Semantics(
          selected: _box == tab.$1,
          button: true,
          child: Material(
            color: _box == tab.$1
                ? AsoudColors.primary.withValues(alpha: .09)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                setState(() {
                  _box = tab.$1;
                  _metric = null;
                  _view = 'all';
                });
                _load();
              },
              child: Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
                  child: Column(children: [
                    Icon(tab.$3,
                        color: _box == tab.$1
                            ? AsoudColors.primary
                            : AsoudColors.muted),
                    const SizedBox(height: 6),
                    Text(tab.$2,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 11,
                            color: _box == tab.$1
                                ? AsoudColors.primary
                                : AsoudColors.muted)),
                  ])),
            ),
          ),
        )),
    ]);
  }

  Widget _filterPanel() {
    final types = <String>{_noDocument, _directiveType, ..._documentTypes}.toList()
      ..sort((first, second) => _typeLabel(first).compareTo(_typeLabel(second)));
    if (_type != null && !types.contains(_type)) types.add(_type!);
    return Card(
        margin: const EdgeInsets.only(top: 10),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DropdownButtonFormField<String>(
              initialValue: _view, key: ValueKey('view:$_view'), isExpanded: true,
              decoration: const InputDecoration(labelText: 'نمای کارتابل'),
              items: const [
                DropdownMenuItem(value: 'all', child: Text('همهٔ موارد این بخش')),
                DropdownMenuItem(value: 'mine', child: Text('منتظر اقدام من')),
                DropdownMenuItem(value: 'others', child: Text('منتظر اقدام سایر کاربران')),
                DropdownMenuItem(value: 'done', child: Text('اقدامات انجام‌شدهٔ من')),
                DropdownMenuItem(value: 'drafts', child: Text('پیش‌نویس اقدامات')),
                DropdownMenuItem(value: 'referrals', child: Text('ارجاعات من')),
                DropdownMenuItem(value: 'overdue', child: Text('معوق')),
              ],
              onChanged: (value) {
                setState(() { _view = value ?? 'all'; _metric = null; });
                _load();
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _type ?? '',
              key: ValueKey('type:$_type'),
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'نوع سند'),
              items: [
                const DropdownMenuItem(value: '', child: Text('تمام انواع')),
                for (final type in types)
                  DropdownMenuItem(value: type, child: Text(_documentTypeLabels[type] ?? _typeLabel(type))),
              ],
              onChanged: (value) {
                setState(() {
                  _type = value == '' ? null : value;
                  _directiveState = null;
                  _queryFilters.remove('status');
                });
                _load();
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _queryFilters['priority'] ?? '', key: ValueKey('priority:${_queryFilters['priority']}'),
              isExpanded: true, decoration: const InputDecoration(labelText: 'اولویت'),
              items: [const DropdownMenuItem(value: '', child: Text('همهٔ اولویت‌ها')),
                for (final priority in ['Low', 'Normal', 'High', 'Urgent'])
                  DropdownMenuItem(value: priority, child: Text(persianPriorityLabel(priority)))],
              onChanged: (value) { setState(() {
                if (value == null || value.isEmpty) { _queryFilters.remove('priority'); }
                else { _queryFilters['priority'] = value; }
              }); _load(); },
            ),
            const SizedBox(height: 12),
            if (_type == _directiveType)
              DropdownButtonFormField<String>(
                initialValue: _directiveState ?? '', key: ValueKey('directive-state:$_directiveState'),
                isExpanded: true, decoration: const InputDecoration(labelText: 'وضعیت دستور'),
                items: [const DropdownMenuItem(value: '', child: Text('همهٔ وضعیت‌ها')),
                  for (final state in ['Draft', 'Pending', 'In Progress', 'Awaiting Review',
                    'Returned', 'Approved', 'Closed', 'Archived', 'Cancelled'])
                    DropdownMenuItem(value: state, child: Text(directiveLabel(state)))],
                onChanged: (value) {
                  setState(() => _directiveState = value == '' ? null : value);
                  _load();
                },
              )
            else DropdownButtonFormField<String>(
              initialValue: _queryFilters['status'] ?? '', key: ValueKey('status:${_queryFilters['status']}'),
              isExpanded: true, decoration: const InputDecoration(labelText: 'وضعیت گردش'),
              items: [const DropdownMenuItem(value: '', child: Text('همهٔ وضعیت‌ها')),
                for (final status in ['Running', 'Completed', 'Rejected', 'Cancelled', 'Failed'])
                  DropdownMenuItem(value: status, child: Text(persianWorkflowStatus(status)))],
              onChanged: (value) { setState(() {
                if (value == null || value.isEmpty) { _queryFilters.remove('status'); }
                else { _queryFilters['status'] = value; }
              }); _load(); },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _queryFilters['module'] ?? '', key: ValueKey('module:${_queryFilters['module']}'),
              isExpanded: true, decoration: const InputDecoration(labelText: 'ماژول فرم'),
              items: [const DropdownMenuItem(value: '', child: Text('همهٔ ماژول‌ها')),
                for (final module in {..._modules, 'HR', if (_queryFilters['module'] != null) _queryFilters['module']!})
                  DropdownMenuItem(value: module, child: Text(formModules[module] ?? 'سایر فرم‌ها'))],
              onChanged: (value) { setState(() {
                if (value == null || value.isEmpty) { _queryFilters.remove('module'); }
                else { _queryFilters['module'] = value; }
              }); _load(); },
            ),
            const SizedBox(height: 12),
            for (final field in const {'date_from': 'از تاریخ ثبت', 'date_to': 'تا تاریخ ثبت',
              'due_from': 'سررسید از', 'due_to': 'سررسید تا'}.entries) ...[
              AsoudFormDateValue(label: field.value, value: _queryFilters[field.key] ?? '',
                onChanged: (value) {
                  setState(() { if (value.isEmpty) { _queryFilters.remove(field.key); }
                    else { _queryFilters[field.key] = value; } });
                  _searchChanged('');
                }),
              const SizedBox(height: 8),
            ],
            DropdownButtonFormField<_Sort>(
              initialValue: _sort,
              key: ValueKey(_sort),
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'مرتب‌سازی'),
              items: const [
                DropdownMenuItem(
                    value: _Sort.newest, child: Text('جدیدترین ابتدا')),
                DropdownMenuItem(
                    value: _Sort.oldest, child: Text('قدیمی‌ترین ابتدا')),
                DropdownMenuItem(
                    value: _Sort.priority, child: Text('اولویت بالاتر ابتدا')),
                DropdownMenuItem(value: _Sort.due, child: Text('نزدیک‌ترین سررسید')),
              ],
              onChanged: (value) {
                setState(() => _sort = value ?? _Sort.newest); _load();
              },
            ),
            if (_sort == _Sort.priority)
              const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                      'موارد بدون اولویت در انتها، بر اساس تاریخ نمایش داده می‌شوند.',
                      style:
                          TextStyle(fontSize: 11, color: AsoudColors.muted))),
            Wrap(alignment: WrapAlignment.end, children: [
              TextButton(
                  onPressed: _clearFilters, child: const Text('پاک کردن')),
              TextButton(
                  onPressed: () => setState(() => _filtersOpen = false),
                  child: const Text('اعمال و بستن')),
            ]),
          ]),
        ));
  }

  Widget _notice(String message, {bool error = false}) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: error ? AsoudColors.dangerSurface : AsoudColors.warningSurface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(message,
              style: TextStyle(
                  fontSize: 11,
                  color: error ? AsoudColors.danger : AsoudColors.warning)),
          if (error)
            TextButton(
                onPressed: _loading ? null : _load,
                child: const Text('تلاش مجدد')),
        ]),
      );

  Widget _card(_Item item) => Card(
        key: ValueKey(item.id),
        margin: const EdgeInsets.only(bottom: 10),
        color: AsoudColors.surface,
        elevation: 1,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AsoudColors.border)),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _open(item),
          child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const AsoudIconBox(
                        icon: Icons.description_outlined,
                        color: AsoudColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(item.type,
                              style: const TextStyle(
                                  fontSize: 11, color: AsoudColors.primary)),
                          if (item.tracking.isNotEmpty) Text(item.tracking,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                  fontSize: 10, color: AsoudColors.muted)),
                        ])),
                  ]),
                  const SizedBox(height: 10),
                  Text(item.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AsoudColors.text)),
                  const SizedBox(height: 8),
                  Text('وضعیت: ${item.status}',
                      style: const TextStyle(fontSize: 12)),
                  if (item.company.isNotEmpty) Text('دفتر: ${item.company}', style: const TextStyle(fontSize: 11)),
                  if (item.summary?.currentStageTitle.isNotEmpty == true)
                    Text('مرحله: ${persianWorkflowStageTitle(item.summary!.currentStageTitle)}', style: const TextStyle(fontSize: 11)),
                  if (item.priority != null) Text('اولویت: ${persianPriorityLabel(item.priorityCode)}', style: const TextStyle(fontSize: 11)),
                  if (item.recipients.isNotEmpty)
                    Text('مسئول فعلی: ${item.recipients}',
                        style: const TextStyle(fontSize: 11)),
                  if (_box != _Box.sent && item.sender.isNotEmpty)
                    Text('فرستنده: ${item.sender}',
                        style: const TextStyle(fontSize: 11)),
                  if (item.date != null) _dateLine('تاریخ', item.date!),
                  if (item.due != null) _dateLine('سررسید', item.due!),
                  if (item.overdue)
                    const Text('مهلت انجام گذشته است',
                        style: TextStyle(
                            color: AsoudColors.danger,
                            fontSize: 11,
                            fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  const Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text('مشاهده جزئیات',
                            style: TextStyle(color: AsoudColors.primary)),
                        Icon(Icons.chevron_left, color: AsoudColors.primary),
                      ]),
                ],
              )),
        ),
      );

  Widget _dateLine(String label, DateTime date) => Text(
        '$label: ${formatJalaliDateTimeIso(date.toLocal().toIso8601String())}',
        style: const TextStyle(fontSize: 11, color: AsoudColors.muted),
      );
}

String _normalize(String value) => value
    .toLowerCase()
    .replaceAll('ي', 'ی')
    .replaceAll('ك', 'ک')
    .replaceAll('\u200c', ' ');

/// One row per workflow instance, never one row per task plus its instance.
class _Item {
  _Item.directive(Map<String, dynamic> data)
      : id = data['id'] as String,
        summary = null,
        tasks = [],
        sent = data['sent'] == true,
        directiveData = data;
  _Item.workflow(this.id, this.summary, List<WorkflowTask> tasks, this.sent)
      : directiveData = null,
        tasks = [...tasks]..sort((a, b) {
            if (a.status == 'Open' && b.status != 'Open') return -1;
            if (b.status == 'Open' && a.status != 'Open') return 1;
            return (b.assignedOn ?? DateTime(1970))
                .compareTo(a.assignedOn ?? DateTime(1970));
          });

  final String id;
  final Map<String, dynamic>? directiveData;
  final WorkflowInstanceSummary? summary;
  final List<WorkflowTask> tasks;
  final bool sent;
  bool get incoming => directiveData?['incoming'] as bool? ?? tasks.isNotEmpty;
  bool get archived => directiveData?['archived'] == true ||
      (directiveData == null && _followupTask == null && const {'Completed', 'Rejected', 'Cancelled', 'Failed'}.contains(summary?.status));
  bool get action =>
      directiveData?['needs_action'] as bool? ??
      !archived && tasks.any((task) => task.canAct);
  bool get open =>
      directiveData?['open'] as bool? ??
      (_followupTask != null || (summary != null ? summary!.status == 'Running' : action));
  bool get overdue =>
      directiveData?['overdue'] as bool? ??
      (open &&
          tasks.any((task) =>
              task.canAct &&
              task.dueOn != null &&
              task.dueOn!.isBefore(DateTime.now())));
  /// The open task asking the user to act on a piece of equipment, if any.
  WorkflowTask? get _followupTask {
    for (final task in tasks) {
      if (task.status == 'Open' && task.followup.isNotEmpty) return task;
    }
    return null;
  }

  String get title =>
      directiveData?['subject'] as String? ??
      _followupTask?.title ??
      (summary?.subject.isNotEmpty == true
          ? summary!.subject
          : tasks.isNotEmpty
              ? persianWorkflowStageTitle(tasks.first.title)
              : 'گردش کار');
  String get typeKey => directiveData != null
      ? _directiveType : summary?.documentTypeKey.isNotEmpty == true ? summary!.documentTypeKey
      : summary?.referenceDoctype.isNotEmpty == true
          ? summary!.referenceDoctype
          : tasks.isNotEmpty && tasks.first.documentType.isNotEmpty
              ? tasks.first.documentType : _noDocument;
  String get type => summary?.documentTypeLabel.isNotEmpty == true ? summary!.documentTypeLabel : _typeLabel(typeKey);
  String get status => directiveData != null
      ? directiveLabel(directiveData!['status'] as String)
      : summary == null
          ? 'وضعیت گردش دریافت نشده'
          : stoppedOutcomeLabel(
                  status: summary!.status, endOutcome: summary!.endOutcome) ??
              persianWorkflowStatus(summary!.status);
  String get sender => directiveData?['sender'] as String? ?? summary?.senderName ?? '';
  String get recipients => directiveData != null
      ? directiveRows(directiveData!['executors'])
          .map((e) => directiveMap(e['person'])['name'])
          .join('، ')
      : summary?.assigneeNames.join('، ') ?? '';
  String get company => directiveData?['company'] as String? ?? summary?.company ?? (tasks.isEmpty ? '' : tasks.first.company);
  String get tracking => directiveData?['number'] as String? ?? (summary?.referenceDoctype == 'ASOUD Workflow Request' ? summary!.referenceName : '');
  String get priorityCode => directiveData?['priority'] as String? ?? summary?.priority ?? (tasks.isEmpty ? '' : tasks.first.priority);
  int? get priority => const {
    'Low': 0, 'Medium': 1, 'Normal': 1, 'High': 2, 'Urgent': 3,
  }[directiveData?['priority'] ?? summary?.priority ??
      (tasks.isEmpty ? null : tasks.first.priority)];
  DateTime? get date => directiveData != null
      ? DateTime.tryParse(directiveData!['creation'] as String)
      : summary?.startedOn ?? (tasks.isEmpty ? null : tasks.first.assignedOn);
  DateTime? get due {
    if (directiveData != null) {
      return DateTime.tryParse(directiveData!['due_date'] as String? ?? '');
    }
    if (summary?.cartableDueKnown == true) return summary!.cartableDueOn;
    final dates = tasks
        .where((task) => task.status == 'Open' && task.dueOn != null)
        .map((task) => task.dueOn!)
        .toList()
      ..sort();
    return dates.isEmpty ? null : dates.first;
  }

  bool matches(_Metric metric) => switch (metric) {
        _Metric.open => open,
        _Metric.action => action,
        _Metric.overdue => overdue,
      };
}

String _typeLabel(String key) =>
    key == _noDocument ? 'گردش کار' : persianDoctypeLabel(key);
