import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/auth/access_denied.dart';
import '../../core/auth/capabilities.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/frappe_client.dart';
import '../../core/offline/offline_failure.dart';
import '../../core/theme/asoud_colors.dart';
import '../../core/widgets/asoud_ui.dart';
import '../../core/utils/failure_message.dart';
import '../../core/utils/jalali_date.dart';
import '../workflows/data/generic_request_repository.dart';
import '../workflows/data/new_request_catalog.dart';
import '../workflows/presentation/request_screen_registry.dart';
import 'create_form_page.dart';
import 'form_editor.dart';
import 'form_excel_page.dart';
import 'form_excel_repository.dart';
import 'form_repository.dart';
import 'form_runtime.dart';
import 'form_runtime/traffic_request_details.dart';
import 'form_runtime/request_review_dialog.dart';
import 'hr_document_designs.dart';
import 'presets/hr_traffic_correction.dart';
import 'presets/hr_salary_advance.dart';
import 'presets/hr_employment_certificate.dart';
import 'presets/hr_shift_change.dart';
import 'presets/hr_settlement.dart';
import 'presets/hr_training.dart';
import 'presets/hr_equipment.dart';
import 'presets/hr_leave.dart';
import 'presets/hr_mission.dart';
import 'presets/hr_overtime.dart';

class VersionedFormsPage extends StatefulWidget {
  const VersionedFormsPage({
    required this.company,
    this.manage = true,
    this.initialKind = 'Request',
    this.fixedKind = false,
    this.personalRequestPicker = false,
    this.classicRequests,
    this.attendanceDate,
    super.key,
  });
  final String company, initialKind;
  final bool manage;
  final bool fixedKind;
  final bool personalRequestPicker;
  final GenericRequestRepository? classicRequests;
  final String? attendanceDate;
  @override
  State<VersionedFormsPage> createState() => _VersionedFormsPageState();
}

class _VersionedFormsPageState extends State<VersionedFormsPage> with WidgetsBindingObserver {
  late final Future<Capabilities> _capabilities = capabilitiesOf(context);
  String _effectiveCompany = '';
  String get effectiveCompany =>
      _effectiveCompany.isNotEmpty ? _effectiveCompany : widget.company;

  late FormRepository repository = FormRepository(
    context.read<FrappeApiClient>(),
    widget.company,
  );
  late String kind = widget.initialKind;
  String query = '', module = '', status = '';
  bool expandedModules = false;
  bool _canChangeFormStatus = false;
  bool _acting = false;
  late final TextEditingController _searchController = TextEditingController();
  late Future<List<FormMap>> rows = repository.list(kind, manage: true);
  late Future<Map<String, ({bool allowed, List<FormMap> rows})>> catalog = _registrationCatalog()..ignore();
  GenericRequestRepository? _classicRequests;
  StreamSubscription<bool>? _session;
  int _consumerEpoch = 0;

  Future<Map<String, ({bool allowed, List<FormMap> rows})>> _registrationCatalog() async {
    final kinds = widget.fixedKind ? [widget.initialKind] : ['Request', 'Document'];
    final classic = kinds.contains('Request') ? widget.classicRequests ??
        (_classicRequests ??= GenericRequestRepository(context.read<FrappeApiClient>(), widget.company)) : null;
    final lists = await Future.wait(kinds.map((kind) =>
        kind == 'Request' ? _requestRows(classic!) : repository.registrationList(kind)));
    return {for (var index = 0; index < kinds.length; index++) kinds[index]: lists[index]};
  }

  Future<({bool allowed, List<FormMap> rows})> _requestRows(GenericRequestRepository classic) async {
    final versionedFuture = repository.registrationList('Request');
    final optionsFuture = classic.authorizedOptions(fresh: true);
    final results = await Future.wait<Object>([versionedFuture, optionsFuture]);
    final versioned = results.first as ({bool allowed, List<FormMap> rows});
    final options = (results.last as List<FormMap>)
        .where(isApprovedHrRequestType)
        .toList();
    final declared = <String>{};
    return (allowed: versioned.allowed || options.isNotEmpty, rows: [
      for (final row in versioned.rows)
        if (row['builtin_key'] != null && isApprovedHrRequestType(row) &&
            declared.add(approvedHrRequestKey(row)!)) row,
      for (final option in options)
        if (declared.add(approvedHrRequestKey(option)!))
          {
            'name': option['name'],
            'title': option['workflow_title'],
            'module_key': option['module_key'] == 'Selling' ? 'Sales' : option['module_key'],
            'description': option['process_description'],
            'icon': option['icon_key'],
            'status': 'Published',
            'classic_option': option,
          },
    ]);
  }

  @override
  void dispose() {
    _session?.cancel();
    if (!widget.manage) WidgetsBinding.instance.removeObserver(this);
    _classicRequests?.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (!widget.manage) {
      WidgetsBinding.instance.addObserver(this);
      final client = context.read<FrappeApiClient>();
      _session = client.authenticationChanges.listen((authenticated) {
        if (!mounted) return;
        _consumerEpoch++;
        _classicRequests?.dispose();
        _classicRequests = null;
        repository = FormRepository(client, widget.company);
        _clearConsumerFilters();
        if (authenticated) {
          reload();
        } else {
          setState(() {
            catalog = Future<Map<String, ({bool allowed, List<FormMap> rows})>>.error(const ApiException(
              kind: ApiFailureKind.unauthenticated, message: 'نشست به پایان رسید.'))..ignore();
          });
        }
      });
    }
    _effectiveCompany = widget.company;
    if (_effectiveCompany.isEmpty) {
      try {
        final client = context.read<FrappeApiClient>();
        client.getCurrentUser().then((u) {
          if (mounted && (u.company ?? '').isNotEmpty) {
            setState(() => _effectiveCompany = u.company!);
          }
        }).catchError((_) {});
      } catch (_) {}
    }
  }

