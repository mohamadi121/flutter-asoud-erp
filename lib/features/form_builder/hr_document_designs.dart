import 'package:flutter/material.dart';

import '../../core/auth/capabilities.dart';
import '../../core/network/frappe_client.dart';
import '../hr/data/hr_contract_template_repository.dart';
import '../hr/presentation/pages/contracts/hr_contract_builder_page.dart';
import '../hr/presentation/pages/employment_certificate_template_builder_page.dart';
import '../hr/presentation/pages/hiring_orders_page.dart';
import '../hr/presentation/pages/personnel_introduction_letter_template_builder_page.dart';
import '../hr/presentation/pages/salary_change_orders_page.dart';

typedef HrDocumentDesign = ({String title, WidgetBuilder build});

/// Links to existing designs; these are not versioned Form DocType records.
List<HrDocumentDesign> hrDocumentDesigns(
    String company, Capabilities caps, FrappeApiClient client) {
  if (company.trim().isEmpty) return const [];
  return [
    if (caps.canManageContractTemplates)
      (
        title: 'قالب قرارداد کار',
        build: (_) => HrContractBuilderPage(
              company: company,
              repository: ServerHrContractTemplateRepository(client),
              canManageTemplate: true,
            ),
      ),
    if (caps.canManageCertificateTemplates)
      (
        title: 'قالب گواهی اشتغال به کار',
        build: (_) => EmploymentCertificateTemplateBuilderPage(
              company: company,
              canManageTemplate: true,
            ),
      ),
    if (caps.canManageIntroductionTemplates)
      (
        title: 'قالب معرفی‌نامه پرسنل',
        build: (_) => PersonnelIntroductionLetterTemplateBuilderPage(
              company: company,
              canManageTemplate: true,
            ),
      ),
    if (caps.canManageHiringTemplates)
      (
        title: 'قالب حکم استخدام',
        build: (_) => HiringOrdersPage(
              company: company,
              capabilities: caps,
              templateOnly: true,
            ),
      ),
    if (caps.canManageSalaryTemplates)
      (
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
