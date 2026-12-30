import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/offline/offline_sync_service.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/failure_message.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../../../core/widgets/states.dart';
import '../data/secretariat_registers.dart';
import '../data/secretariat_repository.dart';
import '../data/secretariat_workflows.dart';
import 'secretariat_coverage_page.dart';
import 'secretariat_form_widgets.dart';
import 'secretariat_members_page.dart';
import 'secretariat_registers_page.dart';
import 'secretariat_workflows_page.dart';
import 'secretariats_page.dart';

class SecretariatSettingsPage extends StatefulWidget {
  const SecretariatSettingsPage({
    required this.company,
    required this.repository,
    required this.currentOffice,
    this.initialId,
    this.syncService,
    super.key,
  });

  final String company;
  final SecretariatRepository repository;
  final ValueListenable<String> currentOffice;
  final String? initialId;
  final OfflineSyncService? syncService;

  @override
  State<SecretariatSettingsPage> createState() =>
      _SecretariatSettingsPageState();
}

class _SecretariatSettingsPageState extends State<SecretariatSettingsPage> {
  int _revision = 0;
  late String? _selected = widget.initialId;
  Future<SecretariatDetails>? _detail;
  late Future<List<SecretariatEntry>?> _entries = _load();

  bool get _inOffice => mounted && widget.currentOffice.value == widget.company;

  @override
  void initState() {
    super.initState();
    widget.currentOffice.addListener(_officeChanged);
  }

  void _officeChanged() {
    ++_revision;
    if (_inOffice) _refresh();
  }

  @override
  void dispose() {
    widget.currentOffice.removeListener(_officeChanged);
    super.dispose();
  }

  Future<List<SecretariatEntry>?> _load() async {
    final revision = ++_revision;
    var allowed = false;
    final entries = await loadActiveSecretariats(
        widget.repository, widget.company,
        onScope: (page) => allowed = page.canManageSettings,
        includeInactive: true,
        isCurrent: () => _inOffice && revision == _revision);
    if (entries == null || !_inOffice || revision != _revision) return null;
    if (!allowed) {
      _select(null);
      throw const ApiException(kind: ApiFailureKind.forbidden,
          message: 'اجازه مشاهده تنظیمات دبیرخانه را ندارید.');
    }
    final next = entries.any((row) => row.id == _selected)
        ? _selected
        : entries.length == 1
            ? entries.single.id
            : null;
    _select(next);
    return entries;
  }

  void _select(String? id) {
    _selected = id;
    final repository = widget.repository;
    _detail = id != null && repository is SecretariatDetailsRepository
        ? (repository as SecretariatDetailsRepository)
            .details(widget.company, id)
        : null;
  }

  void _refresh() {
    if (!_inOffice) return;
    setState(() {
      _detail = null;
      _entries = _load();
    });
  }

