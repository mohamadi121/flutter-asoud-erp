import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/network/frappe_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../data/access_management_repository.dart';
import 'office_users_page.dart';
import 'access_profile_excel.dart';

part 'access_catalog_editor.dart';
part 'secretariat_permission_groups.dart';

typedef AccessMap = Map<String, dynamic>;
List<AccessMap> accessRows(dynamic value) => (value as List? ?? [])
    .whereType<Map>()
    .map((r) => Map<String, dynamic>.from(r))
    .toList();
Map<String, List<String>> accessGrants(dynamic value) => (value as Map? ?? {})
    .map((k, v) => MapEntry('$k', (v as List).map((a) => '$a').toList()));

bool protectedProfile(AccessMap? profile) =>
    profile?['protected'] == true || profile?['site_admin'] == true;

bool readOnlyProfile(AccessMap? profile) =>
    protectedProfile(profile) || profile?['readonly'] == true;

List<String> inactiveModules(Object? values) =>
    values is List ? values.whereType<String>().toSet().toList() : const [];

class AccessProfilesPage extends StatefulWidget {
  const AccessProfilesPage({required this.company, this.repository, super.key});
  final String company;
  final AccessManagementRepository? repository;
  @override
  State<AccessProfilesPage> createState() => _AccessProfilesState();
}

