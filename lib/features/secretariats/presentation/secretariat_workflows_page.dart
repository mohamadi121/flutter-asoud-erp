import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart' show toPersianDigits;
import '../../../core/widgets/app_fields.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../data/secretariat_workflows.dart';

const _officeChanged =
    'دفتر جاری تغییر کرده است. از دفترهای من دوباره وارد شوید.';

bool _isOfficeChange(Object e) =>
    e is ApiException && e.message.contains('دفتر جاری تغییر کرده');
const _directions = {
  'all': 'کل ارتباطات',
  'Incoming': 'وارده',
  'Outgoing': 'صادره'
};
const _policies = {
  'Fixed': 'دفتر ثبت مشخص',
  'DuringAction': 'انتخاب توسط کاربر مجاز هنگام اقدام'
};

String _error(Object e) =>
    e is ApiException && (e.code ?? '').startsWith('SECRETARIAT_')
        ? e.message
        : failureMessage(e);

String _requestKey() {
  final random = Random.secure();
  return List.generate(32, (_) => random.nextInt(16).toRadixString(16)).join();
}

class SecretariatWorkflowsPage extends StatelessWidget {
  const SecretariatWorkflowsPage(
      {super.key,
      required this.company,
      required this.secretariat,
      required this.title,
      required this.repository,
      this.currentOffice});

  final String company, secretariat, title;
  final SecretariatWorkflowsRepository repository;
  final ValueListenable<String>? currentOffice;

  bool get current => currentOffice == null || currentOffice!.value == company;

  @override
  Widget build(BuildContext context) => _WorkflowList(scope: this);
}

class _WorkflowList extends StatefulWidget {
  const _WorkflowList({required this.scope, this.picker = false});
  final SecretariatWorkflowsPage scope;
  final bool picker;

  @override
  State<_WorkflowList> createState() => _WorkflowListState();
}

class _WorkflowListState extends State<_WorkflowList> {
  SecretariatWorkflowsPage get scope => widget.scope;
  final _search = TextEditingController();
  Timer? _debounce;
  int _generation = 0;
  bool _blocked = false;
  bool _loading = true;
  bool _navigation = false;
  String _direction = 'all';
  String? _failure;
  Map? _data;
  List<Map> _items = [];

  @override
  void initState() {
    super.initState();
    scope.currentOffice?.addListener(_officeListener);
    _blocked = !scope.current;
    if (!_blocked) unawaited(_load());
  }

  void _officeListener() {
    if (scope.current) return;
    _debounce?.cancel();
    setState(() {
      _generation++;
      _blocked = true;
      _data = null;
      _items = [];
    });
  }

  @override
  void dispose() {
    scope.currentOffice?.removeListener(_officeListener);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({int start = 0}) async {
    if (_blocked || !scope.current) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final data = widget.picker
          ? await scope.repository.workflowChoices(
              scope.company, scope.secretariat, _search.text, start)
          : await scope.repository.workflowLinks(scope.company,
              scope.secretariat, _search.text, _direction, start);
      if (!mounted || generation != _generation || !scope.current) return;
      setState(() {
        _data = data;
        _items = [
          if (start > 0) ..._items,
          ...(data['items'] as List).cast<Map>()
        ];
        _loading = false;
      });
    } on Object catch (e) {
      if (!mounted || generation != _generation || !scope.current) return;
      setState(() {
        if (_isOfficeChange(e)) {
          _blocked = true;
          _data = null;
          _items = [];
        }
        _failure = _error(e);
        _loading = false;
      });
    }
  }

  void _searchChanged(String _) {
    _debounce?.cancel();
    setState(() {
      _generation++;
      _loading = true;
    });
    _debounce = Timer(const Duration(milliseconds: 300), _load);
  }

