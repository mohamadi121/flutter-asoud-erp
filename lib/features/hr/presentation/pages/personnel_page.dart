import 'dart:async';
import 'salary_structure_settings_page.dart' show pickSalaryComponent;
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/auth/capabilities.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/data/bank_repository.dart';
import '../../../../core/widgets/bank_fields.dart';
import '../widgets/hr_document_print.dart';
import 'package:printing/printing.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/offline/queued_offline_exception.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/identity_request_id.dart';
import '../../../../core/network/asoud_api_response.dart';
import '../../../../core/utils/organization_labels.dart';
import '../../../../core/utils/persian_format.dart';
import '../../../../core/utils/persian_server_values.dart' show employmentTypeLabels, personnelDisplayCode;
import '../../../../core/widgets/app_fields.dart';
import '../../../../core/widgets/asoud_form.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import '../../../../core/widgets/iran_address_fields.dart';
import '../../../../core/data/geo_repository.dart';
import '../../domain/personnel_file.dart';
import '../../domain/personnel_record.dart';
import '../../data/personnel_file_repository.dart';
import '../../data/personnel_compensation_repository.dart';
import '../../data/personnel_repository.dart';
import '../../data/hr_onboarding_repository.dart';
import '../../data/personnel_insurance_repository.dart';
import '../../data/hr_contracts_repository.dart';
import '../../data/hr_contract_template_repository.dart';
import '../cubit/personnel_cubit.dart';

import '../../../accounting/domain/repositories/detail_group_repository.dart';
import '../../../office_setup/domain/entities/office.dart';
import '../../../parties/domain/entities/party_profile.dart';
import '../../../auth/domain/identity_validators.dart';
import '../../../parties/domain/repositories/party_repository.dart';
import '../../../form_builder/forms_page.dart';
import '../../../workflows/data/generic_request_repository.dart';
import '../../../workflows/presentation/request_screen_registry.dart';
import 'organization_page.dart';
import 'hr_essential_operations_page.dart';
import 'salary_change_orders_page.dart';
import 'contracts/hr_contract_issue_page.dart';
import 'contracts/hr_contracts_page.dart';
part 'personnel_design.dart';
part 'personnel_header.dart';
part 'personnel_contact_actions.dart';
part 'personnel_family.dart';
part 'personnel_catalog.dart';
part 'personnel_forms.dart';
part 'personnel_overview.dart';
part 'personnel_benefits.dart';
part 'personnel_compensation.dart';
part 'personnel_records.dart';
part 'personnel_file_capabilities.dart';
part 'personnel_cap_contracts.dart';
part 'personnel_cap_documents.dart';
part 'personnel_cap_activity.dart';
part 'personnel_attendance_management.dart';
part 'personnel_photo_editor.dart';
part 'personnel_create.dart';
part 'personnel_registration_result.dart';
part 'personnel_insurance.dart';
part 'personnel_background.dart';
part 'personnel_bank.dart';

class PersonnelPage extends StatelessWidget {
  const PersonnelPage({required this.company, this.repository, super.key});
  final String company;
  final PersonnelRepository? repository;
  @override
  Widget build(BuildContext context) => BlocProvider(
        key: ValueKey(company),
        create: (_) => PersonnelCubit(
            repository ?? PersonnelRepository(context.read<FrappeApiClient>()),
            company)
          ..load(),
        child: const _PersonnelList(),
      );
}

class _SyncNotice extends StatelessWidget {
  const _SyncNotice(
      {required this.offline, required this.pending, required this.failed});
  final bool offline, pending, failed;
  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading:
              Icon(failed ? Icons.error_outline : Icons.cloud_off_outlined),
          title: Text(failed
              ? 'همگام‌سازی نیازمند بررسی است'
              : pending
                  ? 'ذخیره روی گوشی؛ در انتظار همگام‌سازی'
                  : 'نمایش نسخه ذخیره‌شده روی گوشی'),
          subtitle: Text(failed
              ? 'سرور تغییر را نپذیرفته است؛ اطلاعات محلی حذف نشده‌اند.'
              : 'برای بررسی اتصال و ارسال تغییرات، فهرست پرسنل را تازه کنید.'),
        ),
      );
}