class _AccessProfilesState extends State<AccessProfilesPage> {
  late final repo = widget.repository ??
      AccessManagementRepository(context.read<FrappeApiClient>());
  List<AccessMap> profiles = [], catalog = [], secretariatPermissions = [], examples = [];
  late String company = widget.company;
  List<AccessMap> allOffices = [], adminCatalog = [];
  String query = '', status = '';
  List<String> inactive = [];
  bool canEditActions = false;
  List<AccessMap> get visibleProfiles => profiles.where((p) =>
      '${p['title']} ${p['description'] ?? ''}'.toLowerCase().contains(query.toLowerCase()) &&
      (status.isEmpty || (p['enabled'] == true) == (status == 'active'))).toList();
  AccessMap? catalogLayout;
  int loadEpoch = 0;
  bool busy = true;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant AccessProfilesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company) {
      company = widget.company;
      allOffices = [];
      adminCatalog = [];
      profiles = [];
      catalog = [];
      secretariatPermissions = [];
      catalogLayout = null;
      load();
    }
  }

  Future<void> load() async {
    final epoch = ++loadEpoch;
    final originalCompany = company;
    if (company.trim().isEmpty) {
      setState(() { busy = false; error = 'مدیریت مالک سیستم مستقل از دفتر است. برای بررسی پروفایل‌ها، دفتر را انتخاب کنید.'; });
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final data =
          await repo.call('list_profiles', {'company': originalCompany}) as Map;
      if (mounted && epoch == loadEpoch) {
        setState(() {
          profiles = [
            ...accessRows([data['admin_profile']]).where(protectedProfile),
            ...accessRows(data['profiles']).where((p) => !protectedProfile(p)),
          ];
          canEditActions = data['can_edit_actions'] == true;
          inactive = inactiveModules(data['native_inactive']);
          examples = accessRows(data['examples']);
          catalog = accessRows(data['catalog']);
          adminCatalog = accessRows(data['admin_catalog']);
          allOffices = accessRows(data['all_offices']);
          secretariatPermissions = accessRows(data['secretariat_permissions']);
          catalogLayout = accessRows([data['catalog_layout']]).firstOrNull;
        });
      }
    } catch (e) {
      if (mounted && epoch == loadEpoch) {
        setState(() {
          error = failureMessage(e);
          if (failureIsForbidden(e) || (e is ApiException && e.isUnauthorized)) {
            profiles = []; catalog = []; adminCatalog = []; allOffices = [];
            secretariatPermissions = []; examples = []; catalogLayout = null;
          }
        });
      }
    } finally {
      if (mounted && epoch == loadEpoch) setState(() => busy = false);
    }
  }

  Future<void> edit([AccessMap? profile, AccessMap? example]) async {
    final originalCompany = company;
    final originalCatalog = protectedProfile(profile) ? accessRows(profile?['catalog'] ?? adminCatalog) : catalog;
    final originalActions = protectedProfile(profile) ? accessRows(profile?['secretariat_permissions']) : secretariatPermissions;
    final originalLayout = catalogLayout;
    final originalInactive = inactive;
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => AccessProfileEditor(
                company: originalCompany,
                repository: repo,
                catalog: originalCatalog,
                inactive: originalInactive,
                secretariatPermissions: originalActions,
                profile: profile,
                example: example,
                catalogLayout: originalLayout,
                onCatalogSaved: (layout) {
                  if (mounted && originalCompany == company) {
                    setState(() => catalogLayout = layout);
                  }
                })));
    if (saved == true && mounted && originalCompany == company) {
      await load();
      if (mounted && originalCompany == company) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('پروفایل ذخیره شد.')));
      }
    }
  }

  Future<void> chooseExample() async {
    final originalCompany = company;
    final choice = await showModalBottomSheet<AccessMap>(
      context: context, isScrollControlled: true, useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => ListView(shrinkWrap: true, children: [
        for (final example in examples.where((row) => !readOnlyProfile(row)))
          ListTile(
            leading: const Icon(Icons.copy_outlined),
            title: Text('استفاده از الگوی ${example['title']}'),
            subtitle: Text('${example['description'] ?? ''}'),
            onTap: () => Navigator.pop(sheet, example),
          ),
      ]),
    );
    if (choice != null && mounted && originalCompany == company) await edit(null, choice);
  }

  bool _linked(AccessMap profile) =>
      (profile['user_count'] as num? ?? 0) > 0 || (profile['review_count'] as num? ?? 0) > 0;

  Future<void> remove(AccessMap profile) async {
    if (readOnlyProfile(profile) || _linked(profile) || busy) return;
    final originalCompany = company;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('حذف پروفایل دسترسی'),
        content: Text(
            'پروفایل «${profile['title']}» حذف شود؟ فقط پروفایل بدون اتصال به کاربر قابل حذف است.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('انصراف')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AsoudColors.danger),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || busy || originalCompany != company) {
      return;
    }
    setState(() => busy = true);
    try {
      await repo.call('delete_profile', {
        'company': originalCompany,
        'name': profile['name'],
        'modified': profile['modified'],
      });
      if (!mounted || originalCompany != company) return;
      await load();
      if (mounted && originalCompany == company) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('پروفایل حذف شد.')),
        );
      }
    } catch (e) {
      if (!mounted || originalCompany != company) return;
      setState(() => busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failureMessage(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AccessScopeGuard(repository: repo, child: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AsoudColors.background,
        appBar: const AsoudHeader(
            title: 'پروفایل‌های دسترسی',
            subtitle: 'الگوهای مجوز برای استفاده در تب دسترسی‌های هر حساب'),
        body: busy
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(16), children: [
                SystemAdministrationPanel(repository: repo),
                if (allOffices.isNotEmpty) DropdownButtonFormField<String>(
                  key: ValueKey('access-office:$company'),
                  initialValue: allOffices.any((row) => row['name'] == company) ? company : null,
                  isExpanded: true, decoration: const InputDecoration(labelText: 'بررسی دسترسی در دفتر'),
                  items: [for (final office in allOffices) DropdownMenuItem(value: '${office['name']}', child: Text('${office['title']}', overflow: TextOverflow.ellipsis))],
                  onChanged: busy ? null : (value) {
                    if (value == null || value == company) return;
                    setState(() { company = value; profiles = []; catalog = []; adminCatalog = []; secretariatPermissions = []; catalogLayout = null; });
                    load();
                  }),

                if (error != null) ...[
                  Text(error!),
                  TextButton(onPressed: load, child: const Text('تلاش دوباره'))
                ] else ...[
                  FilledButton.icon(
                      onPressed: () => edit(),
                      icon: const Icon(Icons.add),
                      style: FilledButton.styleFrom(
                          backgroundColor: AsoudColors.primary),
                      label: const Text('پروفایل جدید')),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => AccessProfileExcelPage(
                        company: company, repository: repo, catalog: catalog,
                        actionGroups: canEditActions ? visibleActionGroups(secretariatPermissions) : const [])));
                      if (mounted) await load();
                    },
                    icon: const Icon(Icons.upload_file), label: const Text('ورود پروفایل‌ها از اکسل')),
                  TextField(
                    decoration: const InputDecoration(labelText: 'جست‌وجوی پروفایل', prefixIcon: Icon(Icons.search)),
                    onChanged: (value) => setState(() => query = value.trim()),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: status,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: '', child: Text('همه وضعیت‌ها')),
                      DropdownMenuItem(value: 'active', child: Text('فعال')),
                      DropdownMenuItem(value: 'disabled', child: Text('غیرفعال')),
                    ],
                    onChanged: (value) => setState(() => status = value ?? ''),
                  ),
                  if (examples.isNotEmpty)
                    TextButton.icon(onPressed: chooseExample,
                      icon: const Icon(Icons.copy_outlined),
                      label: const Text('الگوهای آماده')),
                  for (final (index, p) in visibleProfiles.indexed)
                    Card(
                        color: AsoudColors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: AsoudColors.border),
                        ),
                        child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  profileAccent(index).withValues(alpha: .12),
                              child: Icon(
                                  readOnlyProfile(p)
                                      ? Icons.lock_outline
                                      : Icons.badge_outlined,
                                  color: profileAccent(index)),
                            ),
                            title: Text('${p['title']}'),
                            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${p['enabled'] == true ? 'فعال' : 'غیرفعال'} · ${p['description'] ?? ''}'),
                              if (protectedProfile(p))
                                Text('دسترسی مؤثر حساب در این دفتر · فقط مشاهده')
                              else
                                TextButton(
                                onPressed: () => Navigator.push<void>(context, MaterialPageRoute(
                                  builder: (_) => OfficeUsersPage(company: company,
                                    repository: repo, initialProfile: '${p['name']}'))),
                                child: Text('${toPersianDigits(p['user_count'] ?? 0)} کاربر'),
                              ),
                              if ((p['review_count'] as num? ?? 0) > 0)
                                TextButton(
                                  onPressed: () => Navigator.push<void>(context,
                                    MaterialPageRoute(builder: (_) => OfficeUsersPage(
                                      company: company, repository: repo,
                                      initialProfile: '${p['name']}', initialStatus: 'review'))),
                                  child: Text('${toPersianDigits(p['review_count'])} مورد نیازمند بررسی'),
                                ),
                            ]),
                            trailing: protectedProfile(p)
                                ? const Icon(Icons.lock_outline, color: AsoudColors.primary)
                                : PopupMenuButton<String>(
                              icon: const Icon(Icons.more_vert),
                              tooltip: 'گزینه‌های پروفایل',
                              onSelected: (action) {
                                if (action == 'delete') {
                                  remove(p);
                                } else {
                                  edit(p);
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                    value: 'open',
                                    child: Text(readOnlyProfile(p)
                                        ? 'مشاهده'
                                        : 'ویرایش')),
                                if (!readOnlyProfile(p) && !_linked(p))
                                  const PopupMenuItem(
                                      value: 'delete',
                                      child: Text('حذف پروفایل')),
                              ],
                            ),
                            onTap: () => edit(p))),
                  if (visibleProfiles.isEmpty)
                    const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('هنوز پروفایلی در این دفتر ثبت نشده است.')),
                ],
              ]),
      )));
}

Color profileAccent(int index) => const [
      AsoudColors.primary,
      AsoudColors.success,
      AsoudColors.purple,
      AsoudColors.warning,
      AsoudColors.cyan,
    ][index % 5];

const nativeActionLabels = {
  ...AccessPermissionMatrix.actions, 'submit': 'ثبت قطعی', 'cancel': 'ابطال سند',
  'amend': 'اصلاح', 'share': 'اشتراک', 'export': 'خروجی',
  'import': 'ورود گروهی', 'report': 'گزارش',
};

Map<String, String> actionLabelsFor(AccessMap? item) => {
  ...nativeActionLabels,
  if (item?['action_labels'] is Map)
    ...Map<String, String>.from(item!['action_labels'] as Map),
};