  Future<void> _edit(String definition, {String? stage}) async {
    if (_navigation || _blocked) return;
    _navigation = true;
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) =>
            _LinkForm(scope: scope, definition: definition, stage: stage)));
    _navigation = false;
    if (!mounted || saved != true || _blocked) return;
    if (widget.picker) {
      Navigator.pop(context, true);
    } else {
      await _saved();
    }
  }

  Future<void> _saved() async {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تنظیمات ارتباط گردش کار ذخیره شد.')));
    await _load();
  }

  Future<void> _choose() async {
    if (_navigation || _blocked) return;
    _navigation = true;
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => _WorkflowList(scope: scope, picker: true)));
    _navigation = false;
    if (mounted && !_blocked && saved == true) await _saved();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final secretariat = data?['secretariat'] as Map?;
    return _screen(
        widget.picker ? 'انتخاب فرآیند' : 'تنظیمات گردش کار',
        scope.title,
        _blocked
            ? const Center(child: Text(_officeChanged))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(padding: const EdgeInsets.all(14), children: [
                  if (!widget.picker && secretariat != null) ...[
                    _card('${secretariat['title']}', Icons.domain_outlined,
                        AsoudColors.primary, [
                      Text(
                          '${secretariat['code']} • ${secretariat['active'] == true ? 'فعال' : 'غیرفعال'}'),
                      Text('${secretariat['company_name']}')
                    ]),
                    if (_failure == null)
                      Row(children: [
                        for (final (direction, icon, color) in [
                          ('all', Icons.alt_route, const Color(0xff8054ca)),
                          (
                            'Incoming',
                            Icons.mark_email_read_outlined,
                            const Color(0xff18835c)
                          ),
                          (
                            'Outgoing',
                            Icons.send_outlined,
                            AsoudColors.primary
                          ),
                        ])
                          Expanded(
                              child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () {
                                        setState(() => _direction = direction);
                                        unawaited(_load());
                                      },
                                      child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 8, horizontal: 3),
                                          decoration: BoxDecoration(
                                              color:
                                                  color.withValues(alpha: 0.10),
                                              border: Border.all(
                                                  color: _direction == direction
                                                      ? color
                                                      : Colors.transparent),
                                              borderRadius:
                                                  BorderRadius.circular(12)),
                                          child: Column(children: [
                                            Icon(icon, size: 18, color: color),
                                            Text(
                                                '${data!['counts'][direction]}',
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.bold)),
                                            Text(_directions[direction]!,
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                    fontSize: 11))
                                          ]))))),
                      ]),
                    if (data?['can_manage'] == true)
                      FilledButton.icon(
                          onPressed: _choose,
                          icon: const Icon(Icons.link),
                          label: const Text('اتصال به گردش کار موجود')),
                  ],
                  if (widget.picker)
                    _card('فرآیندهای موجود دفتر کار', Icons.alt_route,
                        AsoudColors.primary, const [
                      Text('یک فرآیند معتبر و آماده را انتخاب کنید.')
                    ]),
                  TextField(
                      controller: _search,
                      maxLength: 120,
                      onChanged: _searchChanged,
                      decoration: InputDecoration(
                          counterText: '',
                          prefixIcon: const Icon(Icons.search),
                          hintText: widget.picker
                              ? 'جست‌وجوی فرآیند...'
                              : 'جست‌وجوی فرآیند مرتبط...')),
                  const SizedBox(height: 10),
                  if (_loading) const LinearProgressIndicator(),
                  if (_failure != null) ...[
                    Text(_failure!),
                    TextButton(
                        onPressed: _load, child: const Text('تلاش دوباره'))
                  ],
                  if (!_loading && _failure == null && data != null) ...[
                    if (!widget.picker)
                      Text('فرآیندهای مرتبط • ${data['total']}'),
                    if (_items.isEmpty)
                      _card(
                          widget.picker
                              ? 'فرآیندی پیدا نشد.'
                              : data['counts']['all'] == 0
                                  ? 'هنوز ارتباطی با گردش کار تعریف نشده است.'
                                  : 'نتیجه‌ای برای این جست‌وجو یا فیلتر یافت نشد.',
                          Icons.alt_route_outlined,
                          AsoudColors.muted,
                          []),
                    if (_items.isEmpty &&
                        !widget.picker &&
                        data['counts']['all'] != 0)
                      TextButton(
                          onPressed: () {
                            _debounce?.cancel();
                            _search.clear();
                            setState(() => _direction = 'all');
                            unawaited(_load());
                          },
                          child: const Text('نمایش همه')),
                    for (final item in _items)
                      _item(item, data['can_manage'] == true),
                    if (data['next_start'] case final int next)
                      OutlinedButton(
                          onPressed: () => _load(start: next),
                          child: const Text('نمایش بیشتر')),
                  ],
                  if (!widget.picker)
                    _card('گردش کار مشترک آسود', Icons.info_outline,
                        AsoudColors.primary, const [
                      Text(
                          'گردش کار جدید ساخته نمی‌شود. این ارتباط فقط برای آماده‌سازی است و شماره یا وظیفه ایجاد نمی‌کند.'),
                    ]),
                ]),
              ));
  }

  Widget _item(Map item, bool canManage) {
    final workflow = widget.picker ? item : item['workflow'] as Map;
    final stage = widget.picker ? null : item['stage'] as Map;
    final target = stage?['register'] as Map?;
    final selectable = widget.picker
        ? workflow['selectable'] == true
        : canManage &&
            workflow['selectable'] == true &&
            stage?['selectable'] == true;
    return _card(
        '${workflow['title']}',
        stage?['direction'] == 'Outgoing'
            ? Icons.send_outlined
            : stage == null
                ? Icons.alt_route_outlined
                : Icons.mark_email_read_outlined,
        AsoudColors.primary,
        [
          Text('${workflow['module']} • نسخه ${workflow['version']}'),
          if (widget.picker) ...[
            Text('${workflow['target']}'),
            Text(
                '${_status(workflow['status'])} • ${workflow['readiness'] == 'Ready' ? 'آماده' : 'آمادگی عملیاتی تأیید نشده'}'),
            if (!selectable) Text('${workflow['reason']}'),
          ] else ...[
            Text('مرحله مرتبط: ${stage?['title']}'),
            Text(target == null
                ? (stage?['policy'] == 'Fixed'
                    ? 'دفتر ثابت در دسترس نیست'
                    : _policies['DuringAction']!)
                : 'دفتر ثبت مقصد: ${target['title']}${target['active'] == true ? '' : ' (غیرفعال)'}'),
            const Text('تنظیم غیرعملیاتی'),
          ],
        ],
        onTap: selectable
            ? () => _edit('${workflow['id']}', stage: stage?['id'] as String?)
            : null);
  }
}

