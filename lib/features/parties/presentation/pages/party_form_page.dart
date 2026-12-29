import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/data/bank_repository.dart';
import '../../../../core/data/geo_repository.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/widgets/bank_fields.dart';
import '../../../../core/widgets/iran_address_fields.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/utils/persian_server_values.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/identity_request_id.dart';
import '../../../../core/offline/queued_offline_exception.dart';
import '../../../../core/utils/persian_format.dart';
import '../../../../core/utils/organization_labels.dart';
import '../../../../core/widgets/app_fields.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/asoud_form.dart';
import '../../../accounting/domain/entities/detail_group.dart';
import '../../../accounting/domain/repositories/detail_group_repository.dart';
import 'party_scope_guard.dart';
import '../../domain/entities/party_profile.dart';
import '../../domain/repositories/party_repository.dart';
import '../../data/repositories/server_first_party_repository.dart'
    show bankOfflineCode;
import '../../../office_setup/domain/office_input_validation.dart';
import '../../../auth/domain/identity_validators.dart';
import '../../../hr/presentation/pages/personnel_page.dart';

class PartyFormPage extends StatefulWidget {
  const PartyFormPage(
      {required this.initialRole,
      this.company,
      this.profile,
      this.initialKind,
      this.pageTitle,
      super.key});
  final PartyRole initialRole;
  final String? company;
  final PartyProfile? profile;
  final PartyKind? initialKind;
  final String? pageTitle;
  @override
  State<PartyFormPage> createState() => _PartyFormPageState();
}

class _PartyFormPageState extends State<PartyFormPage> {
  late final String _identityRequestId = newIdentityRequestId();
  final formKey = GlobalKey<FormState>();
  final fields = <String, TextEditingController>{};
  late PartyKind kind;
  late Set<PartyRole> roles;
  late Set<String> selectedGroups;
  late Set<String> employeeRoles;
  late Set<String> operationalRoles, _initialOperationalRoles;

  /// The row being edited; replaced when fresh values are read.
  PartyProfile? current;
  Map<String, String> _initialBank = const {};
  List<BankOption> _banks = const [];
  BankRepository? _bankRepository;
  bool stale = false, reloading = false;

  /// A new person was saved but the bank data was not: the form stays on it.
  bool _createdHere = false;
  bool get linked => current?.employee?.isNotEmpty == true;
  bool get _bankUnavailable => current?.bankUnavailable == true;
  List<DetailGroup> groups = const [];
  String? previewCode, error;
  String? _selectedPosition;
  bool saving = false, loadingGroups = true;
  bool searchingExisting = false;
  bool dirty = false, allowLeave = false, confirmingLeave = false;
  Map<String, dynamic> options = {};
  bool loadingOptions = false;
  String? optionsError, birthError;
  Map get _policy => options['coding_policy'] is Map ? options['coding_policy'] as Map : const {};
  bool get _manual => kind == PartyKind.individual && _policy['allocation'] == 'manual' &&
      (current == null || (current!.sharedPersonCode == null && current!.identityVerificationStatus == 'Verified'));
  bool get canEditFinancial => options['can_edit_financial'] == true;
  bool get _newPersonnel =>
      current == null &&
      widget.initialRole == PartyRole.employee &&
      roles.contains(PartyRole.employee);

  /// Takes the values of [p] into the state and returns the text of each field.
  Map<String, String> _apply(PartyProfile? p) {
    kind = p?.kind ?? widget.initialKind ?? PartyKind.individual;
    roles = p == null ? {widget.initialRole} : {...p.roles};
    selectedGroups = {...?p?.detailGroups};
    employeeRoles = {...?p?.employeeRoles};
    if (p?.employee?.isNotEmpty == true) roles.add(PartyRole.employee);
    operationalRoles = {
      ...p?.operationalRoles ??
          employeeRoles.where(_operationalRoleNames.contains),
    };
    _initialOperationalRoles = {...operationalRoles};
    final displayParts = (p?.displayName ?? '').trim().split(RegExp(r'\s+'));
    final values = <String, String?>{
      'manualCode': null,
      'name': p?.displayName,
      'firstName': p?.kind == PartyKind.individual
          ? ((p?.firstName ?? '').trim().isNotEmpty ? p?.firstName : displayParts.firstOrNull)
          : null,
      'lastName': p?.kind == PartyKind.individual
          ? ((p?.lastName ?? '').trim().isNotEmpty ? p?.lastName : displayParts.skip(1).join(' '))
          : null,
      'alias': p?.aliasName,
      'manager': p?.managerName,
      'registration': p?.registrationNumber,
      'economic': p?.economicCode,
      'founding': p?.foundingDate,
      'national': p?.nationalId,
      'nationality': p?.nationality ?? 'Iran',
      'residenceCountry': p?.residenceCountry ?? 'Iran',
      'foreignIdentifier': p?.foreignIdentifier,
      'mobile': p?.mobile,
      'phone': p?.phone,
      'secondaryPhone': p?.secondaryPhone,
      'email': p?.email,
      'website': p?.website,
      'province': p?.province,
      'city': p?.city,
      'address': p?.address,
      'postal': p?.postalCode,
      'region': p?.region,
      'neighborhood': p?.neighborhood,
      'plaque': p?.plaque,
      'unit': p?.unit,
      'latitude': p?.latitude?.toString(),
      'longitude': p?.longitude?.toString(),
      'bank': p?.bankName,
      'iban': ibanDigits(p?.iban ?? ''),
      'account': p?.accountNumber,
      'card': normalizeCard(p?.cardNumber ?? ''),
      'accountHolder': p?.accountHolder,
      'credit': p?.creditLimit?.toString(),
      'opening': p?.openingBalance?.toString(),
      'balanceType': p?.balanceType ?? 'None',
      'birth': p?.birthDate,
      'employeeGender': p?.employeeGender,
      'joiningDate': p?.dateOfJoining,
      'fatherName': p?.fatherName,
      'birthCertificate': p?.birthCertificateNumber,
      'birthIssuePlace': p?.birthCertificateIssuePlace,
      'employment': p?.employmentType,
      'job': p?.jobTitle,
      'department': p?.department,
      'description': p?.description,
    };
    final texts = {
      for (final entry in values.entries) entry.key: entry.value ?? ''
    };
    _initialBank = {for (final key in _bankKeys) key: texts[key]!};
    return texts;
  }

  @override
  void initState() {
    super.initState();
    current = widget.profile;
    for (final entry in _apply(current).entries) {
      fields[entry.key] = TextEditingController(text: entry.value);
    }
    for (final controller in fields.values) {
      controller.addListener(() {
        if (!dirty && mounted) setState(() => dirty = true);
      });
    }
    fields['birth']!.addListener(() {
      if (mounted && birthError != null) setState(() => birthError = null);
    });
    _loadOptions();
    _loadGroups();
  }

  Future<void> _loadOptions() async {
    if (loadingOptions) return;
    setState(() => loadingOptions = true);
    try {
      final client = context.read<FrappeApiClient>();
      final result = await client.callAsoudMethod(
          'asoud_erp.api.v1.party.get_form_options',
          data: {'company': widget.company ?? widget.profile?.company});
      if (result is! Map) throw StateError('گزینه‌های فرم دریافت نشد.');
      if (mounted) {
        setState(() {
          options = Map<String, dynamic>.from(result);
          optionsError = null;
        });
        if (canEditFinancial) await _loadBanks(client);
      }
    } catch (e) {
      if (mounted) {
        setState(() => optionsError = failureMessage(e));
      }
    } finally {
      if (mounted) setState(() => loadingOptions = false);
    }
  }