/// One review for both permission sources, including profile-only changes.
List<String> permissionChanges({
  required Map<String, List<String>> before,
  required Map<String, List<String>> after,
  required List<AccessMap> catalog,
  required List<AccessMap> groups,
  required Set<String> initialActions,
  required Set<String> selectedActions,
}) {
  final changes = <String>[];
  final native = {for (final row in catalog) row['doctype']: row};
  for (final key in {...before.keys, ...after.keys}) {
    final old = (before[key] ?? []).toSet(), next = (after[key] ?? []).toSet();
    final doc = native[key.split('::').first];
    final name = doc?['title'] ?? 'سند خارج از کاتالوگ فعلی';
    final labels = actionLabelsFor(doc);
    for (final action in next.difference(old)) {
      changes.add('افزودن: $name — ${labels[action] ?? 'عملیات تخصصی'}');
    }
    for (final action in old.difference(next)) {
      changes.add('حذف: $name — ${labels[action] ?? 'عملیات تخصصی'}');
    }
  }
  final labels = actionPermissionLabels(groups);
  for (final key in selectedActions.difference(initialActions)) {
    changes.add('افزودن: ${labels[key] ?? 'عملیات خارج از کاتالوگ'}');
  }
  for (final key in initialActions.difference(selectedActions)) {
    changes.add('حذف: ${labels[key] ?? 'عملیات خارج از کاتالوگ'}');
  }
  return changes;
}

Future<bool> confirmAccessChanges(BuildContext context, {
  required String target,
  required List<String> changes,
  String? operation,
  String? actionTitle,
  String? note,
}) async {
  if (changes.isEmpty && operation == null) return true;
  return await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
    title: Text(actionTitle ?? 'بازبینی تغییر مجوزها'),
    content: SingleChildScrollView(child: Text([
      target,
      if (operation != null) operation,
      if (changes.isEmpty) 'فهرست مجوزها ثابت می‌ماند.',
      ...changes,
      if (note != null) note,
    ].join('\n'))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(dialog, false),
        child: Text(actionTitle == null ? 'انصراف' : 'ادامه ویرایش')),
      FilledButton(onPressed: () => Navigator.pop(dialog, true),
        child: Text(actionTitle == null ? 'تأیید تغییرات' : 'تأیید')),
    ],
  )) ?? false;
}

class AccessProfileEditor extends StatefulWidget {
  const AccessProfileEditor(
      {required this.company,
      required this.repository,
      required this.catalog,
      this.secretariatPermissions = const [],
      this.inactive = const [],
      this.profile,
      this.example,
      this.catalogLayout,
      this.onCatalogSaved,
      super.key});
  final String company;
  final AccessManagementRepository repository;
  final List<AccessMap> catalog;
  final List<AccessMap> secretariatPermissions;
  final List<String> inactive;
  final AccessMap? profile;
  final AccessMap? example;
  final AccessMap? catalogLayout;
  final ValueChanged<AccessMap>? onCatalogSaved;
  @override
  State<AccessProfileEditor> createState() => _AccessProfileEditorState();
}

