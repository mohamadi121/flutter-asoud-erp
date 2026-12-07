part of 'organization_page.dart';

String _normalizedOrgCode(String value) {
  const digits = '۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩';
  return value.split('').map((char) {
    final index = digits.indexOf(char);
    return index < 0 ? char : '${index % 10}';
  }).join();
}

List<OrgPosition> _sortedPositions(Iterable<OrgPosition> rows) => rows.toList()
  ..sort((a, b) {
    final left = _normalizedOrgCode(a.code);
    final right = _normalizedOrgCode(b.code);
    final leftNumber = BigInt.tryParse(left);
    final rightNumber = BigInt.tryParse(right);
    final order = leftNumber != null && rightNumber != null
        ? leftNumber.compareTo(rightNumber)
        : left.compareTo(right);
    return order == 0 ? a.code.compareTo(b.code) : order;
  });

class _OrgViewSwitch extends StatelessWidget {
  const _OrgViewSwitch({required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => AsoudSegmentedControl<int>(
        value: value,
        options: const [
          AsoudSegmentedOption(value: 0, icon: Icons.account_tree_outlined,
              label: 'نمای درختی'),
          AsoudSegmentedOption(value: 1, icon: Icons.view_list_outlined,
              label: 'نمای مرحله‌ای'),
        ],
        onChanged: onChanged,
      );
}

class _OrganizationChart extends StatefulWidget {
  const _OrganizationChart({this.canManage = true, this.management = false});

  /// Read-only managers keep browsing positions without edit actions.
  final bool canManage;
  final bool management;

  @override
  State<_OrganizationChart> createState() => _OrganizationChartState();
}

class _OrganizationChartState extends State<_OrganizationChart> {
  int _view = 0;
  String _query = '';
  final List<String> _path = [];

  void _back() => setState(() {
        _path.removeLast();
        _query = '';
      });

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _view != 1 || _path.isEmpty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _view == 1 && _path.isNotEmpty) _back();
        },
        child: Scaffold(
          appBar: const AsoudHeader(
              title: 'جایگاه‌های سازمانی',
              subtitle: 'ساختار بالادست، زیرمجموعه‌ها و انتصاب پرسنل'),
          body:
              SafeArea(child: BlocBuilder<OrganizationCubit, OrganizationState>(
            builder: (context, state) {
              final rows = state.snapshot.rows;
              final parents = rows
                  .where((row) => _path.isNotEmpty && row.code == _path.last);
              final parent = parents.isEmpty ? null : parents.first;
              final children = _sortedPositions(rows.where((row) =>
                  row.parent == (parent?.code ?? '') &&
                  (row.displayTitle.contains(_query) ||
                      row.code.contains(_query) ||
                      row.displayDepartment.contains(_query))));
              return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 30),
                  children: [
                    const _OrganizationStatus(),
                    if (widget.management) ...[
                      _OrgTabHeading(
                        title: 'جایگاه‌های سازمانی',
                        action: 'جایگاه جدید',
                        canManage: widget.canManage,
                        onCreate: state.busy ? null : () => _openOrganizationPage<bool>(
                          context, const _OrganizationCreateForm(position: true)),
                      ),
                      const SizedBox(height: 12),
                    ],
                    _OrgViewSwitch(
                      value: _view,
                      onChanged: (value) => setState(() {
                        _view = value;
                        _query = '';
                      }),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: ValueKey('org-search-$_view-${_path.join('/')}'),
                      onChanged: (value) =>
                          setState(() => _query = value.trim()),
                      decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search_rounded),
                          hintText: 'جست‌وجوی کد یا عنوان جایگاه'),
                    ),
                    const SizedBox(height: 14),
                    if (_view == 1) ...[
                      Row(children: [
                        if (_path.isNotEmpty)
                          IconButton(
                              onPressed: _back,
                              tooltip: 'بازگشت به سطح قبل',
                              icon: const Icon(Icons.arrow_forward_rounded)),
                        Expanded(
                            child: Text(
                                parent == null
                                    ? 'جایگاه‌های اصلی'
                                    : 'زیرمجموعه‌های ${parent.displayTitle}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800))),
                        if (widget.management && parent != null)
                          IconButton(
                            tooltip: 'جزئیات جایگاه',
                            icon: const Icon(Icons.info_outline),
                            onPressed: () => _orgSheet<void>(context,
                              _PositionDetails(code: parent.code, canManage: widget.canManage)),
                          ),
                      ]),
                      if (parent != null && widget.canManage)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: FilledButton.icon(
                            onPressed: state.busy
                                ? null
                                : () => _openOrganizationPage<bool>(
                                    context,
                                    _OrganizationCreateForm(
                                        position: true, parent: parent)),
                            icon: const Icon(Icons.add),
                            label: const Text('افزودن زیرمجموعه'),
                          ),
                        ),
                      if (children.isEmpty)
                        _OrgEmpty(
                            query: _query,
                            onClear: () => setState(() => _query = '')),
                      for (final row in children)
                        Card(
                            child: ListTile(
                          contentPadding: const EdgeInsetsDirectional.only(
                              start: 12, end: 2),
                          leading: const Icon(Icons.folder_outlined,
                              color: AsoudColors.primary),
                          title: Text(row.displayTitle,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text([
                            if (row.displayDepartment.isNotEmpty) row.displayDepartment,
                            row.activeEmployees.isEmpty
                                ? 'جایگاه خالی'
                                : 'پرسنل: ${row.activeEmployees.length}'
                          ].join(' · ')),
                          trailing: SizedBox(
                              width: 104,
                              child: Row(children: [
                                Expanded(
                                    child: Text(row.code,
                                        textDirection: TextDirection.ltr,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700))),
                                if (widget.canManage)
                                  _OrganizationMenu(position: row),
                              ])),
                          onTap: () {
                            if (widget.management && !rows.any((p) => p.parent == row.code)) {
                              _orgSheet<void>(context,
                                _PositionDetails(code: row.code, canManage: widget.canManage));
                              return;
                            }
                            setState(() {
                              _path.add(row.code);
                              _query = '';
                            });
                          },
                        )),
                    ] else
                      _OrganizationTree(
                          rows: rows,
                          query: _query,
                          cardStyle: widget.management,
                          canManage: widget.canManage,
                          onClearSearch: () => setState(() => _query = '')),
                  ]);
            },
          )),
        ),
      );
}