  @override
  void didUpdateWidget(covariant VersionedFormsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company) {
      _consumerEpoch++;
      _effectiveCompany = widget.company;
      _classicRequests?.dispose();
      _classicRequests = null;
      repository = FormRepository(context.read<FrappeApiClient>(), widget.company);
      kind = widget.initialKind;
      _clearConsumerFilters();
      reload();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted && !_acting) reload();
  }

  void _clearConsumerFilters() {
    _searchController.clear();
    query = module = '';
    expandedModules = false;
  }

  void reload() {
    setState(() {
      if (widget.manage) {
        rows = repository.list(kind, manage: true);
      } else {
        // A fast failure can arrive before FutureBuilder subscribes next frame.
        catalog = _registrationCatalog()..ignore();
      }
    });
  }

  Future<void> editor(FormMap initial) async {
    final family = cachedHrTemplateFamily(effectiveCompany, initial);
    if (family != null) {
      await _openHrDesign({...initial, 'template_family': family});
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            FormEditorPage(repository: repository, initial: initial),
      ),
    );
    if (mounted) {
      reload();
    }
  }

  Future<void> create() async {
    String targetModule = module;
    if (targetModule.isEmpty) {
      final chosen = await pickModuleModal(context);
      if (chosen == null || !mounted) {
        return;
      }
      targetModule = chosen;
    }

    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CreateFormPage(
          repository: repository,
          selectedModule: targetModule,
          initialKind: kind,
        ),
      ),
    );
    if (mounted) {
      reload();
    }
  }

  Future<void> _openHrDesign(FormMap row) async {
    final company = effectiveCompany;
    if (row['template_design_blocked'] == true) {
      throw const ApiException(kind: ApiFailureKind.validation,
          message: 'بیش از یک قالب برای این سند در دفتر ثبت شده است. ابتدا قالب معتبر را مشخص کنید.');
    }
    final caps = await _capabilities;
    if (!mounted || company != effectiveCompany) return;
    final designs = hrDocumentDesigns(
        company, caps, context.read<FrappeApiClient>());
    for (final design in designs) {
      if (design.family != row['template_family']) continue;
      await Navigator.push<void>(context, MaterialPageRoute<void>(builder: design.build));
      if (mounted) reload();
      return;
    }
    throw const ApiException(kind: ApiFailureKind.forbidden,
        message: 'مجوز طراحی قالب تخصصی این سند را ندارید.');
  }

  Future<void> action(String action, FormMap row) async {
    if (_acting) return;
    final epoch = _consumerEpoch;
    setState(() => _acting = true);
    try {
      if (widget.manage && row['template_family'] is String) {
        await _openHrDesign(row);
        return;
      }
      if (widget.manage && action == 'edit' &&
          (row['pending_draft'] is Map || row['draft_needs_server'] == true ||
              (row['cached'] == true && row['builtin_key'] == null && row['name'] is String))) {
        await _resumeOrLoadDraft(row, epoch);
        return;
      }
      if (row['classic_option'] case final Map option) {
        final classic = (widget.classicRequests ?? _classicRequests)!;
        final choices = await classic.authorizedOptions(fresh: true);
        final current = choices.where((item) => item['name'] == option['name'] &&
            isApprovedHrRequestType(item)).firstOrNull;
        if (current == null) {
          throw const ApiException(kind: ApiFailureKind.forbidden, message: 'این درخواست دیگر قابل ثبت نیست.');
        }
        if (!mounted || epoch != _consumerEpoch) return;
        FormMap? confirmed;
        await RequestScreenRegistry.openForm(context, classic, current,
            onConfirmed: widget.personalRequestPicker ? (result) => confirmed = result : null);
        if (mounted && epoch == _consumerEpoch && confirmed != null) {
          Navigator.pop(context, 'request:${confirmed!['name']}');
          return;
        }
        if (mounted) reload();
        return;
      }
      if (!widget.manage && row['specialized'] is String) {
        final current = formMap(await repository.call('get_form', {
          'name': row['name'], 'revision_name': row['revision'], 'manage': 0,
        }));
        if (current['specialized'] != row['specialized'] || current['company'] != widget.company ||
            current['revision'] != row['revision']) {
          throw const ApiException.protocol();
        }
        if (!mounted || epoch != _consumerEpoch) return;
        await openHrDocumentForm(context, widget.company, current['specialized'] as String,
            contractAction: row['contract_action'] as String?);
        if (mounted) reload();
        return;
      }
      final builtin = row['builtin_key'];
      if (action == 'remove_builtin') {
        if (!_canChangeFormStatus || builtin == null) return;
        if (!await formConfirm(context,
            'این قالب از فهرست شرکت حذف شود؟ اطلاعات ثبت‌شده و نسخه‌های قبلی حفظ می‌شوند.')) {
          return;
        }
        await repository.call('remove_builtin', {'company': widget.company, 'key': builtin});
        if (mounted) reload();
        return;
      }
      if (action == 'edit' || action == 'copy') {
        final data = builtin != null && action == 'edit'
            ? formMap(await repository.call('open_builtin', {
                'company': widget.company, 'key': builtin, 'manage': 1,
              }))
            : row['schema'] != null
            ? copyForm(row)
            : formMap(
                await repository.call('get_form', {
                  'name': row['name'],
                  'manage': 1,
                }),
              );
        final family = cachedHrTemplateFamily(effectiveCompany, data);
        if (family != null) {
          if (mounted) await _openHrDesign({...data, 'template_family': family});
        } else if (action == 'copy') {
          final schema = formMap(data['schema']);
          schema['title'] = '${schema['title']} (کپی)';
          if (mounted) {
            await editor({'schema': schema, 'client_id': newFormId()});
          }
        } else if (mounted) {
          await editor(data);
        }
      } else if (action == 'preview' || action == 'fill') {
        final data = formMap(
          builtin != null ? await repository.call('open_builtin', {
            'company': widget.company, 'key': builtin, 'manage': 0,
          }) : await repository.call('get_form', {
            'name': row['name'],
            'manage': action == 'fill' ? 0 : widget.manage ? 1 : 0,
          }),
        );
        if (!mounted || epoch != _consumerEpoch) {
          return;
        }
        if (widget.manage && data['template_family'] is String) {
          await _openHrDesign(data);
          return;
        }
        final submitted = await Navigator.push<String>(
          context,
          MaterialPageRoute<String>(
            builder: (_) => FormEntryPage(
              repository: repository,
              record: data,
              attendanceDate: widget.attendanceDate,
              previewOnly: action == 'preview' && widget.manage,
              returnEntryOnSubmit: widget.personalRequestPicker,
              trafficEntry: builtin == 'traffic_correction',
              salaryAdvance: builtin == 'salary_advance',
              employmentCertificate: builtin == 'employment_certificate',
              shiftChange: builtin == 'shift_change',
              settlement: builtin == 'settlement',
              training: builtin == 'training',
              equipment: builtin == 'equipment',
              periodKind: const {'mission', 'overtime'}.contains(builtin) ? builtin : null,
            ),
          ),
        );
        if (mounted && epoch == _consumerEpoch && widget.personalRequestPicker && submitted != null) {
          Navigator.pop(context, submitted);
          return;
        }
        if (mounted && (builtin != null || !widget.manage)) reload();
      } else if (action == 'versions') {
        final history = formMaps(
          await repository.call('get_history', {
            'name': row['name'],
          }),
        );
        if (!mounted) {
          return;
        }
        await formSheet<void>(
          context,
          'تاریخچه نسخه‌ها',
          (sheet, update) => Column(
            children: [
              if (history.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('تاریخچه‌ای برای این فرم ثبت نشده است.'),
                ),
              for (final r in history)
                ListTile(
                  title:
                      Text('نسخه ${toPersianDigits('${r['version'] ?? 1}')}'),
                  subtitle: Text(
                    '${formatJalaliDateTimeIso('${r['published_on']}')} · ${r['published_by'] ?? ''}\n${r['change_note'] ?? ''}',
                  ),
                ),
            ],
          ),
        );
      } else if (action == 'disable' || action == 'enable') {
        if (!await formConfirm(
          context,
          action == 'disable'
              ? 'فرم غیرفعال شود؟ ثبت‌های قبلی باقی می‌مانند.'
              : 'نسخه منتشرشده دوباره فعال شود؟',
        )) {
          return;
        }
        await repository.call('transition', {
          'name': row['name'],
          'action': action,
          'expected_version': row['draft_version'],
        });
      }
      if (mounted) {
        reload();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(offlineFailureMessage(e))));
      }
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _resumeOrLoadDraft(FormMap row, int epoch) async {
    final pending = row['draft_needs_server'] == true ? row :
        row['pending_draft'] is Map ? formMap(row['pending_draft']) : null;
    FormMap current;
    try {
      current = formMap(await repository.call('get_form', {'name': row['name'], 'manage': 1}));
      if (current['name'] != row['name'] ||
          (current['company'] != null && current['company'] != effectiveCompany)) {
        throw const ApiException.protocol();
      }
    } catch (error) {
      if ((!repository.unavailable(error) && repository.client.isAuthenticated) ||
          row['draft_needs_server'] == true) {
        rethrow;
      }
      current = {...row, 'cached': true};
    }
    if (!mounted || epoch != _consumerEpoch) return;
    final family = cachedHrTemplateFamily(effectiveCompany, current);
    if (family != null) {
      await _openHrDesign({...current, 'template_family': family});
      return;
    }
    if (pending == null) {
      await editor({...current, if (current['cached'] == true) 'draft_local_only': true});
      return;
    }
    final conflict = !sameFormDraftVersion(pending, current);
    final localOnly = conflict || current['cached'] == true;
    final resume = await formConfirm(context, conflict
        ? '$localFormConflictMessage پیش‌نویس دستگاه را باز می‌کنید؟'
        : localOnly
          ? 'نسخهٔ سرور در دسترس نیست. پیش‌نویس فقط روی دستگاه قابل ویرایش است. ادامه می‌دهید؟'
          : 'پیش‌نویس ذخیره‌نشده روی دستگاه وجود دارد. همان پیش‌نویس باز شود؟');
    if (resume && mounted && epoch == _consumerEpoch) {
      await editor({...pending, 'local': true, 'draft_local_only': localOnly,
        'draft_conflict': conflict});
    }
  }

  Future<void> entries() async {
    final entryKind = kind;
    final company = widget.company;
    final repo = repository;
    final epoch = _consumerEpoch;
    const length = 20;
    int start = 0;
    Future<({List<FormMap> rows, int total})> load(int offset) async {
      final response = await repo.callEnvelope('list_my_entries', {
        'company': company, 'kind': entryKind, 'limit_start': offset,
        'limit_page_length': length,
      });
      final meta = formMap(response['meta']);
      final total = meta['total'];
      if (meta['kind'] != entryKind || meta['limit_start'] != offset ||
          meta['limit_page_length'] != length || total is! int ||
          response['data'] is! List) {
        throw const ApiException(kind: ApiFailureKind.protocol,
          message: 'افزونهٔ سرور از فهرست ثبت‌ها با تفکیک نوع پشتیبانی نمی‌کند.');
      }
      if (!mounted || epoch != _consumerEpoch || company != widget.company) {
        throw const ApiException(kind: ApiFailureKind.unauthenticated,
          message: 'نشست یا دفتر تغییر کرده است. فهرست را دوباره باز کنید.');
      }
      return (rows: formMaps(response['data']), total: total);
    }

    Future<({List<FormMap> rows, int total})>? pending;
    await formSheet<void>(
      context,
      entryKind == 'Document' ? 'ثبت‌های سند من' : 'ثبت‌های درخواست من',
      (sheet, update) => FutureBuilder(
        future: pending ??= load(start),
        builder: (_, snapshot) {
          void go(int offset) => update(() {
            start = offset;
            pending = load(offset);
          });
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Column(children: [
              Text(offlineFailureMessage(snapshot.error!)),
              TextButton(onPressed: () => go(start), child: const Text('تلاش دوباره')),
            ]);
          }
          final page = snapshot.data!;
          return Column(children: [
            if (page.total == 0) Text(entryKind == 'Document'
                ? 'هنوز سندی در این دفتر ثبت نکرده‌اید.' : 'هنوز درخواستی در این دفتر ثبت نکرده‌اید.'),
            for (final entry in page.rows)
              ListTile(
                title: Text('${entry['subject']}'),
                subtitle: Text(
                  formatJalaliDateTimeIso('${entry['creation']}'),
                ),
                onTap: () async {
                  try {
                    final data = formMap(
                      await repo.call('get_entry', {
                        'name': entry['name'],
                      }),
                    );
                    if (!sheet.mounted || !mounted || epoch != _consumerEpoch ||
                        company != widget.company) {
                      return;
                    }
                    if (formMap(data['schema'])['kind'] != entryKind) {
                      throw const ApiException(kind: ApiFailureKind.protocol,
                        message: 'نوع این ثبت با فهرست فعلی سازگار نیست.');
                    }
                    if (const {'traffic_correction', 'salary_advance', 'employment_certificate', 'shift_change', 'settlement', 'training', 'equipment', 'mission', 'overtime'}
                        .contains(data['builtin_key'])) {
                      await Navigator.of(sheet).push<void>(MaterialPageRoute(
                        builder: (_) => TrafficRequestDetailsPage(
                          repository: repo,
                          entry: '${entry['name']}',
                          initialData: data,
                          salaryAdvance: data['builtin_key'] == 'salary_advance',
                          employmentCertificate: data['builtin_key'] == 'employment_certificate',
                          shiftChange: data['builtin_key'] == 'shift_change',
                          settlement: data['builtin_key'] == 'settlement',
                          training: data['builtin_key'] == 'training',
                          equipment: data['builtin_key'] == 'equipment',
                          periodKind: const {'mission', 'overtime'}.contains(data['builtin_key'])
                              ? '${data['builtin_key']}' : null,
                        ),
                      ));
                      return;
                    }
                    await formSheet<void>(
                      sheet,
                      '${data['subject']} — نسخه ${data['version']}',
                      (c, s) => Column(
                        children: [
                          if (entryKind == 'Document' && '${data['reference_name'] ?? ''}'.isNotEmpty)
                            Text('رکورد مرتبط: ${data['reference_name']}'),
                          if (data['current_native_values'] == true)
                            const Text(
                                'مقادیر فعلی سند اصلی با چیدمان نسخه زمان ثبت نمایش داده می‌شوند.'),
                          FormFieldsView(
                            schema: formMap(data['schema']),
                            values: formMap(data['values']),
                            repository: repo,
                            enabled: false,
                            snapshot: true,
                            onChanged: (_) {},
                          ),
                        ],
                      ),
                    );
                  } catch (e) {
                    if (sheet.mounted) {
                      ScaffoldMessenger.of(sheet).showSnackBar(
                        SnackBar(content: Text(offlineFailureMessage(e))),
                      );
                    }
                  }
                },
              ),
            if (page.total > length || start > 0) ...[
              Text('${toPersianDigits(page.total)} ثبت'),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                TextButton(onPressed: start > 0 ? () => go(start - length) : null,
                    child: const Text('صفحهٔ قبل')),
                TextButton(onPressed: start + length < page.total ? () => go(start + length) : null,
                    child: const Text('صفحهٔ بعد')),
              ]),
            ],
          ]);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.manage) {
      return FutureBuilder<Map<String, ({bool allowed, List<FormMap> rows})>>(
        future: catalog,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return _consumerState(const CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _consumerState(Column(mainAxisSize: MainAxisSize.min, children: [
              Text(failureMessage(snapshot.error), textAlign: TextAlign.center),
              TextButton(onPressed: reload, child: const Text('تلاش مجدد')),
            ]));
          }
          final available = snapshot.data!.entries.where((item) => item.value.allowed).map((item) => item.key).toList();
          if (available.isEmpty) {
            return _consumerState(Column(mainAxisSize: MainAxisSize.min, children: [
              Text(widget.fixedKind && widget.initialKind == 'Request'
                  ? 'در حال حاضر فرمی برای ثبت در دسترس نیست.'
                  : 'شما مجوز ثبت فرم در این بخش را ندارید.', textAlign: TextAlign.center),
              if (!widget.personalRequestPicker)
                TextButton(onPressed: entries, child: const Text('مشاهده ثبت‌های من')),
            ]));
          }
          if (!available.contains(kind)) kind = available.first;
          return _buildContent(context, available: available, consumerRows: snapshot.data![kind]!.rows);
        },
      );
    }
    return FutureBuilder<Capabilities>(
      future: _capabilities,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (!snapshot.data!.canManageForms) {
          return const AccessDeniedScaffold();
        }
        _canChangeFormStatus = snapshot.data!.canChangeFormStatus;
        return _buildContent(context, caps: snapshot.data);
      },
    );
  }

  Widget _consumerState(Widget content) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: AsoudColors.background,
      appBar: _header(),
      body: Center(child: Padding(padding: const EdgeInsets.all(20), child: content)),
    ),
  );

  AsoudHeader _header() => AsoudHeader(
    title: widget.manage ? 'مدیریت فرم‌ها' : 'فرم‌های قابل ثبت',
    subtitle: effectiveCompany,
    action: IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: 'بازخوانی'),
  );

  static String _searchKey(Object? value) => toLatinDigits('${value ?? ''}')
      .replaceAll(RegExp('[يى]'), 'ی').replaceAll('ك', 'ک').replaceAll('ـ', '')
      .replaceAll('\u200c', ' ').toLowerCase();

  static String _moduleKey(FormMap row) {
    final key = '${formMap(row['schema'])['module'] ?? row['module_key'] ?? ''}';
    return key == 'Selling' ? 'Sales' : key;
  }

  static String _moduleLabel(String key) => key == 'Admin' ? 'اداری'
      : key == 'Purchase' ? 'خرید' : formModules[key] ?? key;

  Widget _bulkExcelEntry() => FutureBuilder<List<FormMap>>(
    future: rows,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done ||
          snapshot.hasError || !repository.bulkExcelAvailable) {
        return const SizedBox.shrink();
      }
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          icon: const Icon(Icons.table_view_outlined),
          label: const Text('مدیریت گروهی فرم‌ها'),
          onPressed: () async {
            final client = context.read<FrappeApiClient>();
            final caps = await _capabilities;
            if (!context.mounted) return;
            await Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => FormExcelPage(
                repository: FormExcelRepository(client, effectiveCompany),
                // Hiring orders have a dedicated editor, outside this workbook format.
                canDesignHr: caps.canManageContractTemplates ||
                    caps.canManageCertificateTemplates ||
                    caps.canManageIntroductionTemplates ||
                    caps.canManageSalaryTemplates,
              )),
            );
            if (mounted) reload();
          },
        ),
      );
    },
  );

  Widget _buildContent(BuildContext context, {Capabilities? caps,
      List<String> available = const [], List<FormMap>? consumerRows}) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: widget.manage ? null : AsoudColors.background,
          appBar: _header(),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!widget.manage && available.length == 1)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(color: AsoudColors.surface,
                      borderRadius: BorderRadius.circular(14), border: Border.all(color: AsoudColors.border)),
                  child: Text(kind == 'Request' ? 'فرم‌های درخواست' : 'فرم‌های سند',
                    textAlign: TextAlign.center, style: const TextStyle(
                      color: AsoudColors.primary, fontWeight: FontWeight.w700)),
                )
              else if (!widget.fixedKind)
                AsoudSegmentedControl<String>(
                  value: kind,
                  options: const [
                    AsoudSegmentedOption(value: 'Request', label: 'درخواست‌ها'),
                    AsoudSegmentedOption(value: 'Document', label: 'سندها'),
                  ],
                  onChanged: (v) {
                    if (widget.manage) {
                      kind = v;
                      reload();
                    } else {
                      setState(() {
                        kind = v;
                        _clearConsumerFilters();
                      });
                    }
                  },
                ),
              const SizedBox(height: 12),
              if (widget.manage && (kind == 'Request' || kind == 'Document') &&
                  context.read<FrappeApiClient>().isAuthenticated)
                _bulkExcelEntry(),
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'جست‌وجوی قالب فرم...',
                  prefixIcon: const Icon(Icons.search),
                  filled: widget.manage ? null : true,
                  fillColor: widget.manage ? null : AsoudColors.surface,
                  border: widget.manage ? null : OutlineInputBorder(borderRadius: BorderRadius.circular(30)),
                  enabledBorder: widget.manage ? null : OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                      borderSide: const BorderSide(color: AsoudColors.border)),
                  suffixIcon: query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => query = '');
                          },
                        )
                      : null,
                ),
                onChanged: (v) => setState(() => query = v.trim()),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'ماژول‌ها',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () =>
                        setState(() => expandedModules = !expandedModules),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            expandedModules ? 'نمایش کمتر' : 'نمایش همه',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF1E88E5),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Icon(
                            expandedModules
                                ? Icons.expand_less
                                : Icons.expand_more,
                            size: 18,
                            color: const Color(0xFF1E88E5),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) {
                  final baseItems = [
                    ('', 'همه'),
                    ('HR', 'منابع انسانی'),
                    ('Finance', 'مالی'),
                    ('Sales', 'فروش'),
                    ('Stock', 'انبار'),
                    if (!widget.manage) ('Admin', 'اداری') else ('Purchase', 'اداری'),
                  ];
                  final expandedList = widget.manage ? [
                    ('Manufacturing', 'تولید'),
                    ('Projects', 'پروژه‌ها'),
                    ('IT', 'فناوری اطلاعات'),
                    ('General', 'عمومی'),
                  ] : [
                    for (final m in ({for (final row in consumerRows ?? const <FormMap>[]) _moduleKey(row)}
                        .where((m) => !baseItems.any((base) => base.$1 == m)).toList()..sort()))
                      (m, _moduleLabel(m)),
                  ];
                  final moduleItems = [
                    ...baseItems,
                    if (expandedModules)
                      ...expandedList
                    else if (module.isNotEmpty &&
                        !baseItems.any((m) => m.$1 == module))
                      (module, formModules[module] ?? module),
                  ];
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 1.25,
                    ),
                    itemCount: moduleItems.length,
                    itemBuilder: (context, index) {
                      final item = moduleItems[index];
                      final isSelected = module == item.$1;
                      final visual = _moduleVisuals[item.$1] ??
                          (
                            Icons.category_outlined,
                            const Color(0xFF1E88E5),
                            const Color(0xFFF1F5F9)
                          );
                      return InkWell(
                        onTap: () => setState(() => module =
                            isSelected && item.$1.isNotEmpty ? '' : item.$1),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          decoration: BoxDecoration(
                            color: visual.$3,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? const Color(0xFF1E88E5)
                                  : const Color(0xFFE2E8F0),
                              width: isSelected ? 1.5 : 1,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(visual.$1, size: 22, color: visual.$2),
                              const SizedBox(height: 6),
                              Text(
                                item.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                  color: const Color(0xFF1E293B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
              SizedBox(height: widget.manage ? 18 : 8),
              FutureBuilder<List<FormMap>>(
                key: widget.manage ? null : ValueKey(kind),
                future: widget.manage ? rows : null,
                initialData: consumerRows,
                builder: (context, snapshot) {
                  final designsByFamily = kind == 'Document' && caps != null
                      ? {for (final design in hrDocumentDesigns(
                          effectiveCompany, caps, context.read<FrappeApiClient>()))
                          design.family: design}
                      : const <String, HrDocumentDesign>{};
                  final serverRows = snapshot.data ?? const <FormMap>[];
                  final persistedFamilies = serverRows.map((row) => row['template_family']).toSet();
                  final designs = kind == 'Document' &&
                          caps != null &&
                          status.isEmpty &&
                          (module.isEmpty || module == 'HR')
                      ? designsByFamily.values.where((design) =>
                          !persistedFamilies.contains(design.family) &&
                          design.title.contains(query)).toList()
                      : const <HrDocumentDesign>[];
                  if (snapshot.hasError && designs.isEmpty) {
                    return Column(
                      children: [
                        Text(offlineFailureMessage(snapshot.error!)),
                        if (!widget.personalRequestPicker)
                          const Text(
                            'بخش نسخه‌دار نیازمند نصب نسخه جدید افزونه سرور است.',
                          ),
                        TextButton(
                          onPressed: reload,
                          child: const Text('تلاش مجدد'),
                        ),
                      ],
                    );
                  }
                  if (!snapshot.hasData && designs.isEmpty) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final filtered = serverRows.where((r) {
                    final s = formMap(r['schema']);
                    final title = '${s['title'] ?? r['title'] ?? ''}';
                    if (!widget.manage) {
                      final key = _moduleKey(r);
                      final text = _searchKey('$title ${_moduleLabel(key)} $key ${s['description'] ?? r['description'] ?? ''}');
                      return (module.isEmpty || module == key) &&
                          _searchKey(query).split(RegExp(r'\s+')).every(text.contains);
                    }
                    final design = designsByFamily[r['template_family']];
                    if (r['template_family'] != null && design == null) return false;
                    final rowModule = r['template_family'] is String ? 'HR' : (s['module'] ?? r['module_key']);
                    return (title.contains(query) || (design?.title.contains(query) ?? false)) &&
                        (module.isEmpty ||
                            rowModule == module) &&
                        (status.isEmpty || (r['status'] ?? 'Draft') == status);
                  }).toList();
                  return Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              kind == 'Request'
                                  ? 'قالب فرم‌های درخواست'
                                  : 'قالب فرم‌های سند',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${toPersianDigits('${filtered.length + designs.length}')} مورد',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (filtered.isEmpty && designs.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(children: [
                            Text(widget.manage ? 'فرمی با این فیلتر پیدا نشد.'
                              : query.isNotEmpty ? 'فرمی مطابق جست‌وجوی شما یافت نشد.'
                              : module.isNotEmpty ? 'فرم قابل ثبتی در این ماژول وجود ندارد.'
                              : kind == 'Request' ? 'در حال حاضر فرمی برای ثبت در دسترس نیست.'
                              : 'در حال حاضر فرم قابل ثبتی برای شما وجود ندارد.'),
                            if (!widget.manage && (query.isNotEmpty || module.isNotEmpty))
                              TextButton(onPressed: () => setState(_clearConsumerFilters),
                                child: const Text('نمایش همهٔ فرم‌ها')),
                          ]),
                        ),
                      for (final design in designs) ...[
                        _buildTemplateCard(
                          {'title': design.title, 'module_key': 'HR'},
                          openDesign: () => action('edit', {'template_family': design.family}),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (snapshot.hasError)
                        TextButton(
                          onPressed: reload,
                          child: Text('${offlineFailureMessage(snapshot.error!)} — تلاش مجدد'),
                        )
                      else if (!snapshot.hasData)
                        const Center(child: CircularProgressIndicator()),
                      for (final row in filtered) ...[
                        _buildTemplateCard(row,
                          openDesign: widget.manage && (row['template_family'] is String ||
                              row['draft_needs_server'] == true)
                              ? () => action('edit', row) : null),
                        const SizedBox(height: 10),
                      ],
                    ],
                  );
                },
              ),
              if (!widget.manage && !widget.personalRequestPicker)
                TextButton(
                  onPressed: entries,
                  child: const Text('مشاهده ثبت‌های من'),
                ),
            ],
          ),
          bottomNavigationBar: widget.manage
              ? AsoudBottomActions(
                  primaryLabel: '+ ایجاد فرم جدید',
                  onPrimary: create,
                )
              : null,
        ),
      );

  static const _moduleVisuals = <String, (IconData, Color, Color)>{
    '': (Icons.grid_view_rounded, Color(0xFF1E88E5), Color(0xFFEFF6FF)),
    'HR': (Icons.people_outline_rounded, Color(0xFF2E7D32), Color(0xFFE8F8F0)),
    'Finance': (
      Icons.account_balance_wallet_outlined,
      Color(0xFFF57F17),
      Color(0xFFFFF8E1)
    ),
    'Sales': (
      Icons.shopping_bag_outlined,
      Color(0xFF7B1FA2),
      Color(0xFFF3E5F5)
    ),
    'Stock': (Icons.inventory_2_outlined, Color(0xFF00796B), Color(0xFFE0F7FA)),
    'Admin': (Icons.business_center_outlined, Color(0xFFC2185B), Color(0xFFFFEBEE)),
    'Purchase': (
      Icons.business_center_outlined,
      Color(0xFFC2185B),
      Color(0xFFFFEBEE)
    ),
    'Manufacturing': (
      Icons.precision_manufacturing_outlined,
      Color(0xFF455A64),
      Color(0xFFECEFF1)
    ),
    'Projects': (
      Icons.assignment_outlined,
      Color(0xFF512DA8),
      Color(0xFFEDE7F6)
    ),
    'IT': (Icons.computer_outlined, Color(0xFF0288D1), Color(0xFFE1F5FE)),
    'General': (
      Icons.dashboard_customize_outlined,
      Color(0xFF546E7A),
      Color(0xFFECEFF1)
    ),
  };

  static const _iconMap = <String, IconData>{
    'clipboard': Icons.assignment_outlined,
    'calendar': Icons.calendar_today_outlined,
    'clock': Icons.access_time_outlined,
    'users': Icons.people_outline_rounded,
    'cart': Icons.shopping_cart_outlined,
    'wallet': Icons.account_balance_wallet_outlined,
    'box': Icons.inventory_2_outlined,
    'briefcase': Icons.business_center_outlined,
    'document': Icons.description_outlined,
    'truck': Icons.local_shipping_outlined,
    'wrench': Icons.build_outlined,
    'building': Icons.business_outlined,
    'laptop': Icons.laptop_outlined,
    'phone': Icons.phone_android_outlined,
    'receipt': Icons.receipt_long_outlined,
    'credit_card': Icons.credit_card_outlined,
    'security': Icons.security_outlined,
    'help': Icons.help_outline_rounded,
  };

  static Color? _parseHexColor(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      return Color(int.parse('FF$cleaned', radix: 16));
    } else if (cleaned.length == 8) {
      return Color(int.parse(cleaned, radix: 16));
    }
    return null;
  }

  Widget _buildTemplateCard(FormMap row, {VoidCallback? openDesign}) {
    final description = '${formMap(row['schema'])['description'] ?? row['description'] ?? ''}'.trim();
    final s = formMap(row['schema']);
    final title = '${s['title'] ?? row['title'] ?? 'پیش‌نویس'}';
    final modKey = row['template_family'] is String
        ? 'HR' : '${s['module'] ?? row['module_key'] ?? 'General'}';
    final visual = _moduleVisuals[modKey] ??
        (
          Icons.description_outlined,
          const Color(0xFF10B981),
          const Color(0xFFE8F5E9)
        );
    final customIcon = s['icon'] != null ? _iconMap[s['icon']] : null;
    final customColor = _parseHexColor(s['color']?.toString());
    final cardIcon = customIcon ?? visual.$1;
    final cardIconColor = customColor ?? visual.$2;
    final cardIconBg =
        customColor != null ? customColor.withValues(alpha: 0.12) : visual.$3;
    final status = '${row['status'] ?? 'Draft'}';

    String statusText;
    Color statusBg;
    Color statusColor;

    if (row['local'] == true) {
      statusText = 'پیش‌نویس دستگاه';
      statusBg = const Color(0xFFF1F5F9);
      statusColor = const Color(0xFF64748B);
    } else if (status == 'Published') {
      statusText = 'فعال';
      statusBg = const Color(0xFFE8F8F0);
      statusColor = const Color(0xFF2E7D32);
    } else if (status == 'Inactive') {
      statusText = 'غیرفعال';
      statusBg = const Color(0xFFFFEBEE);
      statusColor = const Color(0xFFC62828);
    } else if (status == 'Pending') {
      statusText = 'در انتظار';
      statusBg = const Color(0xFFFFF8E1);
      statusColor = const Color(0xFFF57F17);
    } else {
      statusText = 'پیش‌نویس';
      statusBg = const Color(0xFFF1F5F9);
      statusColor = const Color(0xFF475569);
    }

    return InkWell(
      onTap: _acting ? null : openDesign ?? () => action(
          row['builtin_key'] != null
              ? 'fill' : widget.manage ? 'edit' : 'preview', row),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: cardIconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(cardIcon, size: 22, color: cardIconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: widget.manage ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.manage ? formModules[modKey] ?? modKey : _moduleLabel(_moduleKey(row)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[600],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (openDesign == null && widget.manage) Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: statusBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          statusText,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: statusColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (widget.manage && row['pending_draft'] is Map)
                    Text(row['draft_conflict'] == true
                        ? 'تعارض با پیش‌نویس دستگاه' : 'پیش‌نویس جداگانه روی دستگاه',
                        style: const TextStyle(color: AsoudColors.muted, fontSize: 11)),
                  if (widget.manage && row['cached'] == true)
                    const Text('نسخهٔ کش‌شده؛ سرور در دسترس نیست',
                        style: TextStyle(color: AsoudColors.muted, fontSize: 11)),
                  if (!widget.manage && description.isNotEmpty)
                    Text(description,
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AsoudColors.muted, fontSize: 11)),
                ],
              ),
            ),
            if (widget.manage && kind == 'Request')
              IconButton(
                tooltip: 'ویرایش قالب درخواست',
                onPressed: _acting ? null : () => action('edit', row),
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
            if (openDesign != null)
              IconButton(
                tooltip: 'ویرایش قالب',
                onPressed: _acting ? null : openDesign,
                icon: const Icon(Icons.edit_outlined),
              )
            else if (widget.manage)
              PopupMenuButton<String>(
                enabled: !_acting,
                icon: const Icon(Icons.more_vert,
                    color: Color(0xFF64748B), size: 20),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onSelected: (v) => action(v, row),
                itemBuilder: (_) => [
                  if (row['builtin_key'] != null && _canChangeFormStatus)
                    const PopupMenuItem(value: 'remove_builtin', child: Text('حذف از فهرست شرکت')),
                  const PopupMenuItem(
                    value: 'edit',
                    child: Text('ویرایش / نسخه جدید'),
                  ),
                  const PopupMenuItem(
                    value: 'copy',
                    child: Text('ایجاد نسخه مشابه'),
                  ),
                  if (row['name'] != null) ...[
                    if (row['builtin_pending'] != true) const PopupMenuItem(
                      value: 'versions',
                      child: Text('نسخه‌ها'),
                    ),
                    const PopupMenuItem(
                      value: 'preview',
                      child: Text('پیش‌نمایش'),
                    ),
                    if (_canChangeFormStatus && row['builtin_key'] == null) PopupMenuItem(
                      value: row['disabled'] == 1 ? 'enable' : 'disable',
                      child: Text(
                        row['disabled'] == 1 ? 'فعال‌سازی' : 'غیرفعال‌سازی',
                      ),
                    ),
                  ],
                ],
              )
            else
              const Icon(Icons.chevron_left, color: Color(0xFF94A3B8)),
          ],
        ),
      ),
    );
  }
}