class _AccessProfileEditorState extends State<AccessProfileEditor> {
  late final title = TextEditingController(
      text: (widget.profile?['title'] ?? widget.example?['title']) as String? ??
          '');
  late final description = TextEditingController(
      text: (widget.profile?['description'] ?? widget.example?['description'])
              as String? ??
          '');
  late final grants =
      accessGrants(protectedProfile(widget.profile)
          ? (widget.profile?['effective_grants'])
          : (widget.profile?['grants'] ?? widget.example?['grants']));
  late final initialActions =
      actionPermissionKeys(protectedProfile(widget.profile)
          ? (widget.profile?['effective_actions'])
          : (widget.profile?['action_permissions']));
  late final selectedActions = {
    ...initialActions, if (!protectedProfile(widget.example)) ...actionPermissionKeys(widget.example?['action_permissions']),
  };
  late bool enabled = widget.profile?['enabled'] != false;
  final actionRequest = ActionPermissionRequest();
  final form = GlobalKey<FormState>();
  late AccessMap? layout = widget.catalogLayout;
  bool busy = false;
  String? error;
  bool get readonly => readOnlyProfile(widget.profile);
  late final groups = visibleActionGroups(widget.secretariatPermissions,
      siteAdmin: widget.profile?['site_admin'] == true);
  @override
  void dispose() {
    title.dispose();
    description.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || readonly || !form.currentState!.validate()) return;
    final actionChanged = !setEquals(initialActions, selectedActions);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final approved = await confirmAccessChanges(context,
        target: '${title.text.trim()} · ${widget.company}',
        actionTitle: actionChanged ? 'تأیید تغییر الگوی مجوز' : null,
        operation: widget.profile != null && enabled != (widget.profile?['enabled'] != false)
            ? (enabled ? 'فعال‌کردن پروفایل' : 'غیرفعال‌کردن پروفایل') : null,
        note: 'این تغییر، کپی‌های قبلی کاربران را تغییر نمی‌دهد.',
        changes: permissionChanges(
          before: accessGrants(widget.profile?['grants']), after: grants,
          catalog: widget.catalog, groups: groups,
          initialActions: initialActions, selectedActions: selectedActions,
        ),
      );
      if (!mounted || !approved) return;
      final payload = <String, dynamic>{
        'company': widget.company,
        'title': title.text.trim(),
        'description': description.text.trim(),
        'enabled': enabled ? 1 : 0,
        'grants': grants,
        if (actionChanged)
          'action_permissions': selectedActions.toList()..sort(),
        if (widget.profile != null) ...{
          'name': widget.profile!['name'],
          'modified': widget.profile!['modified']
        }
      };
      if (actionChanged) {
        payload['action_request_key'] = actionRequest.forPayload(payload);
      }
      await widget.repository.call('save_profile', payload);
      if (mounted) {
        if (actionChanged) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('الگوی مجوزهای پروفایل ذخیره شد.'),
          ));
        }
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> manageCatalog() async {
    final result = await Navigator.push<AccessMap>(
      context,
      MaterialPageRoute(
          builder: (_) => AccessScopeGuard(repository: widget.repository, child: _AccessCatalogEditor(
                layout: layout!,
                nativeCatalog: widget.catalog,
                save: (modules, version) async {
                  final result =
                      await widget.repository.call('save_catalog_layout', {
                    'company': widget.company,
                    'modules': modules,
                    'version': version,
                  });
                  return Map<String, dynamic>.from(result as Map);
                },
              ))),
    );
    if (result == null || !mounted) return;
    setState(() => layout = result);
    widget.onCatalogSaved?.call(result);
  }

  @override
  Widget build(BuildContext context) => AccessScopeGuard(repository: widget.repository, child: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: widget.profile == null
            ? const Color(0xFFF2F6FC)
            : AsoudColors.background,
        appBar: AppBar(
          toolbarHeight: 52,
          titleSpacing: widget.profile == null ? 16 : null,
          automaticallyImplyLeading: false,
          centerTitle: false,
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          title: widget.profile == null
              ? const _NewProfileBrand()
              : const Row(children: [
                  AsoudIconBox(
                      icon: Icons.layers_outlined, color: AsoudColors.primary),
                  SizedBox(width: 8),
                  Text('آسود ERP',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ]),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: AsoudColors.border),
          ),
        ),
        body: Form(
            key: form,
            child: ListView(
                padding: EdgeInsets.fromLTRB(widget.profile == null ? 18 : 12,
                    7, widget.profile == null ? 18 : 12, 12),
                children: [
                  Row(children: [
                    IconButton.outlined(
                      tooltip: 'بازگشت',
                      onPressed:
                          busy ? null : () => Navigator.maybePop(context),
                      style: widget.profile == null
                          ? IconButton.styleFrom(
                              foregroundColor: AsoudColors.primary,
                              backgroundColor: Colors.white,
                              minimumSize: const Size.square(38),
                              padding: EdgeInsets.zero,
                              side: const BorderSide(color: Color(0xFFD4E1F5)),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11)),
                            )
                          : null,
                      icon: Icon(Icons.arrow_forward,
                          size: widget.profile == null ? 14 : 17),
                    ),
                    const SizedBox(width: 8),
                    const Text('پروفایل‌های دسترسی',
                        style:
                            TextStyle(color: AsoudColors.muted, fontSize: 11)),
                  ]),
                  const SizedBox(height: 9),
                  Container(
                    padding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: widget.profile == null ? 13 : 12),
                    decoration: BoxDecoration(
                      color: widget.profile == null
                          ? const Color(0xFFE8F0FE)
                          : AsoudColors.primary.withValues(alpha: .07),
                      border: Border.all(
                          color: AsoudColors.primary.withValues(alpha: .15)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              widget.profile == null
                                  ? 'پروفایل جدید'
                                  : readonly
                                      ? 'مشاهده پروفایل'
                                      : 'ویرایش پروفایل',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 17)),
                          if (widget.profile == null) const SizedBox(height: 3),
                          Text(
                              widget.profile == null
                                  ? 'یک الگوی مجوز برای استفاده در چند حساب بسازید.'
                                  : '${widget.profile!['title']}',
                              style: const TextStyle(
                                  color: AsoudColors.muted, fontSize: 11)),
                        ]),
                  ),
                  const SizedBox(height: 11),
                  _profilePanel(Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _ProfileSectionTitle(
                          'مشخصات پروفایل', Icons.badge_outlined),
                      const SizedBox(height: 8),
                      _ProfileField(
                          label: widget.profile == null
                              ? 'نام پروفایل'
                              : 'نام پروفایل *',
                          controller: title,
                          enabled: !readonly && !busy,
                          hint: widget.profile == null
                              ? 'مثلاً حسابدار'
                              : 'نام پروفایل را وارد کنید',
                          compact: widget.profile == null,
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'نام پروفایل را وارد کنید.'
                              : null),
                      const SizedBox(height: 8),
                      _ProfileField(
                          label: 'توضیحات (اختیاری)',
                          controller: description,
                          enabled: !readonly && !busy,
                          hint: 'کاربرد این پروفایل',
                          compact: widget.profile == null,
                          minLines: 2,
                          maxLines: 4),
                    ],
                  )),
                  const SizedBox(height: 9),
                  if (protectedProfile(widget.profile))
                    ProtectedAccessStatus(profile: widget.profile!, catalog: widget.catalog, groups: groups)
                  else if (readonly)
                    const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                            'دفتر این پروفایل قدیمی هنوز مشخص نشده است؛ هیچ مجوزی تغییر نمی‌کند.')),
                  if (widget.profile != null && layout?['editable'] == true) ...[
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : manageCatalog,
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('مدیریت کاتالوگ مشترک'),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  if (!readonly) SwitchListTile(
                    title: const Text('پروفایل فعال'),
                    subtitle: const Text('غیرفعال‌سازی مانع تخصیص جدید می‌شود؛ دسترسی قبلی کاربران حفظ می‌شود.'),
                    value: enabled,
                    onChanged: busy || readonly ? null : (value) => setState(() => enabled = value),
                  ),
                  AccessPermissionMatrix(
                      catalog: widget.catalog,
                      inactive: widget.inactive,
                      selectedActions: selectedActions,
                      actionGroups: groups,
                      catalogAction: widget.profile == null &&
                              layout?['editable'] == true
                          ? TextButton.icon(
                              onPressed: busy ? null : manageCatalog,
                              icon: const Icon(Icons.edit_outlined, size: 15),
                              label: const Text('مدیریت کاتالوگ مشترک'),
                            )
                          : null,
                      layout: protectedProfile(widget.profile) ? null : layout,
                      grants: grants,
                      enabled: !readonly && !busy,
                      onChanged: () => setState(() {})),
                  if (!readonly && groups.isNotEmpty)
                    const ListTile(
                      dense: true,
                      leading: Icon(Icons.info_outline),
                      title: Text(
                          'تغییر این الگو، مجوزهای قبلاً تخصیص‌یافته به کاربران را تغییر نمی‌دهد.'),
                    ),
                  if (error != null)
                    Text(error!,
                        style: const TextStyle(color: AsoudColors.danger)),
                ])),
        bottomNavigationBar: readonly ? null : SafeArea(
            child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Row(children: [
                  Expanded(
                      child: FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: AsoudColors.primary,
                              minimumSize: const Size(0, 46),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                              textStyle: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700)),
                          onPressed: busy || readonly ? null : save,
                          child:
                              Text(busy ? 'در حال ذخیره…' : 'ذخیره پروفایل'))),
                  const SizedBox(width: 12),
                  OutlinedButton(
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size(74, 46),
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          textStyle: const TextStyle(fontSize: 12)),
                      onPressed: busy ? null : () => Navigator.pop(context),
                      child: const Text('انصراف')),
                ]))),
      )));
}