String _status(Object? status) => switch (status) {
      'Active' => 'فعال / منتشرشده',
      'Archived' => 'بایگانی‌شده',
      _ => 'غیرفعال',
    };

class _LinkForm extends StatefulWidget {
  const _LinkForm({required this.scope, required this.definition, this.stage});
  final SecretariatWorkflowsPage scope;
  final String definition;
  final String? stage;

  @override
  State<_LinkForm> createState() => _LinkFormState();
}

class _LinkFormState extends State<_LinkForm> {
  SecretariatWorkflowsPage get scope => widget.scope;
  Map? _data;
  String? _stage, _direction, _register;
  String _policy = 'Fixed';
  String? _failure;
  String _key = _requestKey();
  bool _blocked = false,
      _saving = false,
      _loading = true,
      _dirty = false,
      _stale = false;
  bool _allowPop = false;
  int _generation = 0;

  List<Map> get _stages => (_data?['stages'] as List? ?? []).cast<Map>();
  List<Map> get _registers => (_data?['registers'] as List? ?? []).cast<Map>();
  Map? get _selected => _stages.where((e) => e['id'] == _stage).firstOrNull;
  Map? get _target => _registers.where((e) => e['id'] == _register).firstOrNull;
  bool get _editable =>
      !_blocked && !_stale && _data?['workflow']['selectable'] == true;
  final _peopleQuery = TextEditingController();
  final Map<String, Map> _nominated = {};
  List<Map> _people = [];
  int? _nextPeople;
  int _peopleEpoch = 0;
  String? _peopleError;
  bool _recovery = false, _personLoading = false, _editedRecovery = false;