const _personal = {
  'display_name': 'نام و نام خانوادگی',
  'alias_name': 'نام مستعار',
  'national_id': 'کد ملی',
  'birth_date': 'تاریخ تولد',
  'employee_gender': 'جنسیت',
  'father_name': 'نام پدر',
  'birth_certificate_number': 'شماره شناسنامه',
  'birth_certificate_issue_place': 'محل صدور',
  'marital_status': 'وضعیت تأهل',
  'family_background': 'توضیحات خانوادگی',
  'blood_group': 'گروه خونی',
  'nationality': 'تابعیت',
  'birth_place': 'محل تولد',
  'company_email': 'ایمیل سازمانی',
  'emergency_contact_name': 'نام و نام خانوادگی تماس اضطراری',
  'emergency_phone': 'شماره تماس اضطراری',
  'emergency_relation': 'نسبت تماس اضطراری',
  'mobile': 'موبایل',
  'phone': 'تلفن',
  'email': 'ایمیل شخصی',
  'residence_country': 'کشور',
  'province': 'استان',
  'city': 'شهر',
  'address_line': 'نشانی کامل',
  'permanent_address': 'نشانی دائمی',
  'postal_code': 'کد پستی',
  'secondary_phone': 'تلفن دوم',
  'website': 'وب‌سایت',
  'region': 'منطقه',
  'neighborhood': 'محله',
  'plaque': 'پلاک',
  'unit': 'واحد',
  'latitude': 'عرض جغرافیایی',
  'longitude': 'طول جغرافیایی'
};
const _organization = {
  'department': 'واحد سازمانی',
  'job_title': 'سمت (عنوان شغلی)',
  'branch': 'شعبه',
  'reports_to': 'مدیر مستقیم',
};
const _employmentEdit = {
  'date_of_joining': 'تاریخ استخدام',
  'employment_type': 'نوع همکاری',
  'scheduled_confirmation_date': 'تاریخ برنامه‌ریزی‌شدهٔ تأیید',
  'final_confirmation_date': 'پایان دوره آزمایشی',
  'planned_end_date': 'تاریخ برنامه‌ریزی‌شدهٔ پایان',
  'relieving_date': 'تاریخ خاتمهٔ واقعی همکاری',
  'notice_number_of_days': 'مهلت اعلام (روز)',
};
const _legacyContractEdit = {'contract_end_date': 'پایان قرارداد ثبت‌شده در پرونده'};
const _benefits = {
  'base_salary': 'حقوق پایه',
  'housing_allowance': 'حق مسکن',
  'transport_allowance': 'حق ایاب و ذهاب',
  'other_allowances': 'سایر مزایا',
  'deductions': 'کسورات',
  'net_salary': 'حقوق خالص'
};

class _PersonnelPhoto extends StatefulWidget {
  const _PersonnelPhoto(
      {required this.recordId,
      required this.repository,
      this.size = 52,
      this.portrait = false,
      super.key});
  final double size;
  final String? recordId;
  final PersonnelRepository repository;
  final bool portrait;
  @override
  State<_PersonnelPhoto> createState() => _PersonnelPhotoState();
}