class FormEntryPage extends StatefulWidget {
  const FormEntryPage({
    required this.repository,
    required this.record,
    this.previewOnly = false,
    this.returnEntryOnSubmit = false,
    this.trafficEntry = false,
    this.salaryAdvance = false,
    this.employmentCertificate = false,
    this.shiftChange = false,
    this.settlement = false,
    this.training = false,
    this.equipment = false,
    this.periodKind,
    this.attendanceDate,
    super.key,
  });
  final FormRepository repository;
  final FormMap record;
  final bool previewOnly;
  final bool returnEntryOnSubmit;
  final bool trafficEntry;
  final bool salaryAdvance;
  final bool employmentCertificate;
  final bool shiftChange;
  final bool settlement;
  final bool training;
  final bool equipment;
  final String? periodKind;
  final String? attendanceDate;
  @override
  State<FormEntryPage> createState() => _FormEntryPageState();
}

class _FormEntryPageState extends State<FormEntryPage> {
  bool get _hrCompact => widget.trafficEntry || widget.salaryAdvance ||
      widget.employmentCertificate || widget.shiftChange || widget.settlement || widget.training ||
      widget.equipment || widget.periodKind != null;
  String get _hrRequestTitle => widget.periodKind == 'mission' ? 'درخواست مأموریت'
      : widget.periodKind == 'overtime' ? 'درخواست اضافه‌کار'
      : widget.equipment ? 'درخواست تجهیزات'
      : widget.training ? 'درخواست آموزش'
      : widget.settlement ? 'درخواست تسویه‌حساب'
      : widget.shiftChange ? 'درخواست تغییر شیفت'
      : widget.employmentCertificate
      ? 'درخواست گواهی اشتغال به کار'
      : widget.salaryAdvance ? 'درخواست مساعده' : 'درخواست اصلاح تردد';
  final key = GlobalKey<FormState>();
  FormMap values = {};
  String subject = '', requestKey = newFormId();
  String? error;
  bool busy = false;
  bool reviewing = false;
  bool restoring = true;
  final subjectController = TextEditingController();
  @override
  void initState() {
    super.initState();
    restore();
  }