class _OrgEmpty extends StatelessWidget {
  const _OrgEmpty({this.query = '', this.onClear});
  final String query;
  final VoidCallback? onClear;
  @override
  Widget build(BuildContext context) => query.trim().isNotEmpty
      ? EmptyState(
          icon: Icons.search_off_rounded,
          title: 'نتیجه‌ای پیدا نشد',
          description: 'برای «$query» جایگاهی مطابقت نداشت.',
          primaryActionLabel: 'پاک‌کردن جستجو',
          onPrimaryAction: onClear,
        )
      : const EmptyState(
          icon: Icons.account_tree_outlined,
          title: 'جایگاهی برای نمایش وجود ندارد',
          description:
              'برای جایگاه اصلی از صفحه مدیریت و برای زیرمجموعه از منوی جایگاه استفاده کنید.',
        );
}

class _OrganizationTree extends StatefulWidget {
  const _OrganizationTree(
      {required this.rows,
      this.query = '',
      this.cardStyle = false,
      this.canManage = true,
      this.onClearSearch});
  final List<OrgPosition> rows;
  final String query;
  final bool cardStyle;
  final bool canManage;
  final VoidCallback? onClearSearch;
  @override
  State<_OrganizationTree> createState() => _OrganizationTreeState();
}

class _OrganizationTreeState extends State<_OrganizationTree> {
  final Set<String> _expanded = {};
  final Set<String> _collapsed = {};