class _PersonnelPhotoState extends State<_PersonnelPhoto> {
  Future<Map<String, dynamic>>? photo;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(_PersonnelPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.recordId != widget.recordId ||
        oldWidget.repository != widget.repository) {
      load();
    }
  }

  void load() {
    photo = widget.recordId == null
        ? null
        : widget.repository.record(widget.recordId!);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
      width: widget.size,
      height: widget.size,
      child: FutureBuilder<Map<String, dynamic>>(
          future: photo,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const CircleAvatar(
                  child: Icon(Icons.person_outline_rounded));
            }
            final file = snapshot.connectionState == ConnectionState.done
                ? (snapshot.data?['file'])
                : null;
            if (file is! String || file.isEmpty) {
              return Container(
                  decoration: BoxDecoration(
                      color: widget.portrait
                          ? Colors.white
                          : const Color(0xFFE5F0FA),
                      borderRadius: BorderRadius.circular(12)),
                  child: widget.portrait
                      ? const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.person_outline_rounded,
                                  size: 34, color: Color(0xFF789AAF)),
                              SizedBox(height: 5),
                              Text('عکس پرسنلی',
                                  style: TextStyle(
                                      fontSize: 11, color: Color(0xFF536B8D))),
                            ],
                          ),
                        )
                      : Icon(Icons.person_outline_rounded,
                          color: const Color(0xFF8BAAC1),
                          size: widget.size * .65));
            }
            Uint8List bytes;
            try {
              bytes = base64Decode(file);
            } on FormatException {
              return const Icon(Icons.person_outline_rounded);
            }
            final image = ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(bytes,
                    width: widget.size,
                    height: widget.size,
                    fit: BoxFit.cover,
                    cacheWidth: (widget.size * 2).round(),
                    errorBuilder: (_, error, trace) =>
                        const Icon(Icons.person_outline_rounded)));
            if (!widget.portrait) return image;
            return InkWell(
              onTap: () => showDialog<void>(
                context: context,
                builder: (context) => Dialog(
                  clipBehavior: Clip.antiAlias,
                  child: Stack(alignment: Alignment.topLeft, children: [
                    AspectRatio(
                        aspectRatio: 1,
                        child: Image.memory(bytes,
                            fit: BoxFit.contain,
                            errorBuilder: (_, error, trace) =>
                                const Icon(Icons.broken_image_outlined))),
                    CloseButton(onPressed: () => Navigator.pop(context)),
                  ]),
                ),
              ),
              child: Semantics(label: 'مشاهده عکس پرسنل', child: image),
            );
          }));
}

class PersonnelDetailPage extends StatefulWidget {
  const PersonnelDetailPage(
      {required this.id,
      required this.repository,
      this.fileRepository,
      this.imagePicker,
      @Deprecated('Completion follows the server flag') this.allowProfileCompletion = false,
      this.selfFile,
      this.readOnly = false,
      this.onRefreshSelf,
      this.showDocuments = false,
      this.showEmployment = false,
      this.scopeIsCurrent,
      super.key});
  final String id;
  final PersonnelRepository repository;
  final PersonnelFileRepository? fileRepository;
  final ImagePicker? imagePicker;
  final bool allowProfileCompletion;
  final PersonnelFile? selfFile;
  final bool readOnly;
  final VoidCallback? onRefreshSelf;
  final bool showDocuments;
  final bool showEmployment;
  final bool Function()? scopeIsCurrent;
  @override
  State<PersonnelDetailPage> createState() => _PersonnelDetailState();
}

class _PersonnelDetailState extends State<PersonnelDetailPage> {
  late int _selectedTab = widget.showDocuments ? 3 : widget.showEmployment ? 1 : 0;
  void _selectTab(int value) => setState(() => _selectedTab = value);
  bool _importing = false;
  PersonnelFileRepository? _fileRepository;
  late Future<_PersonnelBundle> future;
  late Future<Capabilities> _capabilities;

  @override
  void initState() {
    super.initState();
    _fileRepository = widget.fileRepository ?? _contextFileRepository();
    _capabilities = capabilitiesOf(context);
    future = _load();
  }

  /// The file repository comes from the injected one, or from the app-wide
  /// client. Pages built without a client (e.g. injected repositories in tests)
  /// simply skip the file-only capabilities.
  PersonnelFileRepository? _contextFileRepository() {
    try {
      return context.read<PersonnelFileRepository?>() ??
          PersonnelFileRepository(context.read<FrappeApiClient>());
    } catch (_) {
      return null;
    }
  }