  @override
  void dispose() {
    subjectController.dispose();
    super.dispose();
  }

  Future<void> restore() async {
    try {
      final draft = widget.previewOnly
          ? null
          : await widget.repository.entryDraft('${widget.record['name']}');
      if (!mounted) {
        return;
      }
      if (draft != null) {
        if (draft['revision'] != widget.record['revision']) {
          error =
              'نسخه فرم از زمان ذخیره پیش‌نویس تغییر کرده است. پیش‌نویس قبلی حفظ شده و خودکار به نسخه جدید منتقل نمی‌شود.';
        } else {
          values = formMap(draft['values']);
          subject = '${draft['subject'] ?? ''}';
          subjectController.text = subject;
          requestKey = '${draft['request_key']}';
        }
      } else if (widget.attendanceDate != null) {
        // Only editable mapped date fields of a new form are prefilled. The
        // server still resolves the applicant and validates the submitted range.
        for (final section in formMaps(_schema['sections'])) {
          for (final field in formMaps(section['fields'])) {
            final builtinDate = widget.trafficEntry && field['key'] == 'attendance_date' ||
                widget.periodKind == 'overtime' && field['key'] == 'work_date' ||
                widget.periodKind == 'mission' && const {'from_date', 'to_date'}.contains(field['key']);
            if (field['type'] == 'Date' && field['readonly'] != true &&
                (builtinDate || const {'date', 'work_date', 'from_date', 'to_date'}.contains(field['execution_key']))) {
              values['${field['key']}'] = widget.attendanceDate;
            }
          }
        }
      }
    } catch (e) {
      error = offlineFailureMessage(e);
    } finally {
      if (mounted) {
        if (_hrCompact && subject.trim().length < 3) {
          subject = ('${formMap(widget.record['schema'])['title'] ?? ''}').trim();
          if (subject.length < 3) {
            subject = _hrRequestTitle;
          }
          if (subject.length > 140) subject = subject.substring(0, 140);
        }
        setState(() => restoring = false);
        final day = values['attendance_date'];
        if (widget.trafficEntry && !widget.previewOnly && day is String && day.isNotEmpty) {
          _loadAttendance(day);
        }
      }
    }
  }