class _NewProfileBrand extends StatelessWidget {
  const _NewProfileBrand();

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: const Color(0xFF1855D7),
            borderRadius: BorderRadius.circular(9),
          ),
          child:
              const Icon(Icons.layers_outlined, color: Colors.white, size: 15),
        ),
        const SizedBox(width: 6),
        const Text.rich(
            TextSpan(text: 'آسود ', children: [
              TextSpan(
                  text: 'ERP',
                  style: TextStyle(color: Color(0xFF1855D7), fontSize: 10)),
            ]),
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AsoudColors.text)),
        const Spacer(),
        const DecoratedBox(
          decoration: ShapeDecoration(
            shape: StadiumBorder(side: BorderSide(color: Color(0xFFD4E1F5))),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Text('مدیریت دسترسی',
                style: TextStyle(fontSize: 9, color: AsoudColors.muted)),
          ),
        ),
      ]);
}

Widget _profilePanel(Widget child) => Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AsoudColors.border)),
      child: Padding(padding: const EdgeInsets.all(10), child: child),
    );

class _ProfileSectionTitle extends StatelessWidget {
  const _ProfileSectionTitle(this.title, this.icon);
  final String title;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
            width: 27,
            height: 27,
            decoration: BoxDecoration(
                color: AsoudColors.primary.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(7)),
            child: Icon(icon, size: 16, color: AsoudColors.primary)),
        const SizedBox(width: 6),
        Text(title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
      ]);
}

class _ProfileField extends StatelessWidget {
  const _ProfileField({
    required this.label,
    required this.controller,
    required this.enabled,
    required this.hint,
    this.validator,
    this.minLines = 1,
    this.maxLines = 1,
    this.compact = false,
  });

  final String label;
  final TextEditingController controller;
  final bool enabled;
  final String hint;
  final String? Function(String?)? validator;
  final int minLines;
  final int maxLines;
  final bool compact;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(label,
                textAlign: TextAlign.right,
                style:
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
          ),
          TextFormField(
            controller: controller,
            enabled: enabled,
            minLines: minLines,
            maxLines: maxLines,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: compact
                  ? const TextStyle(color: Color(0xFF7789A6), fontSize: 12)
                  : null,
              filled: compact ? true : null,
              fillColor: compact ? Colors.white : null,
              isDense: true,
              enabledBorder: compact
                  ? OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFFD4E1F5)),
                    )
                  : null,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
            validator: validator,
          ),
        ],
      );
}

class AccessPermissionMatrix extends StatelessWidget {
  const AccessPermissionMatrix(
      {required this.catalog,
      required this.grants,
      required this.onChanged,
      this.enabled = true,
      this.layout,
      this.catalogAction,
      this.compareGrants,
      this.linkDetails = true,
      this.inactive = const [],
      this.actionGroups = const [],
      this.actionsEnabled = true,
      this.selectedActions = const {},
      super.key});
  final List<AccessMap> catalog;
  final AccessMap? layout;
  final Widget? catalogAction;
  final Map<String, List<String>> grants;
  final Map<String, List<String>>? compareGrants;
  final bool linkDetails;
  final List<String> inactive;
  final List<AccessMap> actionGroups;
  final bool actionsEnabled;
  final Set<String> selectedActions;
  final VoidCallback onChanged;
  final bool enabled;
  static const actions = {
    'read': 'مشاهده',
    'create': 'ثبت',
    'write': 'ویرایش',
    'delete': 'حذف'
  };
  bool _editable(String key, String action) {
    if (!enabled) return false;
    final row = catalog.where((item) => item['doctype'] == key.split('::').first).firstOrNull;
    if (row == null || row['inactive'] == true) return false;
    final allowed = actionPermissionKeys(row['editable_actions'] ?? row['actions']);
    if (!allowed.contains(action)) return false;
    if (action == 'read' && grants[key]?.any((a) => !allowed.contains(a)) == true) return false;
    return action == 'read' || grants[key]?.contains('read') == true || allowed.contains('read');
  }