  /// Only for the mismatch warnings; the picker reports a failure itself.
  Future<void> _loadBanks(FrappeApiClient client) async {
    try {
      final banks =
          await (_bankRepository ??= BankRepository(client)).banks();
      if (mounted) setState(() => _banks = banks);
    } catch (_) {}
  }

  Future<PartyProfile?> _freshRow() async {
    final id = current?.id;
    if (id == null) return null;
    final repository = context.read<PartyRepository>();
    final company = current!.company ?? widget.company;
    final Object directory = repository;
    if (directory is PartyDirectoryRepository && company != null) {
      return directory.getParty(company, id);
    }
    for (final search in [current!.displayName, null]) {
      final rows = await repository.list(company: company, search: search);
      final found = rows.where((row) => row.id == id).firstOrNull;
      if (found != null) return found;
    }
    return null;
  }

  Future<void> _reload() async {
    if (reloading || saving) return;
    setState(() => reloading = true);
    try {
      final fresh = await _freshRow();
      if (!mounted) return;
      if (fresh == null || fresh.revision == current?.revision) {
        setState(() => error =
            'دریافت اطلاعات تازه ممکن نشد. اتصال را بررسی کنید و دوباره تلاش کنید.');
        return;
      }
      setState(() {
        current = fresh;
        for (final entry in _apply(fresh).entries) {
          fields[entry.key]!.text = entry.value;
        }
        _selectedPosition = null;
        stale = false;
        error = null;
        dirty = false;
      });
    } catch (failure) {
      if (mounted) setState(() => error = failureMessage(failure));
    } finally {
      if (mounted) setState(() => reloading = false);
    }
  }