  Future<void> saveLocal() async {
    if (widget.previewOnly) {
      return;
    }
    try {
      await widget.repository.saveEntryDraft('${widget.record['name']}', {
        'revision': widget.record['revision'],
        'subject': subject,
        'values': values,
        'request_key': requestKey
      });
      if (mounted) {
        setState(() =>
            error = 'پیش‌نویس روی دستگاه ذخیره شد؛ ثبت قطعی انجام نشده است.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = offlineFailureMessage(e));
      }
    }
  }

  FormMap get _schema => formMap(widget.record['schema']);
  bool get _request => _schema['kind'] == 'Request' || _hrCompact;
  FormMap? _attendance;
  String? _attendanceError;
  bool _attendanceLoading = false;
  String _attendanceDay = '';
  int _attendanceToken = 0;

  void _changed(FormMap updated) {
    setState(() => values = updated);
    if (widget.trafficEntry && !widget.previewOnly) {
      final day = '${updated['attendance_date'] ?? ''}';
      if (day != _attendanceDay) _loadAttendance(day);
    }
  }

  Future<void> _loadAttendance(String day) async {
    final token = ++_attendanceToken;
    setState(() {
      _attendanceDay = day;
      _attendance = null;
      _attendanceError = null;
      _attendanceLoading = day.isNotEmpty;
    });
    if (day.isEmpty) return;
    try {
      final response = formMap(await widget.repository.call('get_validation', {
        'company': widget.repository.company,
        'form': widget.record['name'],
        'revision_name': widget.record['revision'],
        'attendance_date': day,
      }));
      if (mounted && token == _attendanceToken) {
        setState(() => _attendance = formMap(response['attendance']));
      }
    } catch (failure) {
      if (mounted && token == _attendanceToken) {
        setState(() => _attendanceError = offlineFailureMessage(failure));
      }
    } finally {
      if (mounted && token == _attendanceToken) {
        setState(() => _attendanceLoading = false);
      }
    }
  }

  Widget? _attendanceNotice() {
    if (_attendanceDay.isEmpty) return null;
    if (_attendanceLoading) return const Text('در حال دریافت تردد ثبت‌شده…');
    if (_attendanceError case final error?) {
      return TextButton(onPressed: () => _loadAttendance(_attendanceDay),
          child: Text('$error — تلاش دوباره'));
    }
    final row = _attendance;
    if (row == null || row['has_records'] is! bool) return null;
    final shift = '${row['shift'] ?? ''}';
    return Text(row['has_records'] == true
        ? 'ورود: ${row['in_time'] == '' ? 'ثبت نشده' : row['in_time']} · '
          'خروج: ${row['out_time'] == '' ? 'ثبت نشده' : row['out_time']}'
          '${shift.isEmpty ? '' : '\nشیفت: $shift'}'
        : 'برای این تاریخ سابقهٔ تردد ثبت نشده است.'
          '${shift.isEmpty ? '' : '\nشیفت: $shift'}');
  }

  Future<FormMap> _preflight(FormMap payload) async {
    final result = formMap(await widget.repository.call('get_validation', {
      ...payload, 'form': payload['name'], 'company': widget.repository.company,
    }..remove('name')));
    if (result['valid'] != true && result['confirmed'] == null) {
      throw const ApiException(kind: ApiFailureKind.protocol, code: 'INVALID_RESPONSE',
          message: 'نسخهٔ افزونهٔ سرور از بازبینی پیش از ارسال پشتیبانی نمی‌کند.');
    }
    return result;
  }

  Future<FormMap> _send(FormMap payload) async {
    await widget.repository.saveEntryDraft('${widget.record['name']}', {
      'revision': widget.record['revision'], 'subject': subject,
      'values': values, 'request_key': requestKey,
    });
    final result = formMap(await widget.repository.call('submit_form', payload));
    if ('${result['name'] ?? ''}'.trim().isEmpty) {
      throw const ApiException(kind: ApiFailureKind.protocol, code: 'INVALID_RESPONSE',
          message: 'نتیجهٔ ثبت مشخص نیست؛ برای بررسی، همین درخواست را دوباره پیگیری کنید.');
    }
    return result;
  }

  bool _uncertain(Object error) => error is TimeoutException ||
      error is ApiException && const {ApiFailureKind.network, ApiFailureKind.timeout,
        ApiFailureKind.server, ApiFailureKind.protocol}.contains(error.kind);

  Future<void> submit() async {
    if (!widget.previewOnly && widget.record['explicit_access'] == true && widget.record['can_submit'] != true) {
      setState(() => error = 'مجوز ارسال این فرم به شما واگذار نشده است.');
      return;
    }
    if (busy || reviewing || !(key.currentState?.validate() ?? false)) return;
    if (widget.previewOnly) {
      setState(() => error = 'بررسی محلی انجام شد؛ در پیش‌نمایش اطلاعات ثبت نمی‌شوند.');
      return;
    }
    final payload = <String, dynamic>{
      'name': widget.record['name'], 'revision_name': widget.record['revision'],
      'subject': subject, 'values': evaluatedValues(_schema, values), 'request_key': requestKey,
    };
    setState(() {
      reviewing = true;
      error = null;
    });
    try {
      FormMap? result;
      if (_request) {
        final metadata = await _preflight(payload);
        if (!mounted) return;
        result = metadata['confirmed'] == null ? await _reviewEntry(metadata, payload)
            : {'name': metadata['confirmed']};
      } else {
        setState(() => busy = true);
        result = await _send(payload);
      }
      if (!mounted || result == null) return;
      await _finish(result);
    } catch (failure) {
      if (mounted) setState(() => error = offlineFailureMessage(failure));
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          reviewing = false;
        });
      }
    }
  }

  Future<void> _finish(FormMap result) async {
    final entry = '${result['name']}';
    try {
      await widget.repository.discardEntryDraft('${widget.record['name']}');
    } catch (_) {
      // The server already acknowledged the entry. Local cleanup must not
      // turn that acknowledgement into a misleading registration failure.
    }
    if (!mounted) return;
    if (widget.returnEntryOnSubmit) {
      Navigator.pop(context, entry);
      return;
    }
    if (_hrCompact) {
      Navigator.of(context).pushReplacement<void, void>(MaterialPageRoute(
        builder: (_) => TrafficRequestDetailsPage(
          repository: widget.repository, entry: entry,
          instanceHint: result['workflow_instance'] as String?,
          salaryAdvance: widget.salaryAdvance, employmentCertificate: widget.employmentCertificate,
          shiftChange: widget.shiftChange, settlement: widget.settlement, training: widget.training,
          equipment: widget.equipment, periodKind: widget.periodKind,
        ),
      )).ignore();
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ثبت شد'),
        content: Text(_request ? 'درخواست در سرور ذخیره شد.'
            : 'شماره ثبت: $entry${result['reference_name'] != null && result['reference_name'] != '' ? '\nرکورد مرتبط: ${result['reference_name']}' : ''}'),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('بستن'))],
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  Future<FormMap?> _reviewEntry(FormMap metadata, FormMap payload) {
    final checked = formMap(metadata['values']);
    final labels = formMap(metadata['labels']);
    final applicant = formMap(metadata['applicant']);
    final title = '${_schema['title'] ?? _hrRequestTitle}';
    final rows = <ReviewLine>[
      (label: 'متقاضی', value: '${applicant['employee_name'] ?? ''}'.trim().isEmpty
          ? 'اطلاعات متقاضی در این دفتر ثبت نشده است' : '${applicant['employee_name']}'),
      if ('${applicant['department'] ?? ''}'.isNotEmpty)
        (label: 'واحد سازمانی', value: '${applicant['department']}'),
      if ('${applicant['designation'] ?? ''}'.isNotEmpty)
        (label: 'سمت سازمانی', value: '${applicant['designation']}'),
      if (!_hrCompact) (label: 'عنوان ثبت', value: subject),
    ];
    final notes = <ReviewLine>[];

    String display(FormMap field, dynamic value) {
      switch (field['type']) {
        case 'Date': return formatJalaliIso('$value');
        case 'DateTime': return formatJalaliDateTimeIso('$value');
        case 'Time': return toPersianDigits('$value');
        case 'Boolean' || 'Checkbox': return value == true ? 'بله' : 'خیر';
        case 'Money': return salaryAdvanceAmount(value, widget.record['currency']);
        case 'Integer' || 'Decimal' || 'Rating' || 'Formula':
          return toPersianDigits('$value');
        case 'Select' || 'MultiSelect':
          final options = {for (final item in formMaps(field['options'])) item['id']: item['label']};
          return (value is List ? value : [value]).map((v) => '${options[v] ?? v}').join('، ');
        case 'Link':
          return '${formMap(labels[field['source']])[value] ?? value}';
        case 'Table':
          final columns = formMaps(field['columns']);
          return formMaps(value).map((row) => columns
              .where((col) => !isEmptyValue(row[col['key']]) &&
                  !const ['File', 'Image', 'Signature'].contains(col['type']))
              .map((col) => '${col['label']}: ${display(col, row[col['key']])}').join('، ')).join('\n');
        default: return '$value';
      }
    }

    for (final field in schemaFields(_schema)) {
      final id = '${field['key']}';
      final type = field['type'];
      final value = checked[id];
      if (const {'applicant_employee', 'applicant_department', 'applicant_position'}.contains(id) ||
          const ['Display', 'Schedule', 'File', 'Image', 'Signature'].contains(type) ||
          !formFlag(field, _schema, checked, 'visible') || isEmptyValue(value)) {
        continue;
      }
      final line = (label: '${field['label']}', value: display(field, value));
      (type == 'LongText' ? notes : rows).add(line);
      if (type == 'Time' && field['next_day_allowed'] == true) {
        final nextDay = checked['${id}__next_day'] == true;
        rows.add((label: 'روز بعد', value: nextDay ? 'بله' : 'خیر'));
        final day = DateTime.tryParse('${checked['attendance_date'] ?? ''}');
        if (nextDay && day != null) {
          final effective = DateTime(day.year, day.month, day.day + 1);
          rows.add((label: 'تاریخ مؤثر تردد', value: formatJalaliIso(effective.toIso8601String())));
        }
      }
    }
    var uncertain = false;
    return showRequestReview<FormMap>(context, title: 'بازبینی $title', rows: rows, notes: notes,
      attachments: formMap(metadata['attachments']).values.map((name) => '$name').toList(),
      send: () async {
        try {
          if (uncertain) {
            final status = await _preflight(payload);
            if (status['confirmed'] case final String entry) return {'name': entry};
          }
          return await _send(payload);
        } catch (failure) {
          uncertain = _uncertain(failure);
          if (uncertain) {
            throw const ApiException(kind: ApiFailureKind.network, code: 'REQUEST_IN_PROGRESS',
                message: 'نتیجهٔ ارسال هنوز مشخص نیست. در تلاش دوباره، ابتدا وضعیت همین ثبت بررسی می‌شود.');
          }
          rethrow;
        }
      });
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AsoudHeader(
            title: '${formMap(widget.record['schema'])['title']}',
            subtitle: widget.previewOnly
                ? 'پیش‌نمایش؛ بدون ثبت اطلاعات'
                : _hrCompact
                    ? 'منابع انسانی · درخواست'
                    : 'نسخه ${widget.record['version']}',
            action: _hrCompact && !widget.previewOnly
                ? IconButton(
                    tooltip: 'ذخیره پیش‌نویس روی دستگاه',
                    icon: const Icon(Icons.bookmark_border),
                    onPressed: busy || restoring || reviewing ? null : saveLocal,
                  )
                : null,
          ),
          body: restoring
              ? const Center(child: CircularProgressIndicator())
              : Form(
                  key: key,
                  child: ListView(
                    padding: EdgeInsets.all(_hrCompact ? 12 : 16),
                    children: [
                      if (error != null) Text(error!),
                      if (!_hrCompact) TextFormField(
                        controller: subjectController,
                        decoration:
                            const InputDecoration(labelText: 'عنوان ثبت *'),
                        onChanged: (v) => subject = v,
                        validator: (v) => (v ?? '').trim().length < 3
                            ? 'حداقل سه حرف وارد کنید.'
                            : null,
                      ),
                      FormFieldsView(
                        schema: formMap(widget.record['schema']),
                        values: values,
                        repository: widget.repository,
                        formName: widget.previewOnly
                            ? null
                            : '${widget.record['name']}',
                        enabled: !busy && !reviewing,
                        designerReview: widget.previewOnly,
                        trafficEntry: widget.trafficEntry,
                        salaryAdvance: widget.salaryAdvance,
                        employmentCertificate: widget.employmentCertificate,
                        shiftChange: widget.shiftChange,
                        settlement: widget.settlement,
                        training: widget.training,
                        equipment: widget.equipment,
                        periodKind: widget.periodKind,
                        currency: widget.record['currency'] as String?,
                        onChanged: _changed,
                        attendanceNotice: _attendanceNotice(),
                      ),
                      if (!widget.previewOnly && !_hrCompact)
                        TextButton(
                            onPressed: busy ? null : saveLocal,
                            child: const Text('ذخیره پیش‌نویس روی دستگاه')),
                    ],
                  ),
                ),
          bottomNavigationBar: AsoudBottomActions(
            primaryLabel: busy
                ? 'در حال ثبت…'
                : widget.previewOnly
                    ? 'بررسی فرم'
                    : _request ? 'بررسی و ادامه' : 'ثبت فرم',
            onPrimary: busy || restoring || reviewing ||
                    (!widget.previewOnly && widget.record['explicit_access'] == true && widget.record['can_submit'] != true)
                ? null : submit,
          ),
        ),
      );
}

