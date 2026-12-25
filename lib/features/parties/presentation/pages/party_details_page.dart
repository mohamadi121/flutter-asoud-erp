import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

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

/// Accounting's complete person record. HR must use its allowlisted API instead.
class PartyDetailsPage extends StatefulWidget {
  const PartyDetailsPage({required this.profile, super.key});
  final PartyProfile profile;

  @override
  State<PartyDetailsPage> createState() => _PartyDetailsPageState();
}

class _PartyDetailsPageState extends State<PartyDetailsPage> {
  late PartyProfile profile = widget.profile;
  bool loading = false;
  bool reviewing = false;
  bool checkingIdentity = false;
  String? error;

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
      final items =
          await context.read<PartyRepository>().list(company: profile.company);
      final updated = items.where((p) => p.id == profile.id).firstOrNull;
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
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AsoudHeader(
              title: 'پرونده شخص و شرکت', subtitle: 'اطلاعات ثبت‌شده',
              action: _identityAction(context)),
          body: SafeArea(
              child: ListView(padding: const EdgeInsets.all(16), children: [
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
            FilledButton.icon(
                onPressed: loading || reviewing ? null : _edit,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('ویرایش اطلاعات')),
          ])),
        ),
      );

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