  SecretariatRecoveryDesignRepository? get _recoveryRepo {
    final repository = scope.repository;
    return repository is SecretariatRecoveryDesignRepository
        ? repository as SecretariatRecoveryDesignRepository
        : null;
  }

  bool get _canNominate =>
      _data?['can_nominate_recovery'] == true &&
      _recoveryRepo != null &&
      _selected?['selectable'] == true;

  bool get _recoveryChanged {
    if (!_editedRecovery) return false;
    final initial = _selected?['recovery_policy'] as Map?;
    return _selected?['recovery_policy_invalid'] == true ||
        _recovery != (initial?['enabled'] == true) ||
        !setEquals(
            _nominated.keys.toSet(),
            (initial?['manager_employees'] as List? ?? [])
                .whereType<String>()
                .toSet());
  }

  bool get _canSave =>
      _editable &&
      _dirty &&
      !_loading &&
      !_saving &&
      _selected?['selectable'] == true &&
      (_selected?['direction'] != _direction ||
          _selected?['policy'] != _policy ||
          _selected?['register_id'] != _register ||
          _recoveryChanged) &&
      (!_recoveryChanged ||
          (_canNominate &&
              (!_recovery ||
                  (_nominated.isNotEmpty &&
                      _nominated.values
                          .every((person) => person['valid'] != false))))) &&
      _direction != null &&
      (_policy == 'DuringAction' ||
          (_target?['active'] == true && _target?['direction'] == _direction));

  @override
  void initState() {
    super.initState();
    scope.currentOffice?.addListener(_officeListener);
    _blocked = !scope.current;
    if (!_blocked) unawaited(_load());
  }

  @override
  void dispose() {
    scope.currentOffice?.removeListener(_officeListener);
    _peopleQuery.dispose();
    super.dispose();
  }

  void _officeListener() {
    if (scope.current) return;
    setState(() {
      _generation++;
      _peopleEpoch++;
      _blocked = true;
      _data = null;
      _people = [];
      _nominated.clear();
    });
  }