Future<String?> pickModuleModal(BuildContext context, {String? current}) async {
  String? selected = current;
  return await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (sheetCtx) => StatefulBuilder(
      builder: (sheetCtx, setSheetState) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'انتخاب ماژول',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'برای ایجاد فرم جدید، ابتدا ماژول مربوطه را مشخص کنید.',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 14),
              for (final entry in formModules.entries) ...[
                InkWell(
                  onTap: () => setSheetState(() => selected = entry.key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Icon(
                          selected == entry.key
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          color: selected == entry.key
                              ? const Color(0xFF1E88E5)
                              : Colors.grey,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Text(entry.value, style: const TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                height: 44,
                child: FilledButton(
                  onPressed: selected == null
                      ? null
                      : () => Navigator.pop(sheetCtx, selected),
                  child: const Text('ادامه'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

List<FormMap> formPresets(String kind) {
  FormMap field(
    String key,
    String label,
    String type, [
    FormMap extra = const {},
  ]) =>
      {'key': key, 'label': label, 'type': type, ...extra};
  if (kind == 'Request') {
    return [
      hrTrafficCorrectionPreset(),
      employmentCertificatePreset(),
      hrShiftChangePreset(),
      hrTrainingPreset(),
      hrEquipmentPreset(),
      hrLeavePreset(),
      hrMissionPreset(),
      hrOvertimePreset(),
      for (final item in [
        (
          'درخواست عمومی',
          'General',
          'clipboard',
          '#1E88E5',
          'قالب پیش‌فرض برای ثبت انواع درخواست‌های عمومی سازمانی',
        ),
        (
          'درخواست تجهیزات',
          'IT',
          'laptop',
          '#0288D1',
          'قالب درخواست سخت‌افزار، تجهیزات شبکه و امکانات انفورماتیک',
        ),
        (
          'درخواست تنخواه',
          'Finance',
          'wallet',
          '#F57F17',
          'قالب ثبت تنخواه، هزینه‌های جاری و تسویه‌حساب مالی',
        ),
        (
          'درخواست خرید کالا',
          'Purchase',
          'cart',
          '#C2185B',
          'قالب ثبت نیاز و درخواست خرید کالا و تجهیزات',
        ),
      ])
        {
          ...blankSchema(kind),
          'title': item.$1,
          'module': item.$2,
          'icon': item.$3,
          'color': item.$4,
          'description': item.$5,
          'sections': [
            {
              'id': 'main',
              'title': 'اطلاعات درخواست',
              'fields': [
                field('description', 'شرح درخواست', 'LongText', {
                  'required': true,
                }),
                field('date', 'تاریخ موردنیاز', 'Date'),
                if (item.$2 == 'Purchase' || item.$2 == 'IT')
                  field('items', 'اقلام', 'Table', {
                    'max_rows': 100,
                    'columns': [
                      field('item', 'کالا', 'Link', {
                        'source': 'Item',
                        'required': true,
                      }),
                      field('qty', 'تعداد', 'Decimal', {
                        'min': 0.001,
                        'required': true,
                      }),
                    ],
                  }),
                if (item.$2 == 'Finance')
                  field('amount', 'مبلغ', 'Money', {
                    'min': 0,
                    'required': true,
                  }),
              ],
            },
          ],
        },
      hrSalaryAdvancePreset(),
      hrSettlementPreset(),
    ];
  }
  return [
    {
      ...blankSchema(kind),
      'title': 'درخواست کالا',
      'module': 'Purchase',
      'icon': 'box',
      'color': '#00796B',
      'description': 'سند درخواست و حواله انتقال کالا از انبار',
      'target': 'Material Request',
      'sections': [
        {
          'id': 'main',
          'title': 'اطلاعات سند',
          'fields': [
            field('purpose', 'نوع درخواست', 'Select', {
              'options': [
                'Purchase',
                'Material Transfer',
                'Material Issue',
                'Manufacture',
              ],
              'option_labels': {
                'Purchase': 'خرید',
                'Material Transfer': 'انتقال کالا',
                'Material Issue': 'مصرف کالا',
                'Manufacture': 'تولید'
              },
              'default': 'Purchase',
              'required': true,
              'native_key': 'material_request_type',
            }),
            field('required_date', 'تاریخ نیاز', 'Date', {
              'required': true,
              'native_key': 'schedule_date',
            }),
            field('items', 'اقلام', 'Table', {
              'native_key': 'items',
              'min_rows': 1,
              'max_rows': 100,
              'required': true,
              'columns': [
                field('item', 'کالا', 'Link', {
                  'source': 'Item',
                  'native_key': 'item_code',
                  'required': true,
                }),
                field('qty', 'تعداد', 'Decimal', {
                  'min': 0.001,
                  'native_key': 'qty',
                  'required': true,
                }),
                field('date', 'تاریخ نیاز', 'Date', {
                  'native_key': 'schedule_date',
                  'required': true,
                }),
              ],
            }),
          ],
        },
      ],
    },
    {
      ...blankSchema(kind),
      'title': 'سند حسابداری',
      'module': 'Finance',
      'icon': 'receipt',
      'color': '#F57F17',
      'description': 'سند ثبت دستی آرتیکل‌های حسابداری و اسناد مالی',
      'target': 'Journal Entry',
      'sections': [
        {
          'id': 'main',
          'title': 'اطلاعات سند',
          'fields': [
            field('date', 'تاریخ ثبت', 'Date', {
              'native_key': 'posting_date',
              'required': true,
            }),
            field('description', 'شرح', 'LongText', {
              'native_key': 'user_remark',
            }),
            field('accounts', 'آرتیکل‌ها', 'Table', {
              'native_key': 'accounts',
              'min_rows': 2,
              'max_rows': 100,
              'required': true,
              'columns': [
                field('account', 'حساب', 'Link', {
                  'source': 'Account',
                  'native_key': 'account',
                  'required': true,
                }),
                field('debit', 'بدهکار', 'Money', {
                  'native_key': 'debit_in_account_currency',
                  'min': 0,
                }),
                field('credit', 'بستانکار', 'Money', {
                  'native_key': 'credit_in_account_currency',
                  'min': 0,
                }),
              ],
            }),
          ],
        },
      ],
    },
  ];
}
