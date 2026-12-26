part of 'personnel_page.dart';

const _catalogLabels = {
  'qualification': 'مقطع تحصیلی',
  'field_of_study': 'رشته تحصیلی',
  'institution': 'دانشگاه یا مرکز آموزشی',
  'insurance_type': 'نوع بیمه',
  'insurance_provider': 'بیمه‌گر',
};

class _DossierCatalog {
  _DossierCatalog(this.client, this.company, this.kind)
      : scope = _scope(client);
  final FrappeApiClient client;
  final String company, kind;
  final ({int session, int office})? scope;

  static ({int session, int office})? _scope(FrappeApiClient client) =>
      client is FrappeClient ? client.queueContext : null;

  bool get sameScope => scope == _scope(client);

  Future<Map<String, dynamic>> call(
      String method, Map<String, dynamic> data) async {
    if (!sameScope) throw FrappeClient.queueContextChanged;
    final response = await client.callMethod(
        'asoud_erp.api.v1.personnel_file.$method',
        data: {'company': company, 'kind': kind, ...data});
    if (!sameScope) throw FrappeClient.queueContextChanged;
    return AsoudApiResponse<Map<String, dynamic>>.fromFrappe(response, (value) {
      if (value is! Map) throw const ApiException.protocol();
      return Map<String, dynamic>.from(value);
    }).data;
  }
}

Future<Map<String, dynamic>?> _pickDossierOption(BuildContext context,
        FrappeApiClient client, String company, String kind,
        {bool clearable = false}) =>
    showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DossierCatalogSheet(
          catalog: _DossierCatalog(client, company, kind),
          clearable: clearable),
    );

class _DossierCatalogSheet extends StatefulWidget {
  const _DossierCatalogSheet(
      {required this.catalog, this.manage = false, this.clearable = false});
  final _DossierCatalog catalog;
  final bool manage, clearable;

  @override
  State<_DossierCatalogSheet> createState() => _DossierCatalogSheetState();
}

class _DossierCatalogSheetState extends State<_DossierCatalogSheet> {
  final search = TextEditingController();
  final rows = <Map<String, dynamic>>[];
  Map<String, dynamic> page = const {};
  bool loading = false;
  Object? failure;
  String query = '';
  bool get managingProviders => widget.manage && widget.catalog.kind == 'insurance_provider';

  @override
  void initState() {
    super.initState();
    _load().ignore();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> _load([int start = 0]) async {
    if (loading) return;
    if (start == 0) query = search.text.trim();
    setState(() {
      loading = true;
      failure = null;
    });
    try {
      final next = await widget.catalog.call('get_personnel_catalog', {
        'search': query, 'start': start,
        if (managingProviders) 'manage': true,
      });
      if (!mounted) return;
      setState(() {
        if (start == 0) rows.clear();
        rows.addAll((next['rows'] as List? ?? const [])
            .whereType<Map>()
            .map(Map<String, dynamic>.from));
        page = next;
      });
    } catch (error) {
      if (mounted) setState(() => failure = error);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? row]) async {
    if (!widget.catalog.sameScope) {
      setState(() {});
      return;
    }
    final saved = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => _DossierCatalogEditor(
            catalog: widget.catalog,
            row: row,
            providerStatus: page['scope_restricted'] is bool || row?['active'] is bool,
            presets: (page['presets'] as List? ?? const [])
                .whereType<String>()
                .toList()));
    if (!mounted || saved == null) return;
    if (widget.manage || saved['active'] == false) {
      await _load();
    } else {
      Navigator.pop(context, saved);
    }
  }