  Future<void> _offerReload(String message) async {
    final reload = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              content: Text(
                  '$message\n\nبا دریافت اطلاعات تازه، مقادیر واردشده در این فرم جایگزین می‌شوند.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('ادامه ویرایش')),
                TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('دریافت اطلاعات تازه')),
              ],
            ));
    if (reload == true && mounted) await _reload();
  }

  Future<void> _existingPerson() async {
    if (saving || searchingExisting) return;
    final company = (widget.company ?? widget.profile?.company)?.trim() ?? '';
    final forPersonnel = roles.contains(PartyRole.employee);
    if (company.isEmpty) {
      setState(() => error = 'ابتدا دفتر کار را مشخص کنید.');
      return;
    }
    setState(() {
      searchingExisting = true;
      error = null;
    });
    try {
      final personnel = context.read<PartyRepository>();
      var query = fields['national']!.text.trim();
      if (query.isEmpty) {
        final input = await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('جست‌وجوی شخص در همین دفتر'),
            content: TextField(
              autofocus: true,
              decoration: const InputDecoration(labelText: 'نام یا کد ملی'),
              textInputAction: TextInputAction.search,
              onChanged: (value) => query = value,
              onSubmitted: (value) => Navigator.pop(context, value.trim()),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('انصراف')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, query.trim()),
                  child: const Text('جست‌وجو')),
            ],
          ),
        );
        if (!mounted || input == null || input.isEmpty) return;
        query = input;
      }
      final matches =
          await personnel.list(company: company, search: toLatinDigits(query));
      if (!mounted) return;
      final rows = matches
          .where((person) =>
              person.company == company &&
              !person.disabled &&
              (person.id?.isNotEmpty ?? false) &&
              (!forPersonnel || person.kind == PartyKind.individual))
          .toList();
      if (rows.isEmpty) {
        setState(
            () => error = 'پرونده‌ای با این مشخصات در دفتر فعال پیدا نشد.');
        return;
      }
      final id = await showAppOptionSheet(context,
          title: 'استفاده از شخص موجود',
          searchable: true,
          options: [
            for (final person in rows)
              AppOption(
                  person.id!,
                  [
                    person.displayName,
                    if (person.roles.contains(PartyRole.employee))
                      'دارای پرونده پرسنلی',
                    if ((person.nationalId?.length ?? 0) >= 4)
                      'کد ملی …${person.nationalId!.substring(person.nationalId!.length - 4)}',
                  ].join(' · '))
          ]);
      if (!mounted || id == null) return;
      final person = rows.where((p) => p.id == id).first;
      final saved = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
              builder: (_) => PartyFormPage(
                  initialRole:
                      forPersonnel ? PartyRole.employee : widget.initialRole,
                  company: person.company,
                  profile: person,
                  pageTitle: 'افزودن ارتباط به پرونده موجود')));
      if (mounted && saved == true) _leave(true);
    } catch (failure) {
      if (mounted) setState(() => error = failureMessage(failure));
    } finally {
      if (mounted) setState(() => searchingExisting = false);
    }
  }

  Future<void> _confirmLeave() async {
    if (saving || confirmingLeave) return;
    confirmingLeave = true;
    final discard = !dirty ||
        await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                        title: const Text('تغییرات ذخیره نشده‌اند'),
                        content: const Text(
                            'از فرم خارج می‌شوید و تغییرات را کنار می‌گذارید؟'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('ادامه ویرایش')),
                          TextButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('خروج بدون ذخیره')),
                        ])) ==
            true;
    confirmingLeave = false;
    if (discard && mounted) _leave(null);
  }

  void _leave(bool? result) {
    // The list behind must reload even when the user gives up on the rest.
    if (_createdHere) result = true;
    setState(() => allowLeave = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(result);
    });
  }

  Future<void> _loadGroups() async {
    try {
      final result = await context.read<DetailGroupRepository>().getGroups();
      if (!mounted) return;
      final active = result.where((group) => !group.disabled).toList();
      final common = active.where((group) {
        final title = group.title.replaceAll('‌', '').replaceAll(' ', '');
        return title == 'اشخاصوشرکتها' || title == 'اشخاص';
      }).firstOrNull;
      final preferred = _preferredGroup(active) ??
          (_effectiveRole == PartyRole.employee ? null : common);
      setState(() {
        groups = active;
        if (widget.profile == null && selectedGroups.isEmpty) {
          selectedGroups = {if (preferred != null) preferred.id};
        }
        loadingGroups = false;
      });
      await _preview();
    } catch (_) {
      if (mounted) setState(() => loadingGroups = false);
    }
  }

  Future<void> _preview() async {
    if (current != null) {
      setState(() => previewCode = current!.kind == PartyKind.individual
          ? personnelDisplayCode(current!.sharedPersonCode)
          : current!.floatingDetails.firstOrNull?.code);
      return;
    }
    if (selectedGroups.isEmpty) return;
    final group = selectedGroups.first;
    try {
      final code = await context.read<PartyRepository>().previewNextCode(group);
      if (mounted && selectedGroups.firstOrNull == group) {
        setState(() => previewCode = code);
      }
    } catch (_) {
      if (mounted && selectedGroups.firstOrNull == group) {
        setState(() => previewCode = null);
      }
    }
  }

  Future<void> _changeRoles(Set<PartyRole> value) async {
    setState(() {
      roles = value;
      dirty = true;
      if (value.contains(PartyRole.employee)) kind = PartyKind.individual;
      if (current == null && kind == PartyKind.individual) {
        final preferred = _preferredGroup(groups);
        selectedGroups = {if (preferred != null) preferred.id};
        previewCode = null;
      }
    });
    await _preview();
  }

  PartyRole get _effectiveRole => roles.contains(widget.initialRole)
      ? widget.initialRole
      : roles.firstOrNull ?? widget.initialRole;

  DetailGroup? _preferredGroup(List<DetailGroup> active) {
    final role = _roleKey(_effectiveRole);
    final exact = active.where((group) => group.partyRole == role).firstOrNull;
    if (exact != null || _effectiveRole == PartyRole.employee) return exact;
    return active.where((group) {
          final title = group.title.replaceAll('‌', '').replaceAll(' ', '');
          return (group.partyRole ?? '').isEmpty &&
              (title == 'اشخاصوشرکتها' || title == 'اشخاص');
        }).firstOrNull;
  }

  Future<void> _save() async {
    if (!formKey.currentState!.validate() || saving) return;
    final birth = DateTime.tryParse(fields['birth']!.text);
    final today = DateUtils.dateOnly(DateTime.now());
    if (birth != null && birth.isAfter(today)) {
      setState(() => birthError = 'تاریخ تولد نباید در آینده باشد.');
      return;
    }
    birthError = null;
    final problem = _inputProblem();
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    if (current == null &&
        (loadingGroups || selectedGroups.isEmpty) &&
        !(roles.length == 1 && roles.contains(PartyRole.employee))) {
      setState(() => error =
          'ابتدا گروه تفصیلی اشخاص و شرکت‌ها را در حسابداری تعریف کنید.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final displayName = kind == PartyKind.individual
          ? '${fields['firstName']!.text.trim()} ${fields['lastName']!.text.trim()}'
              .trim()
          : fields['name']!.text.trim();
      final sendNameParts = kind == PartyKind.individual &&
          roles.contains(PartyRole.employee) &&
          (current?.firstName != _value('firstName') ||
              current?.lastName != _value('lastName'));
      final bankChanged = canEditFinancial &&
          !_bankUnavailable &&
          _bankKeys.any(_bankEdited);
      final rolesChanged =
          !setEquals(operationalRoles, _initialOperationalRoles);
      // A new person goes first without bank numbers: that save can be queued
      // and replayed safely, the numbers cannot.
      final twoSteps = current == null && bankChanged;
      var withBank = !twoSteps;
      String? bank(String key, String? stored) =>
          withBank ? _bankValue(key, stored) : null;
      PartyProfile draft(String? revision) => PartyProfile(
            id: current?.id,
            manualPersonCode: _manual ? toLatinDigits(fields['manualCode']!.text.trim()).toUpperCase() : null,
            employee: current?.employee,
            revision: revision,
            bankChanged: withBank && bankChanged,
            bankUnavailable: _bankUnavailable,
            operationalRoles:
                rolesChanged ? operationalRoles : current?.operationalRoles,
            operationalRolesChanged: rolesChanged,
            identityRequestId: current == null &&
                    widget.company?.isNotEmpty == true
                ? _identityRequestId
                : null,
            company: widget.company,
            kind: kind,
            displayName: displayName,
            firstName: sendNameParts ? _value('firstName') : null,
            lastName: sendNameParts ? _value('lastName') : null,
            roles: roles,
            // A new row under identity review was stored without it.
            nationality: _value('nationality'),
            residenceCountry: _value('residenceCountry'),
            foreignIdentifier: _value('foreignIdentifier'),
            nationalId: _value('nationality') != 'Iran' ? null : _createdHere && current!.identityReviewRequired
                ? current!.nationalId
                : _value('national'),
            mobile: _value('mobile'),
            phone: _value('phone'),
            email: _value('email'),
            website: _value('website'),
            province: _value('province'),
            city: _value('city'),
            address: _value('address'),
            postalCode: _value('postal'),
            bankName: bank('bank', current?.bankName),
            iban: bank('iban', current?.iban),
            accountNumber: bank('account', current?.accountNumber),
            birthDate: _value('birth'),
            employeeGender: _value('employeeGender'),
            dateOfJoining: _value('joiningDate'),
            fatherName: _value('fatherName'),
            birthCertificateNumber: _value('birthCertificate'),
            birthCertificateIssuePlace: _value('birthIssuePlace'),
            employmentType: _value('employment'),
            jobTitle: _value('job'),
            department: _value('department'),
            positionCode: _selectedPosition,
            description: _value('description'),
            aliasName: _value('alias'),
            managerName: _value('manager'),
            registrationNumber: _value('registration'),
            economicCode: _value('economic'),
            foundingDate: _value('founding'),
            secondaryPhone: _value('secondaryPhone'),
            creditLimit: canEditFinancial ? _number('credit') : null,
            openingBalance: canEditFinancial ? _number('opening') : null,
            balanceType: canEditFinancial &&
                    _value('balanceType') != (current?.balanceType ?? 'None')
                ? _value('balanceType') : null,
            cardNumber: bank('card', current?.cardNumber),
            accountHolder: bank('accountHolder', current?.accountHolder),
            region: _value('region'),
            neighborhood: _value('neighborhood'),
            plaque: _value('plaque'),
            unit: _value('unit'),
            latitude: coordinateValue(fields['latitude']!),
            longitude: coordinateValue(fields['longitude']!),
            employeeRoles: employeeRoles,
            detailGroups: selectedGroups,
          );
      var saved = await _send(draft);
      if (twoSteps) {
        if (!mounted) return;
        if (saved.pendingSync) {
          await _queuedNotice(bankLeftOut: true);
          if (mounted) _leave(true);
          return;
        }
        setState(() {
          current = saved;
          _createdHere = true;
          _selectedPosition = null;
        });
        withBank = true;
        saved = await _send(draft);
      }
      if (mounted) {
        if (saved.pendingSync) await _queuedNotice();
        if (mounted && (saved.identityReviewRequired || saved.codeReviewRequired)) {
          await showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              content: Text(saved.identityReviewRequired
                  ? 'پرونده ذخیره شد؛ تخصیص کد مشترک به بررسی هویت نیاز دارد.'
                  : 'پرونده ذخیره شد. کد جامع شخص نیازمند بررسی است.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('باشه'),
                ),
              ],
            ),
          );
        }
        if (mounted && saved.ignoredFields.isNotEmpty) {
          await _ignoredNotice(saved.ignoredFields);
        }
        if (mounted) _leave(true);
      }
    } on QueuedOfflineException {
      // Only a save without bank numbers can be queued.
      await _queuedNotice(
          bankLeftOut: current == null &&
              canEditFinancial &&
              _bankKeys.any(_bankEdited));
      if (mounted) Navigator.of(context).pop(true);
    } catch (failure) {
      if (mounted) {
        final message = _createdHere ? _bankFailed(failure) : failureMessage(failure);
        setState(() {
          error = message;
          saving = false;
          if (_isStale(failure)) stale = true;
        });
        if (_isStale(failure)) await _offerReload(message);
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<PartyProfile> _send(PartyProfile Function(String?) draft) async {
    final repository = context.read<PartyRepository>();
    Future<PartyProfile> send(String? revision) => repository.save(
        draft(revision),
        primaryRole: _effectiveRole,
        detailGroups: selectedGroups);
    try {
      return await send(current?.revision);
    } catch (failure) {
      // Changing the photo on this form moves the revision. It is safe to send
      // again only when nothing this form shows has changed on the server.
      if (!_isStale(failure) || !_showsPortrait || !mounted) rethrow;
      final fresh = await _freshRow();
      if (fresh == null ||
          fresh.revision == current!.revision ||
          !fresh.sameData(current!)) {
        rethrow;
      }
      current = fresh;
      return send(fresh.revision);
    }
  }

  static String _bankFailed(Object failure) {
    final reason = failure is ApiException && failure.code == bankOfflineCode
        ? 'اتصال را بررسی کنید و دوباره ذخیره کنید.'
        : failureMessage(failure);
    return 'پرونده شخص ذخیره شد، اما اطلاعات بانکی ذخیره نشد. $reason';
  }

  bool get _showsPortrait =>
      roles.contains(PartyRole.employee) && current?.id != null;

  static bool _isStale(Object failure) =>
      failure is ApiException &&
      (failure.kind == ApiFailureKind.conflict ||
          failure.message.contains('پس از باز شدن فرم'));

  bool _bankEdited(String key) =>
      fields[key]!.text.trim() != _initialBank[key];

  /// An untouched bank value goes back exactly as it was stored.
  String? _bankValue(String key, String? stored) {
    if (!_bankEdited(key)) return stored;
    final text = fields[key]!.text.trim();
    if (text.isEmpty) return null;
    return key == 'iban' ? normalizeIban(text) : text;
  }

  /// Checks that must hold even for fields that are scrolled out of the form.
  String? _inputProblem() {
    if (linked &&
        ((_value('employeeGender') == null &&
                (current?.employeeGender?.isNotEmpty ?? false)) ||
            (_value('birth') == null &&
                (current?.birthDate?.isNotEmpty ?? false)))) {
      return 'جنسیت و تاریخ تولد پرسنل را نمی‌توان خالی کرد.';
    }
    final latitude = fields['latitude']!.text.trim();
    final longitude = fields['longitude']!.text.trim();
    if ((latitude.isNotEmpty || longitude.isNotEmpty) &&
        ((coordinateValue(fields['latitude']!)?.abs() ?? 999) > 90 ||
            (coordinateValue(fields['longitude']!)?.abs() ?? 999) > 180)) {
      return 'عرض و طول جغرافیایی را هر دو و درست وارد کنید، یا هر دو را خالی بگذارید.';
    }
    if (!canEditFinancial) return null;
    if (_bankEdited('iban') && fields['iban']!.text.isNotEmpty) {
      final problem = ibanError(normalizeIban(fields['iban']!.text));
      if (problem != null) return problem;
      if (!normalizeIban(fields['iban']!.text).startsWith('IR')) {
        return ibanErrorMessage;
      }
    }
    if (_bankEdited('card')) {
      final problem = cardError(fields['card']!.text);
      if (problem != null) return problem;
    }
    if (_bankEdited('account')) {
      return accountError(fields['account']!.text, bank: _selectedBank);
    }
    return null;
  }

  BankOption? get _selectedBank =>
      _banks.where((bank) => bank.id == fields['bank']!.text).firstOrNull;

  Future<void> _ignoredNotice(List<String> keys) async {
    final names = {
      for (final key in keys) _ignoredFieldLabels[key] ?? 'بخشی از اطلاعات شغلی'
    }.join('، ');
    await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
              content: Text(
                  'بقیه تغییرات ذخیره شد، اما این موارد اعمال نشد: $names. این موارد در پرونده پرسنلی ویرایش می‌شوند.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('باشه')),
              ],
            ));
  }


  Future<void> _queuedNotice({bool bankLeftOut = false}) async {
    if (!mounted) return;
    await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
              content: Text(bankLeftOut
                  ? 'ذخیره روی گوشی انجام شد و هنوز به سرور ارسال نشده است. اطلاعات بانکی ذخیره نشد؛ پس از همگام‌سازی آن را در همین پرونده وارد کنید.'
                  : 'ذخیره روی گوشی انجام شد و هنوز به سرور ارسال نشده است'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('باشه')),
              ],
            ));
  }

  String? _value(String key) {
    var value = fields[key]!.text.trim();
    if (const {
      'national',
      'postal',
      'account',
      'card',
      'birthCertificate',
      'registration',
      'economic',
      'mobile',
      'phone',
      'secondaryPhone'
    }.contains(key)) {
      value = toLatinDigits(value);
    }
    if (key == 'website' && value.isNotEmpty) {
      value = OfficeInputValidation.website(value) ?? value;
    }
    return value.isEmpty ? null : value;
  }

  double? _number(String key) => double.tryParse(
        toLatinDigits(fields[key]!.text.trim()).replaceAll(',', ''),
      );

  @override
  void dispose() {
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final employee = roles.contains(PartyRole.employee);
    final personnelLayout = _newPersonnel;
    return PartyScopeGuard(child: PopScope(
        canPop: allowLeave || (!dirty && !saving),
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _confirmLeave();
        },
        child: AsoudFormPage(
          title: widget.pageTitle ??
              (current == null
                  ? 'ایجاد ${_roleLabel(widget.initialRole)}'
                  : 'ویرایش ${_roleLabel(widget.initialRole)}'),
          subtitle: 'فرم مشخصات و گروه تفصیلی',
          formKey: formKey,
          saving: saving,
          error: error,
          onCancel: _createdHere ? () => _leave(true) : null,
          onSave: _save,
          canSave: !_manual || _policy['can_assign_manual'] == true,
          children: [
            if (optionsError != null)
              TextButton(onPressed: _loadOptions, child: Text(optionsError!)),
            for (final warning in (options['warnings'] as List? ?? []))
              Text('$warning', style: const TextStyle(fontSize: 12)),
            if (_manual && _policy['can_assign_manual'] != true)
              const Text('مجوز تخصیص دستی کد شخص را ندارید.')
            else if (_manual)
              TextFormField(controller: fields['manualCode'], textDirection: TextDirection.ltr,
                decoration: AppFieldStyle.decoration(label: 'کد جامع دستی', required: true,
                  helperText: 'کد کامل را همراه پیشوند و پسوند وارد کنید.'),
                validator: (value) => (value ?? '').trim().isEmpty ? 'کد جامع شخص را وارد کنید.' : null)
            else if (current == null && kind == PartyKind.individual && _policy.isNotEmpty)
              const Text('کد جامع هنگام ثبت توسط سرور تعیین می‌شود.')
            else
              _AutomaticDetailCode(
              code: previewCode,
              groups: groups,
              selected: selectedGroups,
              loading: loadingGroups,
              existingPerson:
                  current != null && kind == PartyKind.individual,
            ),
            const SizedBox(height: 12),
            if (_showsPortrait)
              PersonnelPortraitFormSection(
                key: ValueKey(current!.id!),
                id: current!.id!,
              ),
            const AsoudSectionTitle(title: 'تکمیل اطلاعات'),
            AsoudSegmentedControl<PartyKind>(
              value: kind,
              options: const [
                AsoudSegmentedOption(
                    value: PartyKind.individual,
                    label: 'حقیقی',
                    icon: Icons.person_outline_rounded),
                AsoudSegmentedOption(
                    value: PartyKind.organization,
                    label: 'حقوقی',
                    icon: Icons.apartment_outlined),
              ],
              onChanged: (value) {
                if (employee && value == PartyKind.organization) return;
                setState(() {
                  kind = value;
                  dirty = true;
                });
              },
            ),
            const SizedBox(height: 12),
            _PrimaryRoleGrid(
                value: roles,
                locked: linked ? const {PartyRole.employee} : const {},
                onChanged: _changeRoles),
            if (linked)
              const Text(
                  'نقش پرسنل برای شخصی که پرونده پرسنلی دارد برداشته نمی‌شود.',
                  style: TextStyle(fontSize: 12, color: AsoudColors.muted)),
            const SizedBox(height: 10),
            if (employee)
              _AdditionalRoleSelector(
                value: operationalRoles,
                onChanged: (value) => setState(() {
                  operationalRoles = value;
                  dirty = true;
                }),
              ),
            const SizedBox(height: 14),
            AsoudFormSection(
              key: const ValueKey('main'),
              title: personnelLayout ? 'اطلاعات اصلی و هویتی' : 'اطلاعات اصلی',
              fieldGap: 14,
              children: [
                if (personnelLayout)
                  _pair(_input('lastName', 'نام خانوادگی', required: true),
                      _input('firstName', 'نام', required: true))
                else if (kind == PartyKind.individual)
                  _pair(_input('firstName', 'نام', required: true),
                      _input('lastName', 'نام خانوادگی', required: true))
                else ...[
                  _input('name', 'نام شرکت *', required: true),
                  _input('manager', 'نام مدیر شرکت'),
                ],
                _input('alias',
                    kind == PartyKind.individual ? 'نام مستعار' : 'نام تجاری'),
                _choice('nationality', 'country', kind == PartyKind.individual ? 'کشور تابعیت' : 'کشور ثبت'),
                if (fields['nationality']!.text != 'Iran')
                  _pair(_input('foreignIdentifier', 'شناسه خارجی'), _input('mobile', 'شماره موبایل'))
                else if (personnelLayout)
                  _pair(_input('national', 'کد ملی', hint: '۱۰ رقم'),
                      _input('mobile', 'شماره موبایل'))
                else
                  _pair(
                      _input(
                          'national',
                          kind == PartyKind.individual
                              ? 'کد ملی'
                              : 'شناسه ملی'),
                      _input('mobile', 'شماره موبایل')),
                if (current == null)
                  TextButton.icon(
                    onPressed:
                        saving || searchingExisting ? null : _existingPerson,
                    icon: const Icon(Icons.person_search_outlined),
                    label: Text(searchingExisting
                        ? 'در حال جست‌وجو...'
                        : 'استفاده از شخص موجود در همین دفتر'),
                  ),
                if (kind == PartyKind.organization)
                  _pair(_input('registration', 'شماره ثبت'),
                      _input('economic', 'کد اقتصادی')),
                if (kind == PartyKind.organization)
                  _dateInput('founding', 'تاریخ تأسیس'),
                if (kind == PartyKind.individual) ...[
                  _choice('employeeGender', 'gender', 'جنسیت', required: linked),
                  _dateInput('birth', 'تاریخ تولد', required: linked),
                  if (personnelLayout)
                    _pair(_input('birthCertificate', 'شماره شناسنامه'),
                        _input('fatherName', 'نام پدر'))
                  else ...[
                    _input('fatherName', 'نام پدر'),
                    _input('birthCertificate', 'شماره شناسنامه'),
                  ],
                  _input('birthIssuePlace', 'محل صدور'),
                ],
              ],
            ),
            AsoudFormSection(
              key: const ValueKey('راه‌های ارتباطی'),
              title: 'راه‌های ارتباطی',
              fieldGap: 14,
              children: [
                _pair(_input('phone', 'تلفن ثابت'),
                    _input('secondaryPhone', 'تلفن دوم')),
                _input('email', 'ایمیل اصلی'),
                _input('website', 'وب‌سایت'),
              ],
            ),
            AsoudFormSection(
              key: const ValueKey('آدرس و موقعیت'),
              title: 'آدرس و موقعیت',
              fieldGap: 14,
              children: [
                _choice('residenceCountry', 'country', 'کشور نشانی'),
                IranProvinceCityFields(
                  province: fields['province']!,
                  city: fields['city']!,
                  iran: fields['residenceCountry']!.text == 'Iran',
                  enabled: !saving,
                  load: () =>
                      GeoRepository(context.read<FrappeApiClient>()).provinces(),
                ),
                _input('address', 'نشانی کامل', lines: 2),
                _pair(
                    _input('region', 'منطقه'), _input('neighborhood', 'محله')),
                _pair(_input('plaque', 'پلاک'), _input('unit', 'واحد')),
                _input('postal', 'کد پستی'),
                CoordinateFields(
                    latitude: fields['latitude']!,
                    longitude: fields['longitude']!,
                    enabled: !saving),
              ],
            ),
            if (employee && kind == PartyKind.individual)
              AsoudFormSection(
              key: const ValueKey('اطلاعات شغلی و سازمانی'),
                  title: 'اطلاعات شغلی و سازمانی',
                  fieldGap: 14,
                  children: [
                    if (linked) ..._readOnlyEmployment() else ...[
                      _choice('employment', 'employment_type', 'نوع همکاری'),
                      _dateInput('joiningDate', 'تاریخ شروع همکاری'),
                      if (current?.positionCode == null) ...[
                        _choice('department', 'department', 'واحد سازمانی'),
                        _positionField(),
                        if (_selectedPosition != null)
                          Text('سمت (عنوان شغلی): ${_selectedDesignationLabel()}'),
                        if (_selectedPosition == null &&
                            fields['job']!.text.isNotEmpty)
                          Text(
                              'عنوان فعلی: ${organizationLabel(fields['job']!.text)}'),
                      ] else ...[
                        Text(
                            'واحد سازمانی: ${_departmentLabel(fields['department']!.text)}'),
                        Text('جایگاه: ${current!.positionLabel ?? ''}'),
                        const Text(
                            'تغییر انتساب موجود از مسیر ثبت تغییرات سازمانی انجام می‌شود.'),
                      ],
                      const Text(
                          'ثبت اولیه بدون جایگاه امکان‌پذیر است. برای انتساب جایگاه، جنسیت، تاریخ تولد و تاریخ شروع همکاری را تکمیل کنید.',
                          style:
                              TextStyle(fontSize: 12, color: AsoudColors.muted)),
                    ],
                  ]),
            if (canEditFinancial &&
                (personnelLayout ||
                    roles.contains(PartyRole.customer) ||
                    roles.contains(PartyRole.supplier) ||
                    (current?.openingBalance ?? 0) != 0 ||
                    (current?.creditLimit ?? 0) != 0))
              AsoudFormSection(
              key: const ValueKey('اطلاعات مالی'),title: 'اطلاعات مالی', fieldGap: 14, children: [
                _input('credit', 'سقف اعتبار (ریال)'),
                IgnorePointer(
                    child: _BalanceSection(
                  value: fields['balanceType']!.text,
                  amountController: fields['opening']!,
                  onChanged: (_) {},
                )),
                const Text(
                    'مانده قبلی حفظ می‌شود. ثبت یا اصلاح مانده اول دوره باید با دوره مالی و سند حسابداری از بخش حسابداری انجام شود.',
                    style: TextStyle(fontSize: 12, color: AsoudColors.muted)),
              ]),
            if (canEditFinancial)
              AsoudFormSection(
              key: const ValueKey('اطلاعات بانکی'),
                  title: 'اطلاعات بانکی',
                  fieldGap: 14,
                  children: _bankFields()),
            AsoudFormSection(
              key: const ValueKey('توضیحات'),title: 'توضیحات', children: [
              _input(
                  'description',
                  personnelLayout
                      ? 'توضیحات تکمیلی (اختیاری)'
                      : 'توضیحات تکمیلی',
                  lines: 3)
            ]),
            // Last, so that showing it does not collapse the sections above.
            if (stale)
              TextButton.icon(
                  onPressed: reloading || saving ? null : _reload,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(reloading
                      ? 'در حال دریافت...'
                      : 'دریافت اطلاعات تازه (جایگزین مقادیر فرم)')),
          ],
        )));
  }

  List<Widget> _readOnlyEmployment() {
    String known(String text) => text.trim().isEmpty ? 'ثبت نشده' : text;
    final type = fields['employment']!.text;
    final joined = fields['joiningDate']!.text;
    final position = current?.positionLabel ?? fields['job']!.text;
    return [
      Text(
          'واحد سازمانی: ${known(_departmentLabel(fields['department']!.text))}'),
      Text('جایگاه: ${known(organizationLabel(position))}'),
      Text('نوع همکاری: ${known(_employmentLabel(type))}'),
      Text(
          'تاریخ شروع همکاری: ${known(joined.isEmpty ? '' : formatJalaliIso(joined))}'),
      const Text('این اطلاعات در پرونده پرسنلی ویرایش می‌شوند.',
          style: TextStyle(fontSize: 12, color: AsoudColors.muted)),
    ];
  }

  List<Widget> _bankFields() {
    final enabled = !saving && !_bankUnavailable;
    final warnings = bankMismatchWarnings(
        banks: _banks,
        bankName: fields['bank']!.text,
        iban: fields['iban']!.text,
        cardNumber: fields['card']!.text);
    final client = context.read<FrappeApiClient>();
    String? untouched(String key, String? Function() check) =>
        _bankEdited(key) ? check() : null;
    return [
      if (_bankUnavailable)
        const Text(
            'شماره‌های بانکی این پرونده در دسترس نیست؛ با اتصال به سرور پرونده را دوباره باز کنید.',
            style: TextStyle(fontSize: 12, color: AsoudColors.muted)),
      if (linked)
        const Text(
            'حساب بانکی پرسنلی در پرونده پرسنلی ثبت می‌شود؛ این فیلدها اطلاعات مالی همین شخص در حسابداری است.',
            style: TextStyle(fontSize: 12, color: AsoudColors.muted)),
      BankPickerField(
          controller: fields['bank']!,
          label: 'نام بانک',
          enabled: enabled,
          load: () => (_bankRepository ??= BankRepository(client)).banks()),
      _input('accountHolder', 'نام صاحب حساب'),
      IbanField(
          controller: fields['iban']!,
          enabled: enabled,
          onChanged: (_) => setState(() {}),
          validator: (value) => untouched(
              'iban',
              () => (value ?? '').isEmpty
                  ? null
                  : ibanError('IR$value') ??
                      (value!.length == 24 ? null : ibanErrorMessage))),
      AccountNumberField(
          controller: fields['account']!,
          bank: _selectedBank,
          enabled: enabled,
          validator: (value) => untouched('account',
              () => accountError(value ?? '', bank: _selectedBank))),
      CardNumberField(
          controller: fields['card']!,
          enabled: enabled,
          onChanged: (_) => setState(() {}),
          validator: (value) =>
              untouched('card', () => cardError(value ?? ''))),
      for (final warning in warnings)
        Text(warning.message,
            style: const TextStyle(fontSize: 12, color: AsoudColors.warning)),
    ];
  }

  Widget _pair(Widget first, Widget second) => LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          // An eleven-digit mobile number needs half of this width.
          if (constraints.maxWidth < 300 * scale) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  first,
                  const SizedBox(height: 14),
                  second,
                ]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: first),
            const SizedBox(width: 12),
            Expanded(child: second),
          ]);
        },
      );

  Widget _input(String key, String label,
      {bool required = false, int lines = 1, String? hint}) {
    final identifier = const {
      'national',
      'postal',
      'birthCertificate',
      'registration',
      'economic',
      'plaque',
      'unit',
    }.contains(key) && !(key == 'postal' && fields['residenceCountry']!.text != 'Iran');
    final phone = const {'mobile', 'phone', 'secondaryPhone'}.contains(key);
    final money = const {'credit', 'opening'}.contains(key);
    final latin = identifier ||
        phone ||
        money ||
        const {'email', 'website'}.contains(key);
    final limit = switch (key) {
      'national' => kind == PartyKind.individual ? 10 : 11,
      'postal' => fields['residenceCountry']!.text == 'Iran' ? 10 : 140,
      'registration' || 'economic' => 20,
      _ => null,
    };
    return AppTextField(
      controller: fields[key]!,
      label: label,
      hint: hint,
      labelOutside: true,
      inputMinHeight: AsoudFormStyle.uniformInputHeight,
      required: required,
      maxLines: lines,
      enabled: !saving &&
          (!money || canEditFinancial) &&
          (key != 'accountHolder' || !_bankUnavailable),
      ltr: latin,
      maxLength: limit,
      counterText: limit == null ? null : '',
      hintLocales: latin ? const [Locale('en')] : const [Locale('fa')],
      keyboardType: phone
          ? TextInputType.phone
          : key == 'email' || key == 'website'
              ? TextInputType.emailAddress
              : identifier || money
                  ? TextInputType.number
                  : lines > 1
                      ? TextInputType.multiline
                      : TextInputType.text,
      inputFormatters: [
        if (identifier)
          TextInputFormatter.withFunction((oldValue, value) =>
              value.copyWith(text: toLatinDigits(value.text))),
        if (identifier) FilteringTextInputFormatter.digitsOnly,
        if (money) _AmountFormatter(),
        if (limit != null) LengthLimitingTextInputFormatter(limit),
      ],
      validator: (value) {
        final text = (value ?? '').trim();
        if (required && text.isEmpty) return 'این فیلد الزامی است.';
        if (text.isEmpty) return null;
        if (key == 'national') {
          if (kind == current?.kind &&
              toLatinDigits(text) ==
                  toLatinDigits(current?.nationalId ?? '')) {
            return null;
          }
          return OfficeInputValidation.nationalId(text,
              legal: kind == PartyKind.organization);
        }
        if (money && !_validAmount(text)) {
          return 'مبلغ معتبر و غیرمنفی وارد کنید.';
        }
        if (key == 'foreignIdentifier' && !RegExp(r'^[A-Za-z0-9][A-Za-z0-9./-]{1,49}$').hasMatch(toLatinDigits(text))) {
          return 'شناسه خارجی معتبر بین ۲ تا ۵۰ نویسه وارد کنید.';
        }
        if (key == 'postal' && fields['residenceCountry']!.text == 'Iran' && text != current?.postalCode) {
          return OfficeInputValidation.postalCode(text);
        }
        if (key == 'mobile' && text != current?.mobile) {
          if (fields['residenceCountry']!.text != 'Iran' && RegExp(r'^\+[1-9][0-9]{6,14}$').hasMatch(toLatinDigits(text))) return null;
          return IdentityValidators.mobile(text);
        }
        if (key == 'email') return IdentityValidators.email(text);
        if (key == 'website' &&
            text != (current?.website ?? '') &&
            OfficeInputValidation.website(text) == null) {
          return 'نشانی وب‌سایت معتبر نیست.';
        }
        return null;
      },
    );
  }

  Widget _dateInput(String key, String label, {bool required = false}) =>
      AsoudFormDateField(
          controller: fields[key]!,
          label: label,
          labelOutside: true,
          clearable: !required,
          required: required,
          enabled: !saving,
          errorText: key == 'birth' ? birthError : null);

  String _departmentLabel(String id) {
    final labels = options['department_labels'];
    return organizationLabel(labels is Map ? '${labels[id] ?? id}' : id);
  }

  /// Why there is nothing to pick, or what the list leaves out.
  String? _chartMessage(String department, bool empty) {
    final state = options['chart_jobs_state'];
    if (loadingOptions) return 'در حال دریافت جایگاه‌های سازمانی…';
    if (optionsError != null) return optionsError;
    if (options.isEmpty) return 'اطلاعات در دسترس نیست';
    if (state == 'not_permitted') {
      return 'دسترسی مجاز نیست: حساب شما جایگاه‌های سازمانی را نمی‌بیند.';
    }
    if (state == 'empty') {
      return 'هنوز جایگاهی در ساختار سازمانی تعریف نشده است.';
    }
    if (empty && department.isNotEmpty) {
      if ((options['chart_jobs'] as List? ?? []).whereType<Map>()
          .any((row) => row['department'] == department)) {
        return 'در این واحد جایگاه فعال با ظرفیت خالی وجود ندارد.';
      }
      return 'برای این واحد جایگاهی تعریف نشده است';
    }
    final unlinked = options['chart_jobs_unlinked'];
    if (unlinked is int && unlinked > 0) {
      return '${toPersianDigits('$unlinked')} جایگاه بدون واحد است و در این فهرست نمی‌آید.';
    }
    return null;
  }

  String _employmentLabel(String id) {
    final labels = options['employment_type_labels'];
    return labels is Map && labels[id] != null
        ? '${labels[id]}'
        : persianEmploymentTypeLabel(id);
  }

  Widget _positionField() {
    final department = fields['department']!.text;
    final rows = <String, String>{
      for (final row in (options['chart_jobs'] as List? ?? []).whereType<Map>())
        if (row['code'] is String &&
            row['department'] == department &&
            row['department_disabled'] != true &&
            (row['available_capacity'] is! num ||
                (row['available_capacity'] as num) > 0) &&
            department.isNotEmpty)
          row['code'] as String: organizationLabel('${row['title']}'),
    };
    return AppSelectField(
      label: 'جایگاه سازمانی',
      labelOutside: true,
      enabled: !saving && !loadingOptions && rows.isNotEmpty,
      value: _selectedPosition ?? '',
      displayValue: rows[_selectedPosition],
      hint: department.isEmpty
          ? 'ابتدا واحد سازمانی را انتخاب کنید'
          : rows.isEmpty
              ? 'جایگاهی برای انتخاب نیست'
              : 'انتخاب جایگاه',
      helperText: _chartMessage(department, rows.isEmpty),
      onPick: () => showAppOptionSheet(context,
          title: 'جایگاه سازمانی',
          current: _selectedPosition ?? '',
          searchable: true,
          options: [
            const AppOption('', 'بدون انتساب'),
            for (final row in rows.entries)
              AppOption(row.key, row.value),
          ]),
      onChanged: (value) => setState(() {
        _selectedPosition = value.isEmpty ? null : value;
        dirty = true;
      }),
    );
  }

  String _selectedDesignationLabel() {
    final row = (options['chart_jobs'] as List? ?? []).whereType<Map>()
        .where((row) => row['code'] == _selectedPosition).firstOrNull;
    final designation = row?['designation']?.toString() ?? '';
    final labels = options['job_title_labels'];
    return designation.isEmpty ? 'ثبت نشده' : designationDisplayLabel(
        labels is Map ? '${labels[designation] ?? designation}' : designation);
  }

  Widget _choice(String field, String source, String label,
      {bool required = false}) {
    final department = fields['department']!.text;
    final chart = (options['chart_jobs'] as List? ?? []).whereType<Map>();
    final choices = (options[source] as List? ?? [])
        .map((v) => '$v').toSet().toList();
    final value = fields[field]!.text;
    String title(String id) {
      if (source == 'gender') return partyGenderLabel(id);
      if (source == 'employment_type') return _employmentLabel(id);
      if (source == 'department') {
        final labels = options['department_labels'];
        return organizationLabel(labels is Map ? '${labels[id] ?? id}' : id);
      }
      if (source == 'job_title') {
        final labels = options['job_title_labels'];
        return designationDisplayLabel(labels is Map ? '${labels[id] ?? id}' : id);
      }
      return id;
    }

    return AppSelectField(
        label: label,
        labelOutside: true,
        inputMinHeight: AsoudFormStyle.uniformInputHeight,
        enabled: !saving && !loadingOptions && (choices.isNotEmpty || value.isNotEmpty),
        value: value,
        required: required,
        displayValue: title(value),
        hint: choices.isEmpty ? 'گزینه‌ای در دسترس نیست' : 'انتخاب کنید',
        onPick: () =>
            showAppOptionSheet(context, title: label, current: value,
              searchable: true, options: [
              if (value.isNotEmpty) const AppOption('', 'پاک‌کردن انتخاب'),
              for (final id in choices) AppOption(id, title(id)),
            ]),
        onChanged: (value) => setState(() {
              if (field == 'department' && fields[field]!.text != value) {
                _selectedPosition = null;
              }
              fields[field]!.text = value;
              if (field == 'department' &&
                  department != value &&
                  value.isNotEmpty &&
                  chart.any((row) => row['designation'] == fields['job']!.text) &&
                  !chart.any((row) =>
                      row['department'] == value &&
                      row['designation'] == fields['job']!.text)) {
                fields['job']!.clear();
              }
              dirty = true;
            }),
        validator: required
            ? (value) => (value ?? '').isEmpty ? 'این فیلد الزامی است.' : null
            : null);
  }
}