  void _toggle(BuildContext context, String key, String action, bool value) {
    final selected = <String>{...?grants[key]};
    if (value) {
      selected.addAll({'read', action});
      if (linkDetails && key.contains('::')) {
        final parent = key.split('::').first;
        grants[parent] = {...?grants[parent], 'read', action}.toList();
      }
    } else {
      final rows = permissionRows(actionGroups);
      for (final item in selectedActions) {
        final needed = accessGrants(rows[item]?['requires_grants'])[key] ?? [];
        if (needed.contains(action) || (action == 'read' && needed.isNotEmpty)) {
          final title = actionPermissionLabels(actionGroups)[item];
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('ابتدا مجوز وابسته «$title» را بردارید.')));
          return;
        }
      }
      if (action == 'read') {
        selected.clear();
      } else {
        selected.remove(action);
      }
      if (linkDetails && !key.contains('::')) {
        for (final detail in grants.keys.where((id) => id.startsWith('$key::')).toList()) {
          grants[detail] = action == 'read' ? [] :
              grants[detail]!.where((item) => item != action).toList();
        }
      }
    }
    grants[key] = selected.toList();
    onChanged();
  }

  Widget permissionRow(BuildContext context, String key, String title, List<dynamic> allowed) =>
      Container(
          constraints: const BoxConstraints(minHeight: 44),
          decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AsoudColors.border))),
          child: Row(children: [
            Expanded(
                child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                        end: 4, top: 5, bottom: 5),
                    child: Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12)))),
            for (final action in actions.keys)
              SizedBox(
                  width: 38,
                  child: !allowed.contains(action)
                      ? const Center(
                          child: Text('—', style: TextStyle(fontSize: 15)))
                      : Checkbox(
                          key: ValueKey('grant:$key:$action'),
                          value: grants[key]?.contains(action) == true,
                          side: compareGrants != null &&
                                  (compareGrants![key]?.contains(action) ==
                                          true) !=
                                      (grants[key]?.contains(action) == true)
                              ? WidgetStateBorderSide.resolveWith((states) =>
                                  const BorderSide(
                                      color: Colors.orange, width: 2))
                              : null,
                          activeColor: AsoudColors.primary,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity:
                              const VisualDensity(horizontal: -2, vertical: -2),
                          onChanged: !_editable(key, action) ? null
                              : (value) => _toggle(context, key, action, value == true))),
          ]));

  // The native row and all four specialized sections belong to a single
  // expandable module, including in custom layouts and read-only previews.
  static const _secretariat = 'ASOUD Secretariat';
  bool _isSecretariat(AccessMap group) => group['module'] == 'secretariat' &&
      const {'management', 'access', 'operations', 'oversight'}.contains(group['key']);

  Widget _specialties(BuildContext context, List<AccessMap> items, {bool embedded = false}) =>
      SecretariatPermissionGroups(
        groups: items, selected: selectedActions, embedded: embedded,
        onChanged: !enabled || !actionsEnabled ? null
            : (key, value) => updateActionSelection(context, key, value, actionGroups,
                selectedActions, catalog, grants, onChanged),
      );

  Widget _documentRow(BuildContext context, String key, String title, List<dynamic> allowed) {
    final row = catalog.where((r) => r['doctype'] == key).firstOrNull;
    final labels = actionLabelsFor(row);
    final extra = allowed.whereType<String>().where((a) => !actions.containsKey(a)).toSet();
    final cells = permissionRow(context, key, title, allowed);
    final sections = key == _secretariat
        ? actionGroups.where(_isSecretariat).toList() : const <AccessMap>[];
    if (extra.isEmpty && sections.isEmpty) return cells;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      cells,
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final action in extra)
          if (labels.containsKey(action))
            FilterChip(
              key: ValueKey('grant:$key:$action'),
              label: Text(labels[action]!),
              showCheckmark: true,
              selected: grants[key]?.contains(action) == true,
              onSelected: !_editable(key, action) ? null
                  : (value) => _toggle(context, key, action, value),
            ),
      ]),
      if (sections.isNotEmpty) _specialties(context, sections, embedded: true),
    ]);
  }

  Widget _resource(BuildContext context, AccessMap row) {
    final key = '${row['doctype']}';
    final details = accessRows(row['details']);
    final title = '${row['title']}${row['scope'] == 'site' ? ' · مشترک در سایت' : ''}';
    final cells = _documentRow(context, key, title, row['actions'] as List);
    if (details.isEmpty) return cells;
    return ExpansionTile(
      key: PageStorageKey('permission-details:$key'),
      title: cells,
      tilePadding: const EdgeInsetsDirectional.only(end: 2),
      minTileHeight: 44,
      shape: const Border(),
      collapsedShape: const Border(),
      children: [
        for (final detail in details)
          permissionRow(context,
              '$key::${detail['level']}',
              '${detail['title']}',
              (detail['actions'] as List)
                  .where((action) =>
                      !linkDetails || (row['actions'] as List).contains(action))
                  .toList()),
      ],
    );
  }

  Widget _configuredDocument(BuildContext context, AccessMap doc, Map<String, AccessMap> native) {
    final id = '${doc['id']}';
    final row = native[id];
    final cells = _documentRow(context, '${row?['doctype'] ?? id}', '${doc['title']}',
        (row?['actions'] as List?) ?? const []);
    final details = accessRows(doc['children']);
    if (details.isEmpty) return cells;
    return ExpansionTile(
      key: PageStorageKey('permission-details:$id'),
      title: cells,
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      minTileHeight: 44,
      children: [
        for (final detail in details)
          permissionRow(context, '${detail['id']}', '${detail['title']}', const []),
      ],
    );
  }

  Widget _configuredModule(
      BuildContext context, AccessMap module, int index, Map<String, AccessMap> native) {
    final color = profileAccent(index);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ExpansionTile(
        key: PageStorageKey('catalog-module:${module['id']}'),
        minTileHeight: 44,
        tilePadding: const EdgeInsets.symmetric(horizontal: 8),
        collapsedBackgroundColor: color.withValues(alpha: .09),
        backgroundColor: color.withValues(alpha: .05),
        textColor: color,
        collapsedTextColor: color,
        iconColor: color,
        collapsedIconColor: color,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        collapsedShape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        clipBehavior: Clip.antiAlias,
        title: Text('${module['title']}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        children: [
          for (final doc in accessRows(module['children']))
            _configuredDocument(context, doc, native),
          if (accessRows(module['children']).isEmpty)
            const Padding(
                padding: EdgeInsets.all(8),
                child: Text('هنوز سندی اضافه نشده است.')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final modules = <String, List<AccessMap>>{};
    final native = {for (final row in catalog) 'native:${row['doctype']}': row};
    final tree = <AccessMap>[];
    final configured = <String>{};
    for (final module in accessRows(layout?['modules'])) {
      final original = accessRows(module['children']);
      final visible = original.where((item) => native[item['id']]?['inactive'] != true).toList();
      configured.addAll(visible.map((row) => '${row['id']}'));
      if (visible.isNotEmpty || original.isEmpty) tree.add({...module, 'children': visible});
    }
    final hiddenWithGrants = <AccessMap>[];
    for (final row in catalog) {
      if (row['inactive'] == true) continue;
      if (layout != null && !configured.contains('native:${row['doctype']}') &&
          grants[row['doctype']]?.isNotEmpty == true) {
        hiddenWithGrants.add(row);
      }
      modules.putIfAbsent('${row['module']}', () => []).add(row);
    }
    final otherGroups = actionGroups.where((group) => !_isSecretariat(group)).toList();
    final sections = actionGroups.where(_isSecretariat).toList();
    final inline = native['native:$_secretariat'] != null &&
        native['native:$_secretariat']?['inactive'] != true &&
        (layout == null || configured.contains('native:$_secretariat') ||
            hiddenWithGrants.any((row) => row['doctype'] == _secretariat));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _profilePanel(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _ProfileSectionTitle('مجوزها', Icons.verified_user_outlined),
      if (catalogAction != null)
        Align(
            alignment: AlignmentDirectional.centerStart, child: catalogAction!),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 5),
        child: Text('ثبت برای ایجاد رکورد است. برداشتن مشاهده، سایر مجوزهای همان سند را نیز برمی‌دارد.',
            style: TextStyle(fontSize: 10, color: AsoudColors.muted)),
      ),
      Row(children: [
        const Expanded(
            child: Text('ماژول / سند', style: TextStyle(fontSize: 13))),
        for (final title in actions.values)
          SizedBox(
              width: 38,
              child: Center(
                  child: Text(title, style: const TextStyle(fontSize: 11))))
      ]),
      const Divider(height: 8, color: AsoudColors.border),
      if (inactive.isNotEmpty)
        Padding(padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text('در حال توسعه · ${inactive.join('، ')}',
              style: const TextStyle(color: AsoudColors.muted, fontSize: 11))),
      if (layout != null) ...[
        for (final (index, module) in tree.indexed)
          _configuredModule(context, module, index, native),
        if (hiddenWithGrants.isNotEmpty)
          ExpansionTile(title: const Text('مجوزهای ذخیره‌شده خارج از چیدمان'),
            children: [for (final row in hiddenWithGrants) _resource(context, row)]),
        if (tree.isEmpty && hiddenWithGrants.isEmpty)
          const Text('هنوز ماژولی در کاتالوگ ثبت نشده است.'),
      ] else
        for (final (index, module) in modules.entries.indexed)
          Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: ExpansionTile(
                  collapsedBackgroundColor:
                      profileAccent(index).withValues(alpha: .09),
                  backgroundColor: profileAccent(index).withValues(alpha: .06),
                  textColor: profileAccent(index),
                  iconColor: profileAccent(index),
                  collapsedIconColor: profileAccent(index),
                  key: PageStorageKey('module:${module.key}'),
                  tilePadding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                  collapsedShape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                  clipBehavior: Clip.antiAlias,
                  minTileHeight: 44,
                  title: Text(module.key,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700)),
                  children: [
                    for (final row in module.value
                        .where((r) => '${r['group'] ?? ''}'.isEmpty))
                      _resource(context, row),
                    for (final group in module.value
                        .map((r) => '${r['group'] ?? ''}')
                        .where((group) => group.isNotEmpty)
                        .toSet())
                      ExpansionTile(
                          key: PageStorageKey('${module.key}:$group'),
                          tilePadding:
                              const EdgeInsets.symmetric(horizontal: 8),
                          shape: const Border(),
                          collapsedShape: const Border(),
                          backgroundColor: Colors.white,
                          minTileHeight: 42,
                          title: Text(group,
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700)),
                          children: [
                            for (final row in module.value
                                .where((r) => '${r['group'] ?? ''}' == group))
                              _resource(context, row),
                          ]),
                  ])),
      if (sections.isNotEmpty && !inline)
        ExpansionTile(title: const Text('دبیرخانه'),
          children: [_specialties(context, sections, embedded: true)]),
    ])),
      if (otherGroups.isNotEmpty) _specialties(context, otherGroups),
    ]);
  }
}