  Future<void> _updateScope({Map<String, dynamic>? row}) async {
    if (loading || !widget.catalog.sameScope) return;
    if (row == null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('فعال‌سازی محدودهٔ دفتر'),
          content: const Text('از این پس فقط بیمه‌گران فعالِ تأییدشده برای این دفتر قابل تخصیص‌اند.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('فعال‌سازی')),
          ],
        ),
      );
      if (!mounted || confirmed != true || loading || !widget.catalog.sameScope) return;
    }
    setState(() {
      loading = true;
      failure = null;
    });
    try {
      await widget.catalog.call('save_personnel_catalog', {
        'action': 'office_scope',
        if (row == null) 'restricted': true,
        if (row != null) ...{
          'name': row['id'],
          'allowed': row['allowed'] != true,
        },
      });
    } catch (error) {
      if (mounted) setState(() => failure = error);
    } finally {
      if (mounted) setState(() => loading = false);
    }
    if (mounted && failure == null) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.catalog.sameScope) {
      return const SafeArea(
          child: ErrorState(failure: FrappeClient.queueContextChanged));
    }
    return Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                16, 16, 16, 12 + MediaQuery.viewInsetsOf(context).bottom),
            child: SizedBox(
                height: MediaQuery.sizeOf(context).height * .62,
                child: Column(children: [
                  capSectionTitle(_catalogLabels[widget.catalog.kind]!),
                  if (managingProviders && page['scope_restricted'] is bool)
                    Text(page['scope_restricted'] == true
                        ? 'فقط بیمه‌گران تأییدشدهٔ دفتر قابل تخصیص‌اند.'
                        : 'دفتر از بیمه‌گران مشترک فعال استفاده می‌کند.'),
                  Row(children: [
                    Expanded(
                        child: TextField(
                            controller: search,
                            textInputAction: TextInputAction.search,
                            onSubmitted: (_) => _load(),
                            decoration:
                                const InputDecoration(labelText: 'جست‌وجو'))),
                    IconButton(
                        tooltip: 'جست‌وجو',
                        icon: const Icon(Icons.search),
                        onPressed: loading ? null : _load)
                  ]),
                  if (loading) const LinearProgressIndicator(),
                  Expanded(
                      child: failure != null
                          ? ErrorState(failure: failure!, onRetry: _load)
                          : rows.isEmpty
                              ? Center(
                                  child: Text(switch (page['state']) {
                                  'forbidden' =>
                                    'مجوز مشاهدهٔ این مرجع وجود ندارد.',
                                  'unavailable' =>
                                    'مرجع در این سایت پیکربندی نشده است.',
                                  _ => loading
                                      ? 'در حال دریافت اطلاعات'
                                      : widget.catalog.kind == 'insurance_provider' && query.isEmpty
                                          ? 'بیمه‌گر قابل انتخابی یافت نشد.'
                                          : 'گزینه‌ای یافت نشد.',
                                }))
                              : ListView.builder(
                                  itemCount: rows.length,
                                  itemBuilder: (_, i) {
                                    final row = rows[i];
                                    return ListTile(
                                        title: Text('${row['label'] ?? ''}'),
                                        subtitle: managingProviders && row['active'] is bool
                                            ? Text(row['active'] == true ? 'فعال' : 'غیرفعال')
                                            : null,
                                        onTap: widget.manage
                                            ? null
                                            : () {
                                                if (widget.catalog.sameScope) {
                                                  Navigator.pop(context, row);
                                                } else {
                                                  setState(() {});
                                                }
                                              },
                                        trailing: managingProviders
                                            ? Row(mainAxisSize: MainAxisSize.min, children: [
                                                if (page['can_manage_scope'] == true)
                                                  IconButton(
                                                    icon: Icon(row['allowed'] == true
                                                      ? Icons.check_box_outlined : Icons.check_box_outline_blank),
                                                    tooltip: row['allowed'] == true ? 'برداشتن تأیید دفتر' : 'تأیید برای دفتر',
                                                    onPressed: loading ? null : () => _updateScope(row: row),
                                                  ),
                                                if (row['can_edit'] == true ||
                                                    row['can_edit'] == null && page['can_write'] == true)
                                                  IconButton(
                                                    icon: const Icon(Icons.edit_outlined), tooltip: 'ویرایش گزینه',
                                                    onPressed: loading ? null : () => _edit(row),
                                                  ),
                                              ])
                                            : page['can_write'] == true && row['preset'] != true &&
                                                widget.catalog.kind != 'insurance_provider'
                                              ? IconButton(
                                                icon: const Icon(
                                                    Icons.edit_outlined),
                                                tooltip: 'ویرایش گزینه',
                                                onPressed: loading
                                                    ? null
                                                    : () => _edit(row))
                                            : null);
                                  })),
                  Wrap(spacing: 8, children: [
                    if (managingProviders && page['can_manage_scope'] == true && page['scope_restricted'] == false)
                      TextButton(
                        onPressed: loading ? null : _updateScope,
                        child: const Text('فعال‌سازی محدودهٔ دفتر'),
                      ),
                    if (widget.clearable)
                      TextButton(
                          onPressed: () =>
                              Navigator.pop(context, {'id': '', 'label': ''}),
                          child: const Text('پاک کردن انتخاب')),
                    if (page['next_start'] case final int next)
                      TextButton(
                          onPressed: loading ? null : () => _load(next),
                          child: const Text('نتایج بیشتر')),
                    if (page['can_create'] == true)
                      OutlinedButton.icon(
                          onPressed: loading ? null : _edit,
                          icon: const Icon(Icons.add),
                          label: const Text('افزودن گزینه')),
                  ]),
                ])),
          ),
        ));
  }
}