const _bankKeys = ['bank', 'accountHolder', 'iban', 'account', 'card'];
const _operationalRoleNames = {
  'صندوق',
  'فروشنده',
  'تنخواه‌گردان',
  'بازاریاب'
};
const _ignoredFieldLabels = {
  'roles': 'نقش پرسنل',
  'department': 'واحد سازمانی',
  'job_title': 'سمت',
  'employment_type': 'نوع همکاری',
  'date_of_joining': 'تاریخ شروع همکاری',
  'position_code': 'جایگاه سازمانی',
};

bool _validAmount(String value) {
  final text = toLatinDigits(value)
      .replaceAll(',', '')
      .replaceAll('٬', '')
      .replaceAll('٫', '.');
  if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(text)) return false;
  final parts = text.split('.');
  final cents = BigInt.parse(parts.first) * BigInt.from(100) +
      BigInt.parse((parts.length > 1 ? parts.last : '').padRight(2, '0'));
  return cents <= BigInt.from(1000000000000000) * BigInt.from(100);
}

/// Formatting only; no floating-point financial calculations are performed here.
class _AmountFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue value) {
    String clean(String text) => toLatinDigits(text)
        .replaceAll(RegExp(r'[,٬]'), '')
        .replaceAll('٫', '.');
    final raw = clean(value.text);
    if (!RegExp(r'^\d*(?:\.\d{0,2})?$').hasMatch(raw)) return oldValue;
    final parts = raw.split('.');
    final grouped = parts.first
        .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
    final formatted = grouped + (parts.length > 1 ? '.${parts.last}' : '');
    final before = clean(value.text.substring(
            0, value.selection.baseOffset.clamp(0, value.text.length)))
        .length;
    var seen = 0, offset = 0;
    while (offset < formatted.length && seen < before) {
      if (formatted[offset] != ',') seen++;
      offset++;
    }
    return value.copyWith(
        text: formatted,
        selection: TextSelection.collapsed(offset: offset),
        composing: TextRange.empty);
  }
}

