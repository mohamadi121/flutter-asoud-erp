import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/utils/failure_message.dart';
import '../../domain/repositories/office_repository.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/persian_server_values.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../domain/entities/office.dart';
import 'office_form_page.dart';
import 'person_policy_editor.dart';

class OfficeDetailsPage extends StatefulWidget {
  const OfficeDetailsPage(
      {required this.office, this.isActive = false, this.parentName, super.key});
  final Office office;
  final bool isActive;
  final String? parentName;
  @override
  State<OfficeDetailsPage> createState() => _OfficeDetailsPageState();
}

class _OfficeDetailsPageState extends State<OfficeDetailsPage> {
  late Office office = widget.office;
  String value(String? text) =>
      text?.trim().isNotEmpty == true ? text! : 'ثبت نشده';
  String get type => office.type == OfficeType.legal ? 'حقوقی' : 'حقیقی';

  late Map<String, dynamic> policy = office.codingPolicy;
  final _branch = TextEditingController();
  final _added = <String>[];
  bool _saving = false;

  @override
  void dispose() {
    _branch.dispose();
    super.dispose();
  }

  Future<void> addBranch() async {
    if (_saving || _branch.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      final repository = context.read<OfficeRepository>() as BranchRepository;
      final name = await repository.createBranch(office.companyId, _branch.text.trim());
      if (mounted) {
        _added.add(name);
        _branch.clear();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(error))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> edit() async {
    final result = await Navigator.of(context).push<Office>(MaterialPageRoute(
        builder: (_) =>
            OfficeFormPage(officeType: office.type, office: office)));
    if (mounted && result != null) {
      setState(() {
        office = result;
        if (result.codingPolicy.isNotEmpty) policy = result.codingPolicy;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AsoudHeader(
            title: 'مشاهده دفتر کار',
            subtitle: 'اطلاعات ثبت‌شده دفتر',
            action: PopupMenuButton<String>(
              onSelected: (action) {
                if (action == 'edit') {
                  edit();
                } else {
                  Navigator.pop(context);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: 'edit', child: Text('ویرایش اطلاعات دفتر')),
                PopupMenuItem(value: 'switch', child: Text('تغییر دفتر')),
              ],
            )),
        body: SafeArea(
            child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
              card(
                  Column(children: [
                    Row(children: [
                      const AsoudIconBox(
                          icon: Icons.domain_rounded,
                          color: AsoudColors.primary,
                          size: 72),
                      const SizedBox(width: 14),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(office.name,
                                style: const TextStyle(
                                    fontSize: 22, fontWeight: FontWeight.w900)),
                            const SizedBox(height: 8),
                            Text(value(office.ownerFullName),
                                style:
                                    const TextStyle(color: AsoudColors.muted)),
                            const SizedBox(height: 6),
                            Text(
                                [office.province, office.city]
                                    .whereType<String>()
                                    .where((s) => s.isNotEmpty)
                                    .join('، '),
                                style:
                                    const TextStyle(color: AsoudColors.muted)),
                          ])),
                    ]),
                    const SizedBox(height: 18),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (widget.isActive)
                        badge('دفتر فعال', Icons.check_circle_outline,
                            AsoudColors.success),
                      badge(type, Icons.person_outline, AsoudColors.primary),
                      badge('سال مالی ${value(office.fiscalYear)}',
                          Icons.calendar_month_outlined, AsoudColors.warning),
                    ]),
                  ]),
                  tinted: true),
              if (office.isGroup || office.parentCompany != null ||
                  office.branches.isNotEmpty || office.canCreateBranch ||
                  policy.isNotEmpty)
                section('ساختار سازمانی', Icons.account_tree_outlined, AsoudColors.primary, [
                  Text(office.isGroup ? 'گروه شرکت‌ها' : 'شرکت'),
                  if (office.parentCompany != null)
                    Text('گروه بالادستی  ${widget.parentName ?? office.parentCompany}'),
                  if (!office.isGroup && office.branches.isEmpty && _added.isEmpty)
                    const Text('شعبه‌ای برای این شرکت ثبت نشده است.'),
                  for (final name in {...office.branches, ..._added})
                    Text('شعبهٔ $name'),
                  if (office.canCreateBranch && !office.isGroup) ...[
                    TextField(controller: _branch, enabled: !_saving, maxLength: 140,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'نام شعبهٔ جدید')),
                    TextButton.icon(onPressed: _saving || _branch.text.trim().isEmpty ? null : addBranch,
                      icon: const Icon(Icons.add_business), label: const Text('ثبت شعبه در همین شرکت')),
                  ],
                ]),
              if (policy['source'] == 'floating_detail')
                section('سیاست کدگذاری', Icons.tag, AsoudColors.primary, [
                  const Text('کد جامع از تفصیلی شخص خوانده می‌شود.'),
                  if (policy['scope'] == 'site')
                    const Text('کد تفصیلی در کل سامانه یکتا است.'),
                  if (policy['start'] == 'group_code')
                    const Text('کد گروه، شمارهٔ آغازین و حداقل تعداد ارقام را تعیین می‌کند.'),
                  if (policy['allow_override'] == true)
                    const Text('شمارهٔ پرسنلی اختصاصی بر کد جامع اولویت دارد.'),
                  if (policy['allow_override'] == false)
                    const Text('کد جامع مبنای شمارهٔ پرسنلی جدید است.'),
                  if (policy['can_edit'] == true)
                    PersonPolicyEditor(policy: policy, save: (values) async {
                      final repo = context.read<OfficeRepository>() as PersonPolicyRepository;
                      final saved = await repo.savePolicy(office.companyId, values);
                      if (mounted) setState(() => policy = saved);
                      return saved;
                    }),
                ]),
              section('اطلاعات پایه', Icons.info_outline, AsoudColors.primary, [
                row([
                  ('نام دفتر', office.name),
                  ('نوع دفتر', type),
                  ('نام صاحب دفتر', office.ownerFullName)
                ]),
                const Divider(height: 24),
                row([
                  ('شناسه ملی', office.nationalId),
                  ('الگوی سرفصل',
                      office.chartTemplate == null
                          ? null
                          : persianChartTemplateLabel(office.chartTemplate)),
                  ('سال مالی', office.fiscalYear)
                ]),
              ]),
              section('وضعیت و فعالیت', Icons.monitor_heart_outlined,
                  AsoudColors.purple, [
                row([
                  ('شماره ثبت', office.registrationNumber),
                  ('ماهیت', office.activityType)
                ]),
              ]),
              section(
                  'موقعیت و تماس', Icons.phone_outlined, AsoudColors.success, [
                row([('استان', office.province), ('شهر', office.city)]),
                const Divider(height: 24),
                row([('تلفن', office.phone), ('ایمیل', office.email)]),
              ]),
              section(
                  'نشانی', Icons.location_on_outlined, AsoudColors.warning, [
                row([
                  ('نشانی', office.address),
                  ('کد پستی', office.postalCode)
                ]),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                        onPressed: edit,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('ویرایش اطلاعات دفتر',
                            textAlign: TextAlign.center))),
                const SizedBox(width: 8),
                Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.domain_outlined, size: 18),
                        label: const Text('تغییر دفتر',
                            textAlign: TextAlign.center))),
              ]),
            ])),
      );

  Widget badge(String text, IconData icon, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
            color: color.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(24)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(text,
              style: TextStyle(
                  fontSize: 10, color: color, fontWeight: FontWeight.w700)),
        ]),
      );
  Widget card(Widget child, {bool tinted = false}) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: tinted ? const Color(0xFFF5F8FF) : Colors.white,
            border: Border.all(color: AsoudColors.border),
            borderRadius: BorderRadius.circular(18)),
        child: child,
      );
  Widget section(
          String title, IconData icon, Color color, List<Widget> children) =>
      card(Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            AsoudIconBox(icon: icon, color: color, size: 30),
            const SizedBox(width: 8),
            Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w800)))
          ]),
          const SizedBox(height: 14),
          ...children,
        ],
      ));
  Widget row(List<(String, String?)> fields) =>
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final field in fields)
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(field.$1,
                            style: const TextStyle(
                                fontSize: 10, color: AsoudColors.muted)),
                        const SizedBox(height: 6),
                        Text(value(field.$2),
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700)),
                      ]))),
      ]);
}