/// The same measured server result is shown in the catalog and account screen.
class ProtectedAccessStatus extends StatelessWidget {
  const ProtectedAccessStatus({required this.profile, required this.catalog, required this.groups, super.key});
  final AccessMap profile;
  final List<AccessMap> catalog, groups;
  @override
  Widget build(BuildContext context) {
    final native = {for (final row in catalog) row['doctype']: row};
    final labels = actionPermissionLabels(groups);
    final consistent = profile['access_consistent'] == true;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ListTile(leading: Icon(consistent ? Icons.lock_outline : Icons.warning_amber_outlined),
        title: const Text('دسترسی مؤثر مدیر کل — فقط مشاهده'),
        subtitle: Text(consistent
          ? 'مجوزهای عملیاتی این حساب در سرور تأیید شده‌اند. قواعد گردش کار، سند و تاریخچه همچنان برقرارند.'
          : 'مجوزهای کامل این حساب تأیید نشده‌اند. فقط مجوزهای مؤثر تیک دارند؛ مغایرت باید در سرور رفع و اطلاعات تازه شود.')),
      if (profile['user'] is String) Text('${profile['user']}', textDirection: TextDirection.ltr),
      for (final gap in accessRows(profile['permission_gaps']))
        Text('${native[gap['doctype']]?['title'] ?? 'سند عملیاتی'}${gap['level'] == 0 ? '' : ' · سطح ${toPersianDigits(gap['level'])}'}: ${actionPermissionKeys(gap['actions']).map((key) => nativeActionLabels[key] ?? 'عملیات تخصصی').join('، ')} برقرار نیست.'),
      for (final key in actionPermissionKeys(profile['action_gaps']))
        Text('${labels[key] ?? 'مجوز تخصصی'}: دسترسی مؤثر برقرار نیست.'),
    ]);
  }
}

/// Disposes protected route content when its server/session/office authority changes.
class AccessScopeGuard extends StatefulWidget {
  const AccessScopeGuard({required this.repository, required this.child, super.key});
  final AccessManagementRepository repository;
  final Widget child;
  @override
  State<AccessScopeGuard> createState() => _AccessScopeGuardState();
}

class _AccessScopeGuardState extends State<AccessScopeGuard> {
  StreamSubscription<bool>? subscription;
  bool invalid = false;
  void bind() {
    final client = widget.repository.client;
    if (client is FrappeClient) {
      subscription = client.accessChanges.listen((_) {
        if (mounted) setState(() => invalid = true);
      });
    }
  }
  @override
  void initState() { super.initState(); bind(); }
  @override
  void didUpdateWidget(AccessScopeGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      subscription?.cancel(); invalid = false; bind();
    }
  }
  @override
  void dispose() { subscription?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) => invalid
      ? Scaffold(appBar: const AsoudHeader(title: 'دسترسی‌ها'),
          body: const Center(child: Padding(padding: EdgeInsets.all(24),
            child: Text('نشست، دفتر یا مجوزها تغییر کرده‌اند؛ این صفحه را دوباره باز کنید.', textDirection: TextDirection.rtl))))
      : widget.child;
}

class SystemAdministrationPanel extends StatefulWidget {
  const SystemAdministrationPanel({required this.repository, super.key});
  final AccessManagementRepository repository;
  @override
  State<SystemAdministrationPanel> createState() => _SystemAdministrationPanelState();
}