/// Gender ids are the server's records; only their labels are translated.
String partyGenderLabel(String? id) =>
    const {
      'Genderqueer': 'غیردودویی',
      'Non-Conforming': 'نامنطبق با جنسیت',
      'Prefer not to say': 'ترجیح می‌دهم نگویم',
      'Transgender': 'تراجنسیتی',
    }[id] ??
    persianGenderLabel(id);

String? _roleKey(PartyRole role) => switch (role) {
      PartyRole.customer => 'Customer',
      PartyRole.supplier => 'Supplier',
      PartyRole.employee => 'Employee',
      _ => null,
    };

String _roleLabel(PartyRole role) => switch (role) {
      PartyRole.customer => 'مشتری',
      PartyRole.supplier => 'تأمین‌کننده',
      PartyRole.employee => 'پرسنل',
      PartyRole.shareholder => 'سهام‌دار',
      PartyRole.other => 'شخص',
    };

class _AutomaticDetailCode extends StatelessWidget {
  const _AutomaticDetailCode(
      {required this.code,
      required this.groups,
      required this.selected,
      required this.loading,
      required this.existingPerson});
  final String? code;
  final List<DetailGroup> groups;
  final Set<String> selected;
  final bool loading;
  final bool existingPerson;
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const AsoudIconBox(
                  icon: Icons.tag_rounded,
                  color: AsoudColors.primary,
                  size: 38),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    const Text('کد تفصیلی',
                        style: TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    if (loading)
                      const LinearProgressIndicator()
                    else
                      Text(
                          code != null
                              ? (existingPerson
                                  ? toPersianDigits(code!)
                                  : code!)
                              : existingPerson
                                  ? 'ثبت نشده'
                                  : selected.isEmpty
                                      ? 'ابتدا گروه تفصیلی را تعریف کنید'
                                      : 'دریافت کد ممکن نشد',
                          textDirection: code == null
                              ? TextDirection.rtl
                              : TextDirection.ltr,
                          style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: AsoudColors.primary)),
                    Text(
                        groups
                            .where((g) => selected.contains(g.id))
                            .map((g) => g.title)
                            .join(' • '),
                        style: const TextStyle(
                            fontSize: 10, color: AsoudColors.muted)),
                  ])),
              const Icon(Icons.lock_outline_rounded,
                  size: 18, color: AsoudColors.muted),
            ])),
      );
}

