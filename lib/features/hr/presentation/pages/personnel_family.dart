part of 'personnel_page.dart';

const _relationships = {
  'Spouse': 'همسر',
  'Child': 'فرزند',
  'Parent': 'والد',
  'Other': 'سایر'
};
const _supplementaryStatuses = {
  'Covered': 'تحت پوشش',
  'Not Covered': 'فاقد پوشش',
  'Pending': 'در انتظار بررسی'
};

class _PersonnelFamilySummary extends StatelessWidget {
  const _PersonnelFamilySummary({required this.data, this.onEdit});
  final PersonnelBackground data;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CapRows(values: {
          'وضعیت تأهل':
              capText(_maritalOptions[data.settings['marital_status']]),
          if (data.settings['marital_status'] == 'Married')
            'تاریخ ازدواج': capDate('${data.settings['marriage_date'] ?? ''}'),
          'توضیحات خانوادگی':
              capText(data.settings['family_background']?.toString()),
          'تعداد فرزندان': capText(data.settings['children_count'] == null
              ? null
              : toPersianDigits('${data.settings['children_count']}')),
          'تعداد افراد تحت تکفل': capText(
              data.settings['dependents_count'] == null
                  ? null
                  : toPersianDigits('${data.settings['dependents_count']}')),
        }),
        if (onEdit != null)
          OutlinedButton.icon(
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('ویرایش وضعیت خانوادگی')),
        capSectionTitle('اعضای خانواده و افراد تحت تکفل'),
      ]);
}

class _PersonnelFamilySettings extends StatefulWidget {
  const _PersonnelFamilySettings(
      {required this.dossier, required this.data, required this.scope});
  final _PersonnelBackgroundEditorPage dossier;
  final PersonnelBackground data;
  final ({int office, int session})? scope;

  @override
  State<_PersonnelFamilySettings> createState() =>
      _PersonnelFamilySettingsState();
}

class _PersonnelFamilySettingsState extends State<_PersonnelFamilySettings> {
  final form = GlobalKey<FormState>();
  final request = newIdentityRequestId();
  late String marital = '${widget.data.settings['marital_status'] ?? ''}';
  late final date = TextEditingController(
      text: '${widget.data.settings['marriage_date'] ?? ''}');
  late final notes = TextEditingController(
      text: '${widget.data.settings['family_background'] ?? ''}');
  String? failure;
  String? previousPayload;
  String? retryKey;
  bool saving = false;

  @override
  void dispose() {
    date.dispose();
    notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (saving ||
        widget.scope != widget.dossier.repository.sessionScope ||
        form.currentState?.validate() != true) {
      return;
    }
    final old = widget.data.settings;
    final values = <String, dynamic>{
      if (marital != '${old['marital_status'] ?? ''}')
        'marital_status': marital.isEmpty ? null : marital,
      if (marital == 'Married' && date.text != '${old['marriage_date'] ?? ''}')
        'marriage_date': date.text.isEmpty ? null : date.text,
      if (notes.text.trim() != '${old['family_background'] ?? ''}'.trim())
        'family_background':
            notes.text.trim().isEmpty ? null : notes.text.trim(),
    };
    if (values.isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      saving = true;
      failure = null;
    });
    try {
      final fingerprint = jsonEncode(values);
      if (previousPayload != fingerprint) {
        retryKey = previousPayload == null ? request : newIdentityRequestId();
        previousPayload = fingerprint;
      }
      final next = await widget.dossier.repository.saveBackground(
          widget.dossier.personnelId, 'family',
          change: {'operation': 'settings', 'values': values},
          revision: widget.data.revision,
          requestId: retryKey!);
      if (!mounted) return;
      if (next.companyId != widget.data.companyId ||
          next.employeeId != widget.data.employeeId) {
        throw const ApiException.protocol();
      }
      Navigator.pop(context, next);
    } catch (error) {
      if (mounted) setState(() => failure = failureMessage(error));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.scope != widget.dossier.repository.sessionScope) {
      return Scaffold(
        appBar: _personnelHeader(context, 'وضعیت خانوادگی'),
        body: const Center(
            child: ErrorState(failure: FrappeClient.queueContextChanged)),
      );
    }
    return AsoudFormPage(
        title: 'وضعیت خانوادگی',
        header: _personnelHeader(context, 'وضعیت خانوادگی'),
        formKey: form,
        saving: saving,
        error: failure,
        onSave: _save,
        onCancel: () => Navigator.pop(context),
        children: [
          AsoudFormSection(
              title: 'اطلاعات خانوادگی',
              collapsible: false,
              children: [
                AppSelectField(
                    label: 'وضعیت تأهل',
                    labelOutside: true,
                    value: marital,
                    displayValue: _maritalOptions[marital],
                    enabled: !saving,
                    onPick: () => showAppOptionSheet(context,
                            title: 'وضعیت تأهل',
                            current: marital,
                            options: [
                              const AppOption('', 'ثبت نشده'),
                              for (final option in _maritalOptions.entries)
                                AppOption(option.key, option.value)
                            ]),
                    onChanged: (value) => setState(() => marital = value)),
                if (marital == 'Married')
                  AsoudFormDateField(
                      controller: date,
                      label: 'تاریخ ازدواج',
                      labelOutside: true,
                      clearable: true,
                      enabled: !saving),
                AppTextField(
                    controller: notes,
                    label: 'توضیحات خانوادگی',
                    labelOutside: true,
                    maxLines: 3,
                    enabled: !saving),
              ])
        ]);
  }
}