  Future<_PersonnelBundle> _load() async {
    if (widget.scopeIsCurrent?.call() == false) throw FrappeClient.queueContextChanged;
    final photoSession =
        context.read<FrappeApiClient?>()?.isAuthenticated ?? false;
    final loaded = widget.selfFile ?? await loadPersonnelFile(
      id: widget.id,
      repository: widget.repository,
      fileRepository: _fileRepository,
    );
    // The employee's own view never shows «مالی» documents; HR viewing
    // another person keeps the full file.
    final file = loaded != null && widget.selfFile != null
        ? hideFinancialDocuments(loaded)
        : loaded;
    final data = widget.selfFile != null
        ? file!.displayDetail
        : file != null && file.detail.isNotEmpty
        ? file.detail
        : await widget.repository.detail(widget.id);
    final capabilities = await _capabilities;
    final canManage = !widget.readOnly && widget.selfFile == null;
    final livePortrait = canManage && capabilities.canManageOrganization &&
        data['offline'] != true && !isLocalPersonnelId(widget.id) && photoSession;
    return _PersonnelBundle(
      data: data,
      file: file,
      allowedEdit: canManage && capabilities.canWritePersonnel && data['can_edit'] == true,
      allowedPhotoEdit: livePortrait &&
          data['can_add_portrait'] == true,
      allowedPhotoRemove: livePortrait &&
          data['can_remove_portrait'] == true,
    );
  }