class _AdditionalRoleSelector extends StatelessWidget {
  const _AdditionalRoleSelector({required this.value, required this.onChanged});
  final Set<String> value;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    const roles = [
      ('بازاریاب', Icons.campaign_outlined, AsoudColors.primary),
      ('تنخواه‌گردان', Icons.payments_outlined, AsoudColors.success),
      ('فروشنده', Icons.storefront_outlined, AsoudColors.purple),
      ('صندوق', Icons.account_balance_wallet_outlined, AsoudColors.primary),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('نقش‌های پرسنلی',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisExtent: MediaQuery.textScalerOf(context).scale(94),
          crossAxisSpacing: 6,
          children: roles.map((role) {
            final selected = value.contains(role.$1);
            return InkWell(
              onTap: () {
                final next = {...value};
                selected ? next.remove(role.$1) : next.add(role.$1);
                onChanged(next);
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
                decoration: BoxDecoration(
                  color:
                      selected ? role.$3.withValues(alpha: .09) : Colors.white,
                  border: Border.all(
                      color: selected ? role.$3 : AsoudColors.border),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(role.$2, size: 20, color: role.$3),
                      const SizedBox(height: 5),
                      // One line: a long name shrinks instead of breaking.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(role.$1,
                            style: const TextStyle(
                                fontSize: 10, fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(height: 3),
                      Icon(
                          selected
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded,
                          size: 14,
                          color: selected ? role.$3 : AsoudColors.muted),
                    ]),
              ),
            );
          }).toList(),
        ),
      ]),
    );
  }
}

