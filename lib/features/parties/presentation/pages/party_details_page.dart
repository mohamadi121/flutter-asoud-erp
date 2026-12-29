import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/utils/organization_labels.dart';
import '../../../../core/utils/persian_server_values.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/states.dart';
import '../../domain/entities/party_profile.dart';
import '../../domain/repositories/party_repository.dart';
import 'party_form_page.dart';
import 'party_related_section.dart';
import 'party_links_page.dart';
import 'party_scope_guard.dart';

/// Accounting's complete person record. HR must use its allowlisted API instead.
class PartyDetailsPage extends StatefulWidget {
  const PartyDetailsPage({required this.profile, super.key});
  final PartyProfile profile;

  @override
  State<PartyDetailsPage> createState() => _PartyDetailsPageState();
}

class _PartyDetailsPageState extends State<PartyDetailsPage> {
  late PartyProfile profile = widget.profile;
  bool loading = true;
  bool reviewing = false;
  bool checkingIdentity = false;
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _reload(); });
  }

  Future<void> _changeStatus(PartyDirectoryRepository repository) async {
    var enteredReason = '';
    final reasonForm = GlobalKey<FormState>();
    final reason = await showDialog<String>(context: context, builder: (dialog) => AlertDialog(
      title: Text(profile.disabled ? 'فعال‌سازی پرونده' : 'غیرفعال‌سازی پرونده'),
      content: Form(key: reasonForm, child: TextFormField(onChanged: (value) => enteredReason = value,
        maxLength: 500, validator: (value) => (value ?? '').trim().length < 3 ? 'دلیل را با حداقل ۳ نویسه وارد کنید.' : null,
        decoration: const InputDecoration(labelText: 'دلیل تغییر وضعیت'))),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('انصراف')),
        FilledButton(onPressed: () { if (reasonForm.currentState!.validate()) Navigator.pop(dialog, enteredReason.trim()); },
          child: const Text('ثبت'))],
    ));
    if (reason == null || !mounted) return;
    setState(() => loading = true);
    try {
      await repository.setStatus(profile, !profile.disabled, reason);
      if (mounted) await _reload();
    } catch (failure) {
      if (mounted) setState(() { loading = false; error = failureMessage(failure); });
    }
  }

  Future<void> _nativeAction(String method, Map<String, String> arguments) async {
    try {
      if (method == 'launchUri') {
        if (!await launchUrl(Uri.parse(arguments['uri']!), mode: LaunchMode.externalApplication)) {
          throw StateError('No application');
        }
        return;
      }
      await const MethodChannel('ir.asoud.asoud_erp/actions').invokeMethod<void>(method, arguments);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('این عملیات در این دستگاه در دسترس نیست.')));
    }
  }

  String get _publicContact => [profile.displayName, profile.mobile, profile.phone, profile.email, profile.address]
      .whereType<String>().where((value) => value.isNotEmpty).join('\n');

  Future<void> _edit() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
          builder: (_) => PartyFormPage(
                company: profile.company,
                profile: profile,
                initialKind: profile.kind,
                initialRole: profile.roles.firstOrNull ?? PartyRole.other,
                pageTitle: 'ویرایش اطلاعات شخص',
              )),
    );
    if (changed != true || !mounted) return;
    await _reload();
  }

  Future<void> _reload() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final repository = context.read<PartyRepository>();
      final Object directory = repository;
      final PartyProfile? updated;
      if (directory is PartyDirectoryRepository && profile.company != null && profile.id != null) {
        updated = await directory.getParty(profile.company!, profile.id!);
      } else {
        updated = (await repository.list(company: profile.company))
            .where((p) => p.id == profile.id).firstOrNull;
      }
      if (!mounted) return;
      setState(() {
        if (updated != null) {
          profile = updated;
        } else {
          error = 'پرونده در فهرست این دفتر پیدا نشد.';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() =>
            error = 'به‌روزرسانی نمایش پرونده انجام نشد. دوباره تلاش کنید.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _inspectIdentity(PartyIdentityReviewRepository repository) async {
    final id = profile.id;
    final company = profile.company;
    if (id == null || company == null || reviewing || !profile.canReviewIdentity) return;
    setState(() {
      reviewing = true;
      checkingIdentity = true;
      error = null;
    });
    try {
      final options = await repository.identityReviewOptions(company, id);
      if (!mounted) return;
      setState(() => checkingIdentity = false);
      final selected = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ListTile(
                leading: const AsoudIconBox(icon: Icons.verified_user_outlined, color: AsoudColors.primary),
                title: Text('بررسی هویت ${profile.displayName}'),
                subtitle: const Text('پس از بررسی مدارک، تصمیم را ثبت کنید. پروندهٔ هر دفتر جدا باقی می‌ماند.'),
              ),
              if (!options.canConfirm && options.sources.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('برای تأیید، کد ملی معتبر لازم است. در صورت وجود پروندهٔ مرتبط، هویت مرجع باید قبلاً تأیید شده باشد و به هر دو دفتر دسترسی داشته باشید.'),
                ),
              for (final source in options.sources)
                Card(
                  color: Colors.white,
                  child: ListTile(
                    leading: const AsoudIconBox(icon: Icons.link_rounded, color: AsoudColors.success),
                    title: Text('پیوند به هویت ${source.name}'),
                    subtitle: Text(source.office),
                    onTap: () => Navigator.pop(context, source.id),
                  ),
                ),
              if (options.canConfirm)
                FilledButton(
                  onPressed: () => Navigator.pop(context, ''),
                  child: const Text('تأیید هویت این شخص'),
                ),
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
            ]),
          ),
        ),
      );
      if (selected == null || !mounted) return;
      setState(() => checkingIdentity = true);
      await repository.reviewIdentity(id, source: selected.isEmpty ? null : selected);
      if (!mounted) return;
      await _reload();
    } catch (failure) {
      if (mounted) setState(() => error = failureMessage(failure));
    } finally {
      if (mounted) {
        setState(() {
          reviewing = false;
          checkingIdentity = false;
        });
      }
    }
  }

  Widget? _identityAction(BuildContext context) {
    final repository = profile.canReviewIdentity ? context.read<PartyRepository?>() : null;
    if (repository is! PartyIdentityReviewRepository) return null;
    final reviewer = repository as PartyIdentityReviewRepository;
    if (!reviewer.supportsOnlineIdentityReview) return null;
    return IconButton(
      tooltip: 'بررسی هویت',
      onPressed: loading || reviewing ? null : () => _inspectIdentity(reviewer),
      icon: const Icon(Icons.fact_check_outlined, color: AsoudColors.primary),
    );
  }

  Widget _identityCard() {
    final code = profile.codeReviewRequired
        ? 'نیازمند بررسی'
        : personnelDisplayCode(profile.sharedPersonCode);
    return Card(
      color: Colors.white,
      child: ListTile(
        leading: AsoudIconBox(
          icon: Icons.verified_user_outlined,
          color: partyIdentityColor(profile.identityStatus),
        ),
        title: const Text('هویت مشترک شخص'),
        subtitle: Text('وضعیت: ${profile.identityStatus.label}\nکد مشترک: ${toPersianDigits(code ?? 'ثبت نشده')}'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PartyScopeGuard(child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AsoudHeader(
              title: 'پرونده شخص و شرکت', subtitle: 'اطلاعات ثبت‌شده',
              action: _identityAction(context)),
          body: SafeArea(
              child: error != null ? ErrorState(failure: error!, onRetry: _reload)
                : loading ? const Center(child: CircularProgressIndicator())
                : ListView(padding: const EdgeInsets.all(16), children: [
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(children: [
                      AsoudIconBox(
                          icon: profile.kind == PartyKind.organization
                              ? Icons.apartment_rounded
                              : Icons.person_outline_rounded,
                          color: AsoudColors.primary,
                          size: 56),
                      const SizedBox(height: 12),
                      Text(profile.displayName,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w800)),
                      Text(profile.kind == PartyKind.organization
                          ? 'حقوقی'
                          : 'حقیقی'),
                      Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
                        Chip(label: Text(profile.disabled ? 'غیرفعال' : 'فعال')),
                        if (profile.kind == PartyKind.individual)
                          Chip(label: Text(profile.identityStatus.label),
                            side: BorderSide(color: partyIdentityColor(profile.identityStatus))),
                      ]),
                      for (final detail in profile.floatingDetails)
                        Text(
                            '${detail.groupTitle ?? detail.groupId}: ${detail.code}'),
                    ]))),
            if (loading || checkingIdentity) const LinearProgressIndicator(),
            if (error != null)
              ErrorState(
                  failure: error!,
                  onRetry: loading ? null : _reload),
            _section(
                'اطلاعات اصلی',
                Icons.person_outline,
                {
                  'نام': profile.displayName,
                  'نام مستعار': profile.aliasName,
                  'کد ملی / شناسه ملی': profile.nationalId,
                  'نام مدیر': profile.managerName,
                  'شماره ثبت': profile.registrationNumber,
                  'کد اقتصادی': profile.economicCode,
                  'تاریخ تأسیس': profile.foundingDate == null
                      ? null
                      : formatJalaliIso(profile.foundingDate!),
                  'تاریخ تولد': profile.birthDate == null
                      ? null
                      : formatJalaliIso(profile.birthDate!),
                  'جنسیت': partyGenderLabel(profile.employeeGender),
                  'نام پدر': profile.fatherName,
                  'شماره شناسنامه': profile.birthCertificateNumber,
                  'محل صدور': profile.birthCertificateIssuePlace,
                },
                expanded: true),
            _section('راه‌های ارتباطی', Icons.call_outlined, {
              'موبایل': profile.mobile == null
                  ? null
                  : toPersianDigits(profile.mobile!),
              'تلفن': profile.phone == null ? null : toPersianDigits(profile.phone!),
              'تلفن دیگر': profile.secondaryPhone == null
                  ? null
                  : toPersianDigits(profile.secondaryPhone!),
              'ایمیل': profile.email,
              'وب‌سایت': profile.website,
            }),
            _section('نشانی و موقعیت', Icons.location_on_outlined, {
              'استان': profile.province,
              'شهر': profile.city,
              'نشانی': profile.address,
              'کد پستی': profile.postalCode,
              'منطقه': profile.region,
              'محله': profile.neighborhood,
              'پلاک': profile.plaque,
              'واحد': profile.unit,
              'عرض جغرافیایی': profile.latitude,
              'طول جغرافیایی': profile.longitude,
            }),
            if (profile.roles.contains(PartyRole.employee))
              _section('اطلاعات پرسنلی مشترک', Icons.badge_outlined, {
                'سمت': organizationLabel(
                    profile.positionLabel ?? profile.jobTitle),
                'واحد سازمانی': organizationLabel(profile.department),
                'نوع همکاری': persianEmploymentTypeLabel(
                    profile.employmentType ?? ''),
                'تاریخ شروع همکاری': (profile.dateOfJoining ?? '').isEmpty
                    ? null
                    : formatJalaliIso(profile.dateOfJoining!),
                'نقش‌های پرسنلی': (profile.operationalRoles ??
                        profile.employeeRoles.where(const {
                          'صندوق',
                          'فروشنده',
                          'تنخواه‌گردان',
                          'بازاریاب'
                        }.contains))
                    .join('، '),
              }),
            if (profile.kind == PartyKind.individual) _identityCard(),
            _section('اطلاعات مالی و بانکی', Icons.account_balance_outlined, {
              'نام بانک': _bank(profile.bankName),
              'شماره شبا': _bank(profile.iban),
              'شماره حساب': _bank(profile.accountNumber),
              'شماره کارت': _bank(profile.cardNumber),
              'صاحب حساب': _bank(profile.accountHolder),
              'سقف اعتبار': profile.creditLimit,
              'مانده اولیه': profile.openingBalance,
              'نوع مانده': profile.balanceType,
            }),
            _section('توضیحات', Icons.notes_outlined,
                {'توضیحات': profile.description}),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (profile.mobile?.isNotEmpty == true)
                TextButton.icon(icon: const Icon(Icons.call_outlined), label: const Text('تماس'),
                  onPressed: () => _nativeAction('launchUri', {'uri': Uri(scheme: 'tel', path: profile.mobile).toString()})),
              if (profile.latitude != null && profile.longitude != null)
                TextButton.icon(icon: const Icon(Icons.map_outlined), label: const Text('نقشه'),
                  onPressed: () => _nativeAction('launchUri', {'uri': 'https://www.google.com/maps/search/?api=1&query=${profile.latitude},${profile.longitude}'})),
              if (profile.allowedActions['export'] == true)
                TextButton.icon(icon: const Icon(Icons.copy_outlined), label: const Text('کپی اطلاعات تماس'),
                  onPressed: () => Clipboard.setData(ClipboardData(text: _publicContact))),
              if (profile.allowedActions['share'] == true)
                TextButton.icon(icon: const Icon(Icons.share_outlined), label: const Text('اشتراک اطلاعات تماس'),
                  onPressed: () => _nativeAction('shareText', {'text': _publicContact})),
              if (profile.allowedActions['read_codes'] == true)
                TextButton.icon(icon: const Icon(Icons.account_tree_outlined), label: const Text('کدهای تفصیلی'),
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PartyLinksPage(
                    profile: profile, repository: context.read<PartyRepository>())));
                  if (mounted) await _reload();
                }),
            ]),
            if (context.read<PartyRepository>() case final PartyDirectoryRepository directory)
              if (profile.allowedActions['read'] == true && profile.company != null && profile.id != null && !profile.id!.startsWith('LOCAL-')) ...[
                PartyRelatedSection(profile: profile, repository: directory),
                if (profile.allowedActions['change_status'] == true)
                  TextButton.icon(onPressed: () => _changeStatus(directory), icon: const Icon(Icons.power_settings_new),
                    label: Text(profile.disabled ? 'فعال‌سازی پرونده' : 'غیرفعال‌سازی پرونده')),
              ],
            FilledButton.icon(
                onPressed: loading || reviewing || error != null || profile.allowedActions['write'] != true ? null : _edit,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('ویرایش اطلاعات')),
          ])),
        ),
      ));

  /// Not permitted and not loaded are not the same as not recorded.
  String? _bank(String? value) {
    if (profile.bankHidden) return 'دسترسی مجاز نیست';
    if ((value ?? '').isEmpty && profile.bankUnavailable) {
      return 'اطلاعات در دسترس نیست';
    }
    return value;
  }

  Widget _section(String title, IconData icon, Map<String, Object?> fields,
          {bool expanded = false}) =>
      Card(
        child: ExpansionTile(
          key: PageStorageKey(title),
          initiallyExpanded: expanded,
          leading: AsoudIconBox(icon: icon, color: AsoudColors.primary),
          title:
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          childrenPadding: const EdgeInsets.all(16),
          children: [
            for (final field in fields.entries)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child: Text(field.key,
                                style:
                                    const TextStyle(color: AsoudColors.muted))),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Text(
                                field.value == null ||
                                        '${field.value}'.trim().isEmpty
                                    ? 'ثبت نشده'
                                    : '${field.value}',
                                softWrap: true)),
                      ])),
          ],
        ),
      );
}

Color partyIdentityColor(PersonIdentityStatus status) => switch (status) {
  PersonIdentityStatus.verified => AsoudColors.success,
  PersonIdentityStatus.pending => AsoudColors.primary,
  PersonIdentityStatus.review => AsoudColors.warning,
  PersonIdentityStatus.missing => AsoudColors.muted,
};