  Future<void> _load() async {
    if (_blocked) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final data = await scope.repository
          .workflowContext(scope.company, scope.secretariat, widget.definition);
      if (!mounted || generation != _generation || !scope.current) return;
      setState(() {
        _data = data;
        if (!_dirty) {
          _stage = widget.stage;
          _fillStage();
        }
        _loading = false;
        _stale = false;
        _key = _requestKey();
      });
    } on Object catch (e) {
      if (!mounted || generation != _generation || !scope.current) return;
      setState(() {
        if (_isOfficeChange(e)) {
          _blocked = true;
          _data = null;
        }
        _failure = _error(e);
        _loading = false;
      });
    }
  }

  void _fillStage() {
    _direction = _selected?['direction'] as String?;
    _policy = _selected?['policy'] as String? ?? 'Fixed';
    _register = _selected?['register_id'] as String?;
    final initial = _selected?['recovery_policy'] as Map?;
    _recovery = initial?['enabled'] == true;
    _editedRecovery = false;
    _nominated.clear();
    final named = {
      for (final row
          in (_selected?['recovery_people'] as List? ?? []).whereType<Map>())
        row['id']: row
    };
    for (final id
        in (initial?['manager_employees'] as List? ?? []).whereType<String>()) {
      _nominated[id] = named[id] ??
          {'id': id, 'title': 'پرسنل در دسترس نیست', 'valid': false};
    }
    _peopleEpoch++;
    _peopleQuery.clear();
    _people = [];
    _nextPeople = null;
    _peopleError = null;
    _personLoading = false;
  }

  Future<void> _loadPeople({bool more = false}) async {
    final repo = _recoveryRepo;
    final stage = _stage;
    if (repo == null ||
        stage == null ||
        !_canNominate ||
        !_editable ||
        (more && _nextPeople == null)) {
      return;
    }
    final epoch = ++_peopleEpoch;
    final start = more ? _nextPeople! : 0;
    setState(() {
      _personLoading = true;
      _peopleError = null;
      if (!more) _people = [];
    });
    try {
      final data = await repo.recoveryPeople(scope.company, scope.secretariat,
          widget.definition, stage, _peopleQuery.text.trim(), start);
      if (!mounted ||
          epoch != _peopleEpoch ||
          !scope.current ||
          data['company'] != scope.company) {
        return;
      }
      setState(() {
        _people = [
          ..._people,
          ...(data['items'] as List? ?? []).whereType<Map>()
        ];
        _nextPeople = data['next_start'] as int?;
      });
    } on Object catch (error) {
      if (mounted && epoch == _peopleEpoch && scope.current) {
        setState(() {
          if (_isOfficeChange(error)) {
            _blocked = true;
            _data = null;
            _people = [];
            _nominated.clear();
          }
          _peopleError = _error(error);
        });
      }
    } finally {
      if (mounted && epoch == _peopleEpoch) {
        setState(() => _personLoading = false);
      }
    }
  }

  Widget _recoveryCard() =>
      _card('تعیین تکلیف وظایف', Icons.people_outline, AsoudColors.purple, [
        const Text('مدیریت وظایف فاقد مجری واجد شرایط'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('امکان تعیین تکلیف مدیریتی'),
          value: _recovery,
          onChanged: !_editable || _saving
              ? null
              : (value) {
                  _change(() {
                    _recovery = value;
                    _editedRecovery = true;
                    if (!value) {
                      _nominated.clear();
                      _peopleEpoch++;
                      _personLoading = false;
                    }
                  });
                  if (value) unawaited(_loadPeople());
                },
        ),
        if (_selected?['recovery_policy_invalid'] == true)
          const Text('سیاست قبلی معتبر نیست؛ انتخاب‌ها را بازبینی کنید.'),
        if (_recovery) ...[
          Text(
              'مسئولان مجاز تعیین تکلیف * · ${toPersianDigits(_nominated.length)}'),
          for (final row in _nominated.values)
            ListTile(
              dense: true,
              title: Text('${row['title']}'),
              subtitle: Text(row['valid'] == false
                  ? 'حساب معتبر در دسترس نیست'
                  : row['has_permission'] == true
                      ? 'دارای مجوز تخصصی'
                      : 'فعلاً فاقد مجوز تخصصی'),
              trailing: IconButton(
                tooltip: 'حذف مسئول',
                onPressed: !_editable || _saving
                    ? null
                    : () => _change(() {
                          _nominated.remove(row['id']);
                          _editedRecovery = true;
                        }),
                icon: const Icon(Icons.close),
              ),
            ),
          AppTextField(
              controller: _peopleQuery,
              label: 'جست‌وجوی پرسنل',
              hint: 'نام، کد پرسنلی، سمت یا واحد',
              maxLength: 120),
          OutlinedButton(
              onPressed: _personLoading || _saving ? null : () => _loadPeople(),
              child: const Text('جست‌وجو')),
          if (_personLoading) const LinearProgressIndicator(),
          if (_peopleError != null) Text(_peopleError!),
          for (final row in _people)
            CheckboxListTile(
              dense: true,
              title: Text('${row['title']}'),
              subtitle: Text([row['code'], row['designation'], row['unit']]
                  .whereType<String>()
                  .where((label) => label.isNotEmpty)
                  .join(' · ')),
              value: _nominated.containsKey(row['id']),
              onChanged: !_editable || _saving
                  ? null
                  : (checked) => _change(() {
                        _editedRecovery = true;
                        final id = row['id'] as String;
                        if (checked == true && _nominated.length < 30) {
                          _nominated[id] = row;
                        } else if (checked == false) {
                          _nominated.remove(id);
                        }
                      }),
            ),
          if (_nextPeople != null)
            TextButton(
                onPressed: _personLoading || _saving
                    ? null
                    : () => _loadPeople(more: true),
                child: const Text('نتایج بیشتر')),
        ],
        const Text(
            'معرفی مسئول تعیین تکلیف به‌تنهایی مجوز اجرایی ایجاد نمی‌کند. داشتن مجوز تخصصی، دفتر جاری معتبر و دسترسی به همان رکورد الزامی است.'),
      ]);

  void _change(VoidCallback edit) => setState(() {
        edit();
        _dirty = true;
        _key = _requestKey();
        _failure = null;
      });

  Future<bool> _confirm(String title, String message, String action) async =>
      await showDialog<bool>(
          context: context,
          builder: (context) =>
              AlertDialog(title: Text(title), content: Text(message), actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('ادامه ویرایش')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(action)),
              ])) ??
      false;

  Future<void> _cancel() async {
    if (_saving && !_blocked) return;
    if (_dirty &&
        !_blocked &&
        !await _confirm('انصراف از تغییرات؟',
            'تغییرات ذخیره‌نشده از بین خواهند رفت.', 'انصراف')) {
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _save() async {
    if (!_canSave ||
        !await _confirm(
            'تأیید ارتباط گردش کار',
            'این تنظیم برای آماده‌سازی ذخیره می‌شود. هیچ وظیفه یا شمارهٔ رسمی ایجاد نمی‌شود.',
            'تأیید')) {
      return;
    }
    if (!mounted || !_canSave || !scope.current) return;
    setState(() {
      _saving = true;
      _failure = null;
    });
    try {
      if (_recoveryChanged) {
        await _recoveryRepo!.saveWorkflowLinkWithRecovery(
            scope.company,
            scope.secretariat,
            widget.definition,
            _stage!,
            '${_selected!['revision']}',
            _direction!,
            _policy,
            _register,
            _key, {
          'schema_version': 1,
          'enabled': _recovery,
          'manager_employees': _nominated.keys.toList()..sort()
        });
      } else {
        await scope.repository.saveWorkflowLink(
            scope.company,
            scope.secretariat,
            widget.definition,
            _stage!,
            '${_selected!['revision']}',
            _direction!,
            _policy,
            _register,
            _key);
      }
      if (mounted && !_blocked && scope.current) Navigator.pop(context, true);
    } on Object catch (e) {
      if (!mounted || _blocked || !scope.current) return;
      setState(() {
        if (_isOfficeChange(e)) {
          _blocked = true;
          _data = null;
        }
        _saving = false;
        _stale = e is ApiException &&
            (e.code == 'SECRETARIAT_WORKFLOW_CONFLICT' ||
                e.kind == ApiFailureKind.conflict);
        _failure = _error(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final workflow = _data?['workflow'] as Map?;
    final secretariat = _data?['secretariat'] as Map?;
    final title =
        widget.stage == null ? 'تنظیم ارتباط مرحله' : 'ویرایش ارتباط مرحله';
    final target = _target;
    return PopScope<bool>(
        canPop: _allowPop || ((!_dirty || _blocked) && !_saving),
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop || _saving) return;
          if (!_dirty ||
              _blocked ||
              await _confirm('انصراف از تغییرات؟',
                  'تغییرات ذخیره‌نشده از بین خواهند رفت.', 'انصراف')) {
            if (!mounted) return;
            setState(() => _allowPop = true);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) Navigator.pop(context);
            });
          }
        },
        child: _screen(
          title,
          scope.title,
          _blocked
              ? const Center(child: Text(_officeChanged))
              : ListView(padding: const EdgeInsets.all(14), children: [
                  if (_loading) const LinearProgressIndicator(),
                  if (_failure != null) ...[
                    Text(_failure!, style: const TextStyle(color: Colors.red)),
                    if (_stale || _data == null)
                      TextButton(
                          onPressed: _loading ? null : _load,
                          child: const Text('دریافت و بازبینی نسخهٔ جدید'))
                  ],
                  if (workflow != null) ...[
                    _card('اطلاعات فرآیند', Icons.alt_route,
                        AsoudColors.primary, [
                      Text('${workflow['title']}'),
                      Text(
                          '${workflow['module']} • نسخه ${workflow['version']}'),
                      Text('دبیرخانه مقصد: ${secretariat?['title']}'),
                      const Text('نسخه غیرعملیاتی'),
                      if (secretariat?['active'] != true)
                        const Text(
                            'دبیرخانه غیرفعال است. این تنظیمات صرفاً برای آماده‌سازی فرآیند هستند.'),
                      if (workflow['selectable'] != true)
                        Text('${workflow['reason']}'),
                    ]),
                    _card('مرحله گردش کار', Icons.account_tree_outlined,
                        const Color(0xff8054ca), [
                      if (widget.stage != null)
                        Text(_selected?['title'] as String? ??
                            'مرحله در دسترس نیست')
                      else
                        _dropdown(
                            'انتخاب مرحله موجود *',
                            _stage,
                            {
                              for (final e in _stages)
                                if (e['selectable'] == true)
                                  '${e['id']}': '${e['title']}',
                              if (_stage != null &&
                                  _selected?['selectable'] != true)
                                _stage!: 'مرحله دیگر قابل انتخاب نیست',
                            },
                            !_editable || _saving
                                ? null
                                : (v) => _change(() {
                                      _stage = v;
                                      _fillStage();
                                    })),
                      if (_stages.any((e) => e['occupied'] == true))
                        const Text(
                            'مرحله‌های متصل به دبیرخانهٔ دیگر قابل جایگزینی نیستند.'),
                      for (final e in _stages)
                        if (e['destination_title'] != null)
                          Text('${e['title']} ← ${e['destination_title']}'),
                      if (!_stages.any((e) => e['selectable'] == true))
                        const Text('مرحلهٔ سازگار برای تنظیم یافت نشد.'),
                      _dropdown(
                          'جهت ثبت رسمی *',
                          _direction,
                          {'Incoming': 'دفتر وارده', 'Outgoing': 'دفتر صادره'},
                          !_editable || _saving
                              ? null
                              : (v) => _change(() {
                                    _direction = v;
                                    if (_target?['direction'] != v) {
                                      _register = null;
                                    }
                                  })),
                      const Text(
                          'سازگاری جهت ثبت با منبع، پیش از فعال‌سازی عملیاتی باید بررسی شود.'),
                    ]),
                    _card('دفتر ثبت مقصد', Icons.menu_book_outlined,
                        AsoudColors.warning, [
                      _dropdown(
                          'روش انتخاب دفتر *',
                          _policy,
                          _policies,
                          !_editable || _saving
                              ? null
                              : (v) => _change(() {
                                    _policy = v!;
                                    if (_policy != 'Fixed') _register = null;
                                  })),
                      if (_policy == 'Fixed') ...[
                        _dropdown(
                            'انتخاب دفتر ثبت *',
                            _register,
                            {
                              for (final e in _registers)
                                if (e['active'] == true &&
                                    e['direction'] == _direction)
                                  '${e['id']}': '${e['title']} — ${e['code']}',
                              if (_register != null &&
                                  (target?['active'] != true ||
                                      target?['direction'] != _direction))
                                _register!:
                                    '${target?['title'] ?? 'دفتر قبلی'} (در دسترس نیست)',
                            },
                            !_editable || _saving
                                ? null
                                : (v) => _change(() => _register = v)),
                        if (target != null && target['active'] != true)
                          const Text(
                              'دفتر مقصد غیرفعال است؛ مقصد را بازبینی کنید.'),
                        if (target?['active'] == true &&
                            target?['numbering_ready'] != true)
                          const Text(
                              'دفتر ثبت، تنظیمات معتبر دورهٔ جاری ندارد.'),
                        if (_direction != null &&
                            !_registers.any((e) =>
                                e['active'] == true &&
                                e['direction'] == _direction))
                          const Text('برای این جهت دفتر فعالی وجود ندارد.'),
                      ] else
                        const Text(
                            'فقط دفاتر معتبر و متناسب با جهت ثبت نمایش داده خواهند شد.'),
                    ]),
                    _card('مسئول انجام اقدام', Icons.groups_outlined,
                        const Color(0xff168c83), const [
                      Text('اعضای واجد شرایط دبیرخانه'),
                      Text(
                          'صلاحیت اعضا هنگام اقدام دوباره بررسی می‌شود. اجرای عملیاتی دبیرخانه هنوز فعال نیست.'),
                    ]),
                    if (_canNominate) _recoveryCard(),
                    _card('خلاصه ارتباط', Icons.link, AsoudColors.primary, [
                      for (final (index, label) in [
                        '${workflow['title']}',
                        '${_selected?['title'] ?? 'مرحله را انتخاب کنید'}',
                        '${secretariat?['title']}',
                        '${_policy == 'Fixed' ? (target?['title'] ?? 'دفتر ثبت را انتخاب کنید') : _policies[_policy]}',
                      ].indexed) ...[
                        if (index > 0)
                          const Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Icon(Icons.arrow_downward_rounded,
                                  size: 13, color: AsoudColors.muted)),
                        Text(label),
                      ],
                    ]),
                  ],
                ]),
          footer: _blocked || workflow == null
              ? null
              : Row(children: [
                  Expanded(
                      child: FilledButton(
                          onPressed: _canSave ? _save : null,
                          child: Text(
                              _saving ? 'در حال ذخیره…' : 'ذخیره تنظیمات'))),
                  const SizedBox(width: 8),
                  OutlinedButton(
                      onPressed: _saving ? null : _cancel,
                      child: const Text('انصراف')),
                ]),
        ));
  }
}