class _PrimaryRoleGrid extends StatelessWidget {
  const _PrimaryRoleGrid(
      {required this.value,
      required this.onChanged,
      this.locked = const {}});
  final Set<PartyRole> value, locked;
  final ValueChanged<Set<PartyRole>> onChanged;
  @override
  Widget build(BuildContext context) {
    const options = [
      (
        PartyRole.customer,
        'مشتری',
        Icons.person_outline_rounded,
        AsoudColors.primary
      ),
      (
        PartyRole.supplier,
        'تأمین‌کننده',
        Icons.handshake_outlined,
        AsoudColors.success
      ),
      (PartyRole.employee, 'پرسنل', Icons.badge_outlined, AsoudColors.primary),
    ];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: .82,
      crossAxisSpacing: 8,
      mainAxisSpacing: 8,
      children: options.map((item) {
        final selected = value.contains(item.$1);
        return InkWell(
          onTap: () {
            if (selected && locked.contains(item.$1)) return;
            final next = {...value};
            selected ? next.remove(item.$1) : next.add(item.$1);
            if (next.isNotEmpty) onChanged(next);
          },
          borderRadius: BorderRadius.circular(11),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? item.$4.withValues(alpha: .08) : Colors.white,
              border: Border.all(
                color: selected ? item.$4 : AsoudColors.border,
              ),
              borderRadius: BorderRadius.circular(11),
            ),
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 15,
                color: selected ? item.$4 : AsoudColors.muted,
              ),
              const SizedBox(height: 5),
              AsoudIconBox(icon: item.$3, color: item.$4, size: 34),
              const SizedBox(height: 5),
              Text(
                item.$2,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ]),
          ),
        );
      }).toList(),
    );
  }
}