  @override
  Widget build(BuildContext context) {
    final byCode = {for (final row in widget.rows) row.code: row};
    final children = <String, List<OrgPosition>>{};
    for (final row in widget.rows) {
      children.putIfAbsent(row.parent, () => []).add(row);
    }
    final matches = <String>{};
    for (final row in widget.rows) {
      if (row.displayTitle.contains(widget.query) ||
          row.code.contains(widget.query) ||
          row.displayDepartment.contains(widget.query)) {
        var cursor = row;
        final seen = <String>{};
        while (seen.add(cursor.code)) {
          matches.add(cursor.code);
          final parent = byCode[cursor.parent];
          if (parent == null) break;
          cursor = parent;
        }
      }
    }
    final widgets = <Widget>[];
    final visited = <String>{};
    void addRows(Iterable<OrgPosition> items, int depth) {
      for (final row in _sortedPositions(items)) {
        if (!visited.add(row.code) || !matches.contains(row.code)) continue;
        final descendants = children[row.code] ?? const <OrgPosition>[];
        final open = widget.query.isNotEmpty ||
            (widget.cardStyle
                ? !_collapsed.contains(row.code)
                : _expanded.contains(row.code));
        if (widget.cardStyle) {
          final color =
              _orgAccents[widget.rows.indexOf(row) % _orgAccents.length];
          widgets.add(Padding(
              key: ValueKey('org-tree-${row.code}'),
              padding: EdgeInsetsDirectional.only(
                  start: depth.clamp(0, 4) * 8.0, bottom: 12),
              child: Container(
                  decoration: _orgWhiteCard(),
                  child: InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: () => _orgSheet<void>(
                          context,
                          _PositionDetails(
                              code: row.code, canManage: widget.canManage)),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 18),
                          child: Row(children: [
                            AsoudIconBox(
                                icon: Icons.work_outline,
                                color: color,
                                size: 46),
                            const SizedBox(width: 12),
                            Expanded(
                                child: InkWell(
                                    onTap: () => _orgSheet<void>(
                                        context,
                                        _PositionDetails(
                                            code: row.code,
                                            canManage: widget.canManage)),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(row.displayTitle,
                                              style: const TextStyle(
                                                  fontSize: 16,
                                                  color: _orgInk)),
                                          if (row.displayDepartment.isNotEmpty) ...[
                                            const SizedBox(height: 8),
                                            Text(row.displayDepartment,
                                                style: const TextStyle(
                                                    fontSize: 12,
                                                    color: Color(0xff777d87))),
                                          ],
                                          const SizedBox(height: 6),
                                          Text(row.code,
                                              textDirection: TextDirection.ltr,
                                              style: const TextStyle(
                                                  fontSize: 11,
                                                  color: Color(0xff777d87))),
                                        ]))),
                            if (descendants.isNotEmpty)
                              IconButton(
                                  tooltip: open
                                      ? 'بستن زیرمجموعه‌ها'
                                      : 'نمایش زیرمجموعه‌ها',
                                  onPressed: () => setState(() {
                                        if (!_collapsed.add(row.code)) {
                                          _collapsed.remove(row.code);
                                        }
                                      }),
                                  icon: Icon(
                                      open
                                          ? Icons.expand_more
                                          : Icons.chevron_left,
                                      size: 20)),
                            if (widget.canManage)
                              _OrganizationMenu(
                                  position: row, compactStyle: true),
                          ]))))));
          if (open) addRows(descendants, depth + 1);
          continue;
        }
        widgets.add(Padding(
          key: ValueKey('org-tree-${row.code}'),
          padding: EdgeInsetsDirectional.only(
              start: (8 + depth.clamp(0, 5) * 10).toDouble(), end: 2),
          child: InkWell(
            onTap: descendants.isEmpty
                ? null
                : () => setState(() {
                      if (!_expanded.add(row.code)) _expanded.remove(row.code);
                    }),
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  Icon(
                      descendants.isEmpty
                          ? Icons.badge_outlined
                          : open
                              ? Icons.folder_open_outlined
                              : Icons.folder,
                      color: depth == 0
                          ? AsoudColors.primary
                          : AsoudColors.success,
                      size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(row.displayTitle,
                            style: TextStyle(
                                fontWeight: depth == 0
                                    ? FontWeight.w800
                                    : FontWeight.w500)),
                      ])),
                  if (descendants.isNotEmpty)
                    Icon(open ? Icons.expand_more : Icons.chevron_left,
                        size: 18, color: AsoudColors.muted),
                  const SizedBox(width: 6),
                  SizedBox(
                      width: 58,
                      child: Text(row.code,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700))),
                  if (widget.canManage)
                    _OrganizationMenu(position: row),
                ])),
          ),
        ));
        if (open) addRows(descendants, depth + 1);
      }
    }

    addRows(
        widget.rows.where(
            (row) => row.parent.isEmpty || !byCode.containsKey(row.parent)),
        0);
    if (widgets.isEmpty) {
      return _OrgEmpty(query: widget.query, onClear: widget.onClearSearch);
    }
    if (widget.cardStyle) return Column(children: widgets);
    return Card(
      elevation: 0,
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AsoudColors.border)),
      child: Column(children: widgets),
    );
  }
}