  Future<void> _open(Widget page) async {
    if (!_inOffice) return;
    final result = await Navigator.of(context).push<Object?>(MaterialPageRoute(
      builder: (context) =>
          Directionality(textDirection: TextDirection.rtl, child: page),
    ));
    if (!mounted || !_inOffice) return;
    if (page is SecretariatCoveragePage && result == 'saved') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('حوزه فعالیت با موفقیت به‌روزرسانی شد')));
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AsoudColors.background,
          appBar: const AsoudHeader(
            title: 'تنظیمات دبیرخانه',
            subtitle: 'آسود ERP',
            action: AsoudIconBox(
                icon: Icons.settings_outlined, color: AsoudColors.primary),
          ),
          body: ValueListenableBuilder<String>(
            valueListenable: widget.currentOffice,
            builder: (_, office, __) => office != widget.company
                ? const ErrorState(
                    failure:
                        'دفتر جاری تغییر کرده است. به صفحه دبیرخانه برگردید.')
                : FutureBuilder<List<SecretariatEntry>?>(
                    future: _entries,
                    builder: (_, state) {
                      final settled =
                          state.connectionState == ConnectionState.done;
                      final entries = settled ? state.data : null;
                      return FutureBuilder<SecretariatDetails>(
                        future: _detail,
                        builder: (_, detailState) {
                          final result = detailState.connectionState ==
                                  ConnectionState.done
                              ? detailState.data
                              : null;
                          final selected =
                              result?.entry.id == _selected ? result : null;
                          return SafeArea(
                              top: false,
                              child: ListView(
                                padding: const EdgeInsets.all(14),
                                children: [
                                  secretariatSection('دبیرخانه انتخاب‌شده',
                                      Icons.domain_outlined, AsoudColors.cyan, [
                                    if (!settled)
                                      const LinearProgressIndicator()
                                    else if (state.hasError) ...[
                                      Text(failureMessage(state.error)),
                                      if (failureCanRetry(state.error))
                                        TextButton(
                                            onPressed: _refresh,
                                            child: const Text('تلاش دوباره')),
                                    ] else if (entries?.isNotEmpty == true)
                                      DropdownButtonFormField<String>(
                                        key: ValueKey(_selected),
                                        initialValue: _selected,
                                        isExpanded: true,
                                        hint: const Text('انتخاب دبیرخانه'),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(26)),
                                        ),
                                        items: [
                                          for (final entry in entries!)
                                            DropdownMenuItem(
                                                value: entry.id,
                                                child: Text(entry.active
                                                    ? entry.title
                                                    : '${entry.title} (غیرفعال)',
                                                    overflow:
                                                        TextOverflow.ellipsis))
                                        ],
                                        onChanged: entries.length == 1
                                            ? null
                                            : (id) =>
                                                setState(() => _select(id)),
                                      )
                                    else
                                      const Text(
                                          'دبیرخانه‌ای برای تنظیم انتخاب نشده است. برای ایجاد اولین دبیرخانه، «مدیریت دبیرخانه‌ها» را باز کنید.'),
                                    if (detailState.connectionState ==
                                        ConnectionState.waiting)
                                      const LinearProgressIndicator()
                                    else if (detailState.hasError) ...[
                                      Text(failureMessage(detailState.error)),
                                      if (failureCanRetry(detailState.error))
                                        TextButton(
                                            onPressed: _refresh,
                                            child: const Text('تلاش دوباره')),
                                    ],
                                    const SizedBox(height: 10),
                                    Text(
                                        'دفتر کار: ${selected?.officeName ?? widget.company}',
                                        style: const TextStyle(
                                            color: AsoudColors.muted,
                                            fontSize: 12)),
                                  ]),
                                  SecretariatSettingsCards(
                                    actions: {
                                      if (entries != null)
                                        SecretariatSetting.directory: () =>
                                            _open(
                                                ValueListenableBuilder<String>(
                                              valueListenable:
                                                  widget.currentOffice,
                                              builder: (_, office, __) =>
                                                  SecretariatsPage(
                                                      company: office ==
                                                              widget.company
                                                          ? office
                                                          : null,
                                                      repository:
                                                          widget.repository,
                                                      syncService:
                                                          widget.syncService),
                                            )),
                                      if (selected != null)
                                        for (final setting in SecretariatSetting
                                            .values
                                            .skip(1))
                                          if (secretariatSettingsDestination(
                                                  setting,
                                                  widget.repository,
                                                  widget.company,
                                                  selected,
                                                  widget.currentOffice)
                                              case final page?)
                                            setting: () => _open(page),
                                    },
                                  ),
                                ],
                              ));
                        },
                      );
                    },
                  ),
          ),
        ),
      );
}

/// The existing management routes, with the selected office and secretariat.
Widget? secretariatSettingsDestination(
    SecretariatSetting setting,
    Object repository,
    String company,
    SecretariatDetails details,
    ValueListenable<String>? office) {
  if (!details.canManageSettings) return null;
  final entry = details.entry;
  return switch (setting) {
    SecretariatSetting.members
        when details.canManageMembers && repository is SecretariatMembershipRepository =>
      SecretariatMembersPage(
          company: company,
          id: entry.id,
          title: entry.title,
          currentOffice: office,
          repository: repository),
    SecretariatSetting.coverage
        when repository is SecretariatCoverageRepository =>
      SecretariatCoveragePage(
          company: company,
          id: entry.id,
          title: entry.title,
          currentOffice: office,
          repository: repository),
    SecretariatSetting.registers
        when repository is SecretariatRegistersRepository =>
      SecretariatRegistersPage(
          company: company,
          secretariatId: entry.id,
          title: entry.title,
          currentOffice: office,
          repository: repository),
    SecretariatSetting.workflows
        when details.canReadWorkflow && repository is SecretariatWorkflowsRepository =>
      SecretariatWorkflowsPage(
          company: company,
          secretariat: entry.id,
          title: entry.title,
          currentOffice: office,
          repository: repository),
    _ => null,
  };
}