class _BalanceSection extends StatelessWidget {
  const _BalanceSection({
    required this.value,
    required this.amountController,
    required this.onChanged,
  });

  final String value;
  final TextEditingController amountController;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final type = const {'Debit', 'Credit'}.contains(value) ? value : 'None';
    final color = type == 'Debit'
        ? AsoudColors.success
        : type == 'Credit'
            ? AsoudColors.primary
            : AsoudColors.primary;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('مانده اول دوره هنگام استقرار',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
        const Text(
            'فقط در صورتی تکمیل شود که حساب در زمان شروع کار نرم‌افزار مانده دارد.',
            style: TextStyle(fontSize: 8, color: AsoudColors.muted)),
        const SizedBox(height: 8),
        Row(children: [
          _BalanceChoice(
              label: 'ندارد',
              value: 'None',
              selected: type == 'None',
              color: AsoudColors.primary,
              onTap: onChanged),
          const SizedBox(width: 5),
          _BalanceChoice(
              label: 'مانده بدهکار',
              value: 'Debit',
              selected: type == 'Debit',
              color: AsoudColors.success,
              onTap: onChanged),
          const SizedBox(width: 5),
          _BalanceChoice(
              label: 'مانده بستانکار',
              value: 'Credit',
              selected: type == 'Credit',
              color: AsoudColors.primary,
              onTap: onChanged),
        ]),
        const SizedBox(height: 8),
        AppTextField(
          controller: amountController,
          label: 'مبلغ',
          readOnly: true,
          enabled: type != 'None',
          ltr: true,
          keyboardType: TextInputType.number,
          suffixIcon: const Center(
            widthFactor: 1,
            child: Text('ریال',
                style: TextStyle(fontSize: 13, color: AsoudColors.muted)),
          ),
        ),
      ]),
    );
  }
}

class _BalanceChoice extends StatelessWidget {
  const _BalanceChoice(
      {required this.label,
      required this.value,
      required this.selected,
      required this.color,
      required this.onTap});
  final String label, value;
  final bool selected;
  final Color color;
  final ValueChanged<String> onTap;
  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          onTap: () => onTap(value),
          borderRadius: BorderRadius.circular(9),
          child: Container(
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? color.withValues(alpha: .11) : Colors.white,
              border: Border.all(color: selected ? color : AsoudColors.border),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                    color: selected ? color : AsoudColors.muted)),
          ),
        ),
      );
}