class _SystemAdministrationPanelState extends State<SystemAdministrationPanel> {
  AccessMap? data;
  String query = '';
  String? selected, nextCursor, error;
  bool busy = true, denied = false;
  int generation = 0;
  @override
  void initState() { super.initState(); load(); }
  Future<void> load({bool next = false}) async {
    final epoch = ++generation;
    setState(() { busy = true; error = null; });
    try {
      final result = Map<String, dynamic>.from(await widget.repository.call('get_system_administration',
        {'query': query.trim(), 'start': next ? int.tryParse(nextCursor ?? '') ?? 0 : 0}) as Map);
      if (!mounted || epoch != generation) return;
      setState(() { data = result; selected = null; denied = false; nextCursor = result['next_cursor']?.toString(); });
    } catch (e) {
      if (!mounted || epoch != generation) return;
      setState(() { data = null; denied = failureIsForbidden(e); error = denied ? null : failureMessage(e); });
    } finally { if (mounted && epoch == generation) setState(() => busy = false); }
  }
  Future<String?> reason(String title, String detail) async {
    var value = '';
    return showDialog<String>(context: context, builder: (dialog) => StatefulBuilder(
      builder: (context, update) => AlertDialog(title: Text(title),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(detail), TextField(maxLength: 250, decoration: const InputDecoration(labelText: 'دلیل اقدام'),
            onChanged: (text) => update(() => value = text.trim())),
        ])), actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('انصراف')),
          FilledButton(onPressed: value.isEmpty ? null : () => Navigator.pop(dialog, value), child: const Text('تأیید'))],
      )));
  }
  Future<void> change(String user, {bool? enabled, bool transfer = false}) async {
    if (busy || data == null) return;
    final before = data;
    final epoch = generation;
    final label = transfer ? (data!['owner_configured'] == true ? 'انتقال مالکیت اصلی' : 'تعیین رسمی مالک اولیه')
        : enabled == true ? 'تعیین مدیر کل' : 'لغو اختیار مدیر کل';
    final explanation = transfer
        ? 'مالکیت اصلی با ثبت سابقه به این مدیر منتقل می‌شود. حساب قبلی و سوابق آن حذف نمی‌شوند.'
        : enabled == true ? 'این حساب داخلی، اختیارات عملیاتی مدیر کل را در همین استقرار دریافت می‌کند.'
        : 'اختیارات مدیریتی این حساب لغو می‌شود؛ سوابق آن حفظ خواهند شد.';
    final explanationReason = await reason(label, explanation);
    if (!mounted || explanationReason == null || busy || epoch != generation || !identical(data, before)) return;
    setState(() { busy = true; error = null; });
    try {
      await widget.repository.call(transfer ? 'transfer_system_owner' : 'set_system_admin', {
        'user': user, 'reason': explanationReason,
        if (transfer) 'expected_owner': data!['primary_user'] else 'enabled': enabled == true ? 1 : 0,
      });
      if (mounted) await load();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = failureMessage(e);
          if (failureIsForbidden(e) || (e is ApiException && e.isUnauthorized)) {
            data = null; selected = null; nextCursor = null;
          }
        });
      }
    }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> synchronize(String user) async {
    if (busy) return;
    final epoch = generation;
    final confirmed = await reason('همگام‌سازی مجوزهای واقعی',
        'مجوزهای بومی و تخصصی مدیر کل با تعریف رسمی سرور همگام می‌شوند. برای مشاهده نتیجه، نمایش مجوزهای این حساب را دوباره باز کنید.');
    if (!mounted || confirmed == null || busy || epoch != generation) return;
    setState(() { busy = true; error = null; });
    try {
      await widget.repository.call('sync_system_admin_permissions', {'user': user});
      if (mounted) await load();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = failureMessage(e);
          if (failureIsForbidden(e) || (e is ApiException && e.isUnauthorized)) {
            data = null; selected = null; nextCursor = null;
          }
        });
      }
    }
    finally { if (mounted) setState(() => busy = false); }
  }
  @override
  Widget build(BuildContext context) {
    if (denied) return const SizedBox.shrink();
    final administrators = accessRows(data?['admins']);
    return Card(child: ExpansionTile(title: const Text('مالک سیستم و مدیران کل'),
      subtitle: Text(data == null ? 'وضعیت از سرور دریافت می‌شود'
        : data!['owner_configured'] == true ? 'مالک اصلی: ${data!['primary_name'] ?? 'حساب تعیین‌شده'}'
        : 'مالک اصلی هنوز رسماً تعیین نشده است'),
      children: [Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null) ...[Text(error!), TextButton(onPressed: busy ? null : () => load(), child: const Text('تلاش دوباره'))],
        for (final admin in administrators) ListTile(
          title: Text('${admin['full_name'] ?? 'مدیر کل'}'),
          subtitle: Text(admin['primary'] == true ? 'مالک اصلی · محافظت‌شده' : admin['active'] == true ? 'مدیر کل فعال' : 'مدیر کل غیرفعال'),
          trailing: admin['primary'] == true ? const Icon(Icons.lock_outline) : null,
          onTap: null,
          isThreeLine: false,
        ),
        if (data?['can_manage'] == true)
          for (final admin in administrators.where((row) => row['active'] == true))
            TextButton(onPressed: busy ? null : () => synchronize('${admin['user']}'),
              child: Text('همگام‌سازی مجوزهای ${admin['full_name']}')),
        if (data?['can_manage'] == true || data?['can_bootstrap'] == true) ...[
          const Text('ابتدا حساب داخلی را رسماً مدیر کل کنید؛ سپس مالکیت اصلی را به مدیر واجد شرایط منتقل کنید.'),
          TextField(enabled: !busy, decoration: const InputDecoration(labelText: 'جست‌وجوی حساب داخلی'), onChanged: (value) => query = value),
          TextButton(onPressed: busy ? null : () => load(), child: const Text('جست‌وجو')),
          DropdownButtonFormField<String>(key: ValueKey('admin-candidates:$generation'), initialValue: selected, isExpanded: true,
            decoration: const InputDecoration(labelText: 'حساب واجد شرایط'),
            items: [for (final row in accessRows(data?['candidates'])) DropdownMenuItem(value: '${row['user']}', child: Text('${row['full_name']}', overflow: TextOverflow.ellipsis))],
            onChanged: busy ? null : (value) => setState(() => selected = value)),
          if (nextCursor != null) TextButton(onPressed: busy ? null : () => load(next: true), child: const Text('حساب‌های بعدی')),
          FilledButton(onPressed: busy || selected == null ? null : () => change(selected!, enabled: true), child: const Text('تعیین رسمی مدیر کل')),
          for (final admin in administrators.where((row) => row['primary'] != true)) Wrap(spacing: 8, children: [
            if ((data?['can_transfer'] == true || data?['can_bootstrap'] == true) && admin['active'] == true)
              TextButton(onPressed: busy ? null : () => change('${admin['user']}', transfer: true), child: Text('انتقال مالکیت به ${admin['full_name']}')),
            if (data?['can_manage'] == true && (admin['active'] != true || administrators.where((row) => row['active'] == true).length > 1))
              TextButton(onPressed: busy ? null : () => change('${admin['user']}', enabled: false), child: Text('لغو مدیریت ${admin['full_name']}')),
          ]),
        ],
      ]))],
    ));
  }
}