class _OrganizationMenu extends StatelessWidget {
  const _OrganizationMenu({required this.position, this.compactStyle = false});
  final bool compactStyle;
  final OrgPosition position;
  @override
  Widget build(BuildContext context) =>
      BlocBuilder<OrganizationCubit, OrganizationState>(
        builder: (context, state) => SizedBox(
          width: 36,
          child: PopupMenuButton<String>(
            tooltip: 'عملیات جایگاه',
            padding: EdgeInsets.zero,
            enabled: !state.busy,
            icon: Icon(compactStyle ? Icons.edit_outlined : Icons.more_vert,
                color: compactStyle ? const Color(0xff929da6) : null, size: 21),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'add', child: Text('افزودن زیرمجموعه')),
              PopupMenuItem(value: 'edit', child: Text('ویرایش جایگاه')),
              PopupMenuItem(value: 'move', child: Text('انتقال جایگاه')),
              PopupMenuItem(value: 'delete', child: Text('حذف جایگاه')),
            ],
            onSelected: (action) async {
              if (action == 'move') {
                await _move(context);
                return;
              }
              if (action == 'add') {
                await _openOrganizationPage<bool>(context,
                    _OrganizationCreateForm(position: true, parent: position));
                return;
              }
              if (action == 'edit') {
                await _orgSheet<bool>(
                    context, _OrganizationPositionForm(item: position));
                return;
              }
              final cubit = context.read<OrganizationCubit>();
              if (cubit.state.snapshot.rows
                      .any((row) => row.parent == position.code) ||
                  position.activeEmployees.isNotEmpty ||
                  position.history.isNotEmpty) {
                _orgMessage(context,
                    'ابتدا زیرمجموعه‌ها و انتصاب پرسنل را تغییر دهید.');
                return;
              }
              final yes = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                        title: const Text('حذف جایگاه'),
                        content: Text('جایگاه «${position.displayTitle}» حذف شود؟'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(c, false),
                              child: const Text('انصراف')),
                          FilledButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('حذف')),
                        ],
                      ));
              if (yes == true && context.mounted && !cubit.state.busy) {
                final rows = cubit.state.snapshot.rows;
                if (rows.any((row) =>
                    row.parent == position.code ||
                    (row.code == position.code &&
                        (row.activeEmployees.isNotEmpty ||
                            row.history.isNotEmpty)))) {
                  return;
                }
                await cubit.save(
                    rows.where((row) => row.code != position.code).toList());
              }
            },
          ),
        ),
      );

  Future<void> _move(BuildContext context) async {
    final cubit = context.read<OrganizationCubit>();
    final rows = cubit.state.snapshot.rows;
    final blocked = <String>{position.code};
    var changed = true;
    while (changed) {
      changed = false;
      for (final row in rows) {
        if (blocked.contains(row.parent) && blocked.add(row.code)) {
          changed = true;
        }
      }
    }
    final parent = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
              title: Text('انتقال «${position.displayTitle}» و زیرمجموعه‌هایش'),
              children: [
                const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                        'بالادست جدید را انتخاب کنید. فقط مدیران در حالت خودکار با چارت هماهنگ می‌شوند.')),
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, ''),
                    child: const Text('جایگاه اصلی؛ بدون بالادست')),
                for (final row in _sortedPositions(
                    rows.where((row) => !blocked.contains(row.code))))
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, row.code),
                      child: Text('${row.code} — ${row.displayTitle}')),
              ],
            ));
    if (parent == null || !context.mounted || cubit.state.busy) return;
    final latest = cubit.state.snapshot.rows;
    final matches = latest.where((row) => row.code == position.code);
    if (matches.isEmpty) return;
    final current = matches.first;
    if (current.parent == parent) return;
    final candidate = latest
        .map((row) =>
            row.code != current.code ? row : row.copyWith(parent: parent))
        .toList();
    try {
      validateOrganization(candidate);
    } on FormatException catch (e) {
      _orgMessage(context, e.message);
      return;
    }
    await cubit.save(candidate);
  }
}