Widget _dropdown(String title, String? value, Map<String, String> choices,
        ValueChanged<String?>? change) =>
    Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: DropdownButtonFormField<String>(
            key: ValueKey((title, value, choices.keys.join('|'))),
            initialValue: choices.containsKey(value) ? value : null,
            isExpanded: true,
            decoration: InputDecoration(
                labelText: title, border: const OutlineInputBorder()),
            items: [
              for (final e in choices.entries)
                DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value,
                        maxLines: 2, overflow: TextOverflow.ellipsis))
            ],
            onChanged: change));

Widget _screen(String title, String subtitle, Widget body, {Widget? footer}) =>
    Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            backgroundColor: AsoudColors.background,
            appBar: AsoudHeader(
                title: title,
                subtitle: subtitle,
                action: const AsoudIconBox(
                    icon: Icons.alt_route, color: AsoudColors.primary)),
            body: SafeArea(top: false, child: body),
            bottomNavigationBar: footer == null
                ? null
                : SafeArea(
                    top: false,
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                        child: footer))));

Widget _card(String title, IconData icon, Color color, List<Widget> children,
        {VoidCallback? onTap}) =>
    Card(
        color: AsoudColors.surface,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 9),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AsoudColors.border)),
        child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        AsoudIconBox(icon: icon, color: color),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800))),
                        if (onTap != null)
                          const Icon(Icons.chevron_left_rounded),
                      ]),
                      for (final child in children)
                        Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: child),
                    ]))));
