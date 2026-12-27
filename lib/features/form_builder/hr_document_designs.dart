import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/auth/capabilities.dart';
import 'forms_page.dart';
import '../../core/network/frappe_client.dart';
import '../hr/data/hr_contract_template_repository.dart';
import '../hr/data/hr_contracts_repository.dart';
import '../hr/data/employment_certificate_repository.dart';
import '../hr/data/personnel_introduction_letter_repository.dart';
import '../hr/presentation/pages/contracts/hr_contract_builder_page.dart';
import '../hr/presentation/pages/contracts/hr_contract_issue_page.dart';
import '../hr/presentation/pages/contracts/hr_contracts_page.dart';
import '../hr/presentation/pages/employment_certificate_form_page.dart';
import '../hr/presentation/pages/employment_certificate_template_builder_page.dart';
import '../hr/presentation/pages/hiring_orders_page.dart';
import '../hr/presentation/pages/personnel_introduction_letter_template_builder_page.dart';
import '../hr/presentation/pages/personnel_introduction_letter_form_page.dart';
import '../hr/presentation/pages/salary_change_orders_page.dart';

typedef HrDocumentDesign = ({String family, String title, WidgetBuilder build});

/// Every management shortcut enters the central catalog; existing editors are
/// opened only by its authorized design registry below.
Future<void> openHrTemplateManagement(BuildContext context, String company) async {
  await Navigator.push<void>(context, MaterialPageRoute(builder: (_) =>
    VersionedFormsPage(company: company, initialKind: 'Document')));
}

/// Registration uses an operation already authorized by the server catalog.
/// The destination retains its own permission, publication and recipient checks.
Future<void> openHrDocumentForm(BuildContext context, String company, String target,
    {String? contractAction}) async {
  final client = context.read<FrappeApiClient>();
  final caps = target == 'hiring' ? await capabilitiesOf(context) : null;
  if (!context.mounted) return;
  final Widget destination = switch (target) {
    'contract' when contractAction != null => HrContractsPage(
      company: company, repository: ServerHrContractsRepository(client),
      templateRepository: ServerHrContractTemplateRepository(client),
      registrationAction: contractAction,
    ),
    'contract' => HrContractIssuePage(company: company,
      repository: ServerHrContractsRepository(client),
      templateRepository: ServerHrContractTemplateRepository(client)),
    'certificate' => RepositoryProvider<EmploymentCertificateRepository>.value(
      value: EmploymentCertificateRepository(client),
      child: EmploymentCertificateFormPage(company: company)),
    'introduction' => RepositoryProvider<PersonnelIntroductionLetterRepository>.value(
      value: FrappePersonnelIntroductionLetterRepository(client),
      child: PersonnelIntroductionLetterFormPage(company: company)),
    'hiring' => HiringOrdersPage(company: company, capabilities: caps!),
    'salary' => SalaryChangeOrdersPage(company: company, canIssue: true),
    _ => throw StateError('مسیر ثبت این سند پشتیبانی نمی‌شود.'),
  };
  await Navigator.push<Object?>(context, MaterialPageRoute(builder: (_) => destination));
}

/// Shortcuts to the existing designers, also used by persisted template rows.
List<HrDocumentDesign> hrDocumentDesigns(
    String company, Capabilities caps, FrappeApiClient client) {
  if (company.trim().isEmpty) return const [];
  return [
    if (caps.canManageContractTemplates)
      (
        family: 'contract',
        title: 'قالب قرارداد، تمدید و الحاقیه',
        build: (_) => HrContractBuilderPage(
              company: company,
              repository: ServerHrContractTemplateRepository(client),
              canManageTemplate: true,
            ),
      ),
    if (caps.canManageCertificateTemplates)
      (
        family: 'certificate',
        title: 'قالب گواهی اشتغال به کار',
        build: (_) => EmploymentCertificateTemplateBuilderPage(
              company: company,
              canManageTemplate: true,
            ),
      ),
    if (caps.canManageIntroductionTemplates)
      (
        family: 'introduction',
        title: 'قالب معرفی‌نامه پرسنل',
        build: (_) => PersonnelIntroductionLetterTemplateBuilderPage(
              company: company,
              canManageTemplate: true,
            ),
      ),
    if (caps.canManageHiringTemplates)
      (
        family: 'hiring',
        title: 'قالب حکم استخدام',
        build: (_) => HiringOrdersPage(
              company: company,
              capabilities: caps,
              templateOnly: true,
            ),
      ),
    if (caps.canManageSalaryTemplates)
      (
        family: 'salary',
        title: 'قالب حکم تغییر حقوق و مزایا',
        build: (_) => SalaryChangeOrdersPage(
              company: company,
              canDesign: true,
              initialMode: SalaryChangeOrdersMode.templateBuilder,
              templateOnly: true,
            ),
      ),
  ];
}