class _DossierCatalogEditor extends StatefulWidget {
  const _DossierCatalogEditor(
      {required this.catalog, required this.presets, this.row, this.providerStatus = false});
  final _DossierCatalog catalog;
  final Map<String, dynamic>? row;
  final List<String> presets;
  final bool providerStatus;

  @override
  State<_DossierCatalogEditor> createState() => _DossierCatalogEditorState();
}

class _DossierCatalogEditorState extends State<_DossierCatalogEditor> {
  late final label =
      TextEditingController(text: '${widget.row?['label'] ?? ''}');
  late final rank = TextEditingController(text: '${widget.row?['rank'] ?? ''}');
  late String level = '${widget.row?['native_level'] ?? 'Under Graduate'}';
  late bool active = widget.row?['active'] != false;
  String? error;
  bool saving = false;

  @override
  void dispose() {
    label.dispose();
    rank.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (saving || label.text.trim().isEmpty) return;
    final qualification = widget.catalog.kind == 'qualification';
    final value = int.tryParse(toLatinDigits(rank.text.trim()));
    if (qualification && (value == null || value < 0 || value > 999)) {
      setState(() => error = 'ترتیب مقطع را بین ۰ تا ۹۹۹ وارد کنید.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final saved = await widget.catalog.call('save_personnel_catalog', {
        'label': label.text.trim(),
        if (widget.row != null) 'name': widget.row!['id'],
        if (qualification) ...{'native_level': level, 'rank': value},
        if (widget.providerStatus) 'active': active,
      });
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
          scrollable: true,
          title: Text(_catalogLabels[widget.catalog.kind]!),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: label,
                enabled: !saving,
                decoration: const InputDecoration(labelText: 'عنوان فارسی')),
            if (widget.row == null && widget.presets.isNotEmpty)
              TextButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final picked = await showAppOptionSheet(context,
                              title: 'قالب آماده',
                              options: [
                                for (final item in widget.presets)
                                  AppOption(item, item)
                              ]);
                          if (mounted && picked != null) label.text = picked;
                        },
                  child: const Text('انتخاب از قالب آماده')),
            if (widget.catalog.kind == 'qualification') ...[
              DropdownButton<String>(
                  value: level,
                  items: [
                    for (final key in const [
                      'Under Graduate',
                      'Graduate',
                      'Post Graduate'
                    ])
                      DropdownMenuItem(
                          value: key, child: Text(_educationLevel(key)))
                  ],
                  onChanged: saving
                      ? null
                      : (value) {
                          if (value != null) setState(() => level = value);
                        }),
              TextField(
                  controller: rank,
                  enabled: !saving,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'ترتیب مقطع')),
            ],
            if (widget.providerStatus)
              SwitchListTile(
                title: const Text('فعال برای تخصیص'),
                contentPadding: EdgeInsets.zero,
                value: active,
                onChanged: saving ? null : (value) => setState(() => active = value),
              ),
            if (error != null) Text(error!),
          ]),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                child: const Text('انصراف')),
            FilledButton(
                onPressed: saving ? null : _save, child: const Text('ذخیره'))
          ]));
}

class PersonnelReferenceSettingsPage extends StatelessWidget {
  const PersonnelReferenceSettingsPage(
      {required this.company, required this.client, super.key});
  final String company;
  final FrappeApiClient client;

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: _personnelHeader(context, 'مراجع پرونده پرسنلی'),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          for (final entry in _catalogLabels.entries)
            ListTile(
                title: Text(entry.value),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => _DossierCatalogSheet(
                        catalog: _DossierCatalog(client, company, entry.key),
                        manage: true))),
        ]),
      ));
}