  Future<void> _import(Map<String, dynamic> target) async {
    if (_importing) return;
    final targetId = widget.id;
    setState(() => _importing = true);
    try {
      final candidates = await widget.repository.localImportCandidates();
      if (!mounted) return;
      if (candidates.isEmpty) {
        _notify('پرسنل محلی برای انتقال در این دفتر وجود ندارد.');
        return;
      }
      final selected = await showModalBottomSheet<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => SafeArea(
                  child: ListView(shrinkWrap: true, children: [
                const ListTile(title: Text('انتخاب پرسنل محلی')),
                for (final person in candidates)
                  ListTile(
                      title: Text('${person['display_name']}'),
                      subtitle: Text(
                          'کد ملی: ${person['national_id']} · ${person['id']}'),
                      onTap: () => Navigator.pop(ctx, person)),
              ])));
      if (selected == null || !mounted || widget.id != targetId) return;
      final sourceId = '${selected['id']}';
      final counts = await widget.repository.previewLocalImport(sourceId);
      if (!mounted || widget.id != targetId) return;
      if (counts.isEmpty) {
        _notify('پروندهٔ مبدأ سابقه‌ای برای انتقال ندارد.');
        return;
      }
      final preview = counts.entries
          .map((entry) =>
              '${personnelRecordKindLabel(entry.key)}: ${toPersianDigits(entry.value)}')
          .join('\n');
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('تأیید اتصال پرونده‌ها'),
                content: Text(
                    'سوابق «${selected['display_name']}» به پرونده «${target['display_name']}» منتقل شود؟\n\n$preview\n\nمشخصات پایه و مالی تغییر نمی‌کنند و نسخه محلی باقی می‌ماند.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('انصراف')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأیید انتقال'))
                ],
              ));
      if (confirmed != true || !mounted || widget.id != targetId) return;
      await widget.repository.importLocalRecords(sourceId, targetId);
      if (mounted) {
        _notify('انتقال ثبت شد؛ وضعیت ارسال در پرونده نمایش داده می‌شود.');
        reload();
      }
    } catch (error) {
      if (mounted) {
        _notify(
            'انتقال تکمیل نشد؛ ${error is StateError ? error.message : 'اتصال و دسترسی را بررسی کنید.'}');
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _retrySync() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      await widget.repository.retryFailed(widget.id);
      if (mounted) reload();
    } catch (_) {
      if (mounted) {
        _notify(
            'ارسال مجدد انجام نشد؛ اتصال، دسترسی یا تعارض ویرایش را بررسی کنید.');
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void reload() {
    if (widget.onRefreshSelf case final refresh?) {
      refresh();
      return;
    }
    setState(() {
      future = _load();
    });
  }

  void _notify(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  @override
  void didUpdateWidget(covariant PersonnelDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.id != oldWidget.id ||
        widget.repository != oldWidget.repository ||
        widget.fileRepository != oldWidget.fileRepository) {
      _selectedTab = widget.showDocuments ? 3 : widget.showEmployment ? 1 : 0;
      _fileRepository = widget.fileRepository ?? _contextFileRepository();
      _capabilities = capabilitiesOf(context);
      future = _load();
    } else if (widget.selfFile != oldWidget.selfFile) {
      future = _load();
    } else if (widget.showDocuments != oldWidget.showDocuments) {
      _selectedTab = widget.showDocuments ? 3 : widget.showEmployment ? 1 : 0;
    }
  }

  Widget _managementMenu() => FutureBuilder<_PersonnelBundle>(
        future: future,
        builder: (context, snapshot) {
          final bundle = snapshot.data;
          final employee = bundle?.file?.employeeId ?? bundle?.data['employee_id']?.toString();
          final company = bundle?.file?.companyId ?? bundle?.data['company_id']?.toString();
          final canExit = bundle != null && !widget.readOnly && widget.selfFile == null &&
              bundle.data['can_manage_exit'] == true && bundle.data['offline'] != true &&
              employee != null && employee.isNotEmpty && company != null && company.isNotEmpty;
          if (snapshot.connectionState != ConnectionState.done ||
              bundle == null ||
              (!bundle.allowedEdit && !canExit) ||
              isLocalPersonnelId(widget.id)) {
            return const SizedBox.shrink();
          }
          return PopupMenuButton<String>(
            tooltip: 'عملیات مدیریتی پرونده',
            enabled: !_importing,
            onSelected: (action) async {
              if (bundle.data['offline'] == true) {
                _notify('برای این عملیات، اتصال به سرور لازم است.');
                return;
              }
              if (action == 'exit' && canExit) {
                await Navigator.push<void>(context, MaterialPageRoute(builder: (_) =>
                  HrEssentialOperationsPage(company: company, employee: employee,
                    section: HrEssentialSection.exit)));
                if (mounted) reload();
              } else if (action == 'import' && bundle.allowedEdit) {
                final profile = Map<String, dynamic>.from(bundle.data['profile'] as Map);
                await _import(profile);
              }
            },
            itemBuilder: (_) => [
              if (bundle.allowedEdit) const PopupMenuItem(
                value: 'import',
                child: Text('انتقال سوابق پرسنل محلی'),
              ),
              if (canExit) const PopupMenuItem(value: 'exit', child: Text('خاتمه همکاری')),
            ],
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    if (widget.scopeIsCurrent?.call() == false) {
      return Scaffold(
        appBar: _personnelHeader(context, 'پرونده پرسنلی'),
        body: const Center(child: ErrorState(failure: FrappeClient.queueContextChanged)),
      );
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _canvas,
        appBar: _personnelHeader(context, 'پرونده پرسنلی',
            action: _managementMenu()),
        body: FutureBuilder<_PersonnelBundle>(
            future: future,
            builder: (context, snapshot) {
              if (widget.scopeIsCurrent?.call() == false) {
                return const Center(child: ErrorState(failure: FrappeClient.queueContextChanged));
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (!snapshot.hasData) {
                return Center(
                    child: ErrorState(failure: snapshot.error ?? const ApiException.protocol(),
                        onRetry: reload));
              }
              final bundle = snapshot.data!;
              final data = bundle.data;
              final profile = _fileProfile(data, bundle.file);
              final manager = bundle.file?.organization.reportsTo;
              if (!profile.containsKey('reports_to_label') && manager != null) {
                profile['reports_to_label'] = manager.name;
              }
              final records = (data['records'] as List).cast<Map>();
              final canEdit = bundle.allowedEdit;
              final linked = profile['needs_employee_details'] != true;
              final canComplete = canEdit &&
                  data['offline'] != true &&
                  data['can_complete_employment'] == true;
              final missing = [
                for (final key in (profile['completion_missing'] as List? ?? const []))
                  if (_completionLabels[key] case final label?) label,
              ];
              final incomplete = !linked || missing.isNotEmpty;
              return ListView(
                  key: PageStorageKey(('personnel', widget.id, _selectedTab)),
                  padding: EdgeInsets.fromLTRB(16, 16, 16,
                      MediaQuery.viewPaddingOf(context).bottom + 24),
                  children: [
                    if (_importing) const LinearProgressIndicator(),
                    if (data['offline'] == true ||
                        data['pending_sync'] == true ||
                        data['sync_failed'] == true)
                      _SyncNotice(
                          offline: data['offline'] == true,
                          pending: data['pending_sync'] == true,
                          failed: data['sync_failed'] == true),
                    if (canEdit && data['sync_failed'] == true)
                      TextButton(
                          onPressed: _importing ? null : _retrySync,
                          child: const Text('تلاش مجدد برای همگام‌سازی')),
                    _PersonnelOverview(
                        tab: _selectedTab,
                        onTab: _selectTab,
                        imagePicker: widget.imagePicker,
                        profile: profile,
                        records: records,
                        repository: widget.repository,
                        file: bundle.file,
                        fileRepository: _fileRepository,
                        canEdit: canEdit,
                        canEditPhoto: bundle.allowedPhotoEdit,
                        canRemovePhoto: bundle.allowedPhotoRemove,
                        onPhotoSaved: reload,
                        onCategory: (category) async {
                          await _openDossierPage<void>(
                            context,
                            _PersonnelCategoryPage(
                                      category: category,
                                      profile: profile,
                                      repository: widget.repository,
                                      fileRepository: _fileRepository,
                                      snapshotFile: widget.selfFile != null && !canEdit
                                          ? bundle.file
                                          : null,
                                      canEdit: canEdit,
                                    ), profile: profile, repository: widget.repository,
                          );
                          if (mounted) reload();
                        },
                        onProfile: (title, labels) async {
                          await _openDossierPage<bool>(
                              context,
                              _ProfileFields(
                                          title: title,
                                          labels: labels,
                                          profile: profile,
                                          canEdit: canEdit,
                                          revision: '${data['revision']}',
                                          repository: widget.repository,
                                          fileRepository: _fileRepository),
                              profile: profile, repository: widget.repository);
                          if (mounted) reload();
                        },
                        onRecord: (record) async {
                          await _openDossierPage<bool>(
                              context,
                              _RecordDetailPage(
                                      personId: widget.id,
                                      recordId: '${record['name']}',
                                      canEdit: canEdit && linked,
                                      repository: widget.repository),
                              profile: profile, repository: widget.repository);
                          if (mounted) reload();
                        },
                        onRecords: (kind) async {
                          await _openDossierPage<void>(
                              context,
                              _RecordsPage(
                                      personId: widget.id,
                                      kind: kind,
                                      canEdit: canEdit && linked,
                                      canAdd: canEdit && linked &&
                                          data['can_add_records'] != false,
                                      repository: widget.repository,
                                      readDetail: widget.selfFile != null
                                          ? () async => hideFinancialDocuments(
                                                  await _fileRepository!
                                                      .myFile())
                                              .displayDetail
                                          : () async => (await _load()).data,
                                      records: records
                                          .where((r) =>
                                              kind == 'all' ||
                                              r['kind'] == kind)
                                          .toList()), profile: profile, repository: widget.repository);
                          if (mounted) reload();
                        }),
                    if (_selectedTab == 0 && incomplete)
                      Text(missing.isEmpty
                          ? 'نیازمند تکمیل: اطلاعات استخدامی'
                          : 'نیازمند تکمیل: ${missing.join('، ')}'),
                    if (_selectedTab == 0 && canComplete && !linked)
                      OutlinedButton.icon(
                          onPressed: () async {
                            final saved = await openPersonnelSection(
                                context, 'employee_link',
                                profileId: widget.id,
                                repository: widget.repository,
                                fileRepository: _fileRepository);
                            if (mounted && saved) reload();
                          },
                          icon: const Icon(Icons.person_add_alt_1_outlined),
                          label: const Text(_completionTitle))
                    else if (_selectedTab == 0 &&
                        canEdit &&
                        !linked &&
                        profile['identity_review_required'] == true)
                      const Text(_identityReviewReason),
                  ]);
            }),
      ));
  }
}

const _completionFields = {
  'employee_gender',
  'birth_date',
  'date_of_joining',
};

/// Opens the editor of the section that holds [field], a `missing_fields[].field`
/// of the server. Returns true when something was saved.
Future<bool> openPersonnelSection(
  BuildContext context,
  String field, {
  required String profileId,
  required PersonnelRepository repository,
  PersonnelFileRepository? fileRepository,
}) async {
  void refuse(String reason) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(reason)));
    }
  }

  final Map<String, dynamic> data;
  final PersonnelFile? file;
  try {
    file = await loadPersonnelFile(
        id: profileId, repository: repository, fileRepository: fileRepository);
    data = file != null && file.detail.isNotEmpty
        ? file.detail
        : await repository.detail(profileId);
  } catch (failure) {
    refuse(failureMessage(failure));
    return false;
  }
  if (!context.mounted) return false;
  if (data['can_edit'] != true) {
    refuse('اجازهٔ ویرایش این پرونده را ندارید.');
    return false;
  }
  final profile = _fileProfile(data, file);
  final key = field == 'joining_date' ? 'date_of_joining' : field;
  final linked = profile['needs_employee_details'] != true;
  final completion =
      !linked && (key == 'employee_link' || _completionFields.contains(key));
  if (completion && data['can_complete_employment'] != true) {
    refuse(profile['identity_review_required'] == true
        ? _identityReviewReason
        : 'اتصال این پرونده به اطلاعات استخدامی مجاز نیست.');
    return false;
  }
  final (String title, Map<String, String> labels)? section = completion
      ? (_completionTitle, _completionEdit)
      : _personal.containsKey(key)
          ? ('اطلاعات فردی', _personal)
          : _organization.containsKey(key)
              ? ('اطلاعات سازمانی', _organization)
              : _employmentEdit.containsKey(key) || key == 'employee_link'
                  ? ('اطلاعات استخدامی', _employmentEdit)
                  : _legacyContractEdit.containsKey(key)
                      ? ('قراردادها', _legacyContractEdit)
                      : null;
  if (section == null) {
    refuse('این مورد از پروندهٔ پرسنلی قابل ویرایش نیست.');
    return false;
  }
  final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) => _ProfileEditor(
              title: section.$1,
              labels: section.$2,
              profile: profile,
              revision: '${data['revision']}',
              repository: repository,
              completion: completion)));
  return saved == true;
}

const _completionTitle = 'تکمیل اطلاعات استخدام';
const _completionEdit = {
  'employee_gender': 'جنسیت',
  'birth_date': 'تاریخ تولد',
  'date_of_joining': 'تاریخ شروع همکاری',
};
const _identityReviewReason =
    'هویت این شخص نیازمند بررسی است؛ پیش از بررسی به اطلاعات استخدامی متصل نمی‌شود.';

const _completionLabels = {
  'office': 'دفتر کار',
  'gender': 'جنسیت',
  'birth_date': 'تاریخ تولد',
  'joining_date': 'تاریخ شروع همکاری',
  'employee_link': 'اتصال به رکورد پرسنلی',
};

class _PersonnelBundle {
  const _PersonnelBundle(
      {required this.data,
      required this.file,
      required this.allowedEdit,
      required this.allowedPhotoEdit,
      required this.allowedPhotoRemove});
  final Map<String, dynamic> data;
  final PersonnelFile? file;

  /// Server edit flag combined with the presentation capability policy, so an
  /// HR Manager keeps read access without edit or transfer controls.
  final bool allowedEdit;
  final bool allowedPhotoEdit;
  final bool allowedPhotoRemove;
}
