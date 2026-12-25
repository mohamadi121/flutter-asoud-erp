import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/widgets/asoud_form.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../../core/widgets/insert_field_drawer.dart';
import '../../../form_builder/form_editor/design/designer_order_item.dart';
import '../../../form_builder/form_editor/design/designer_preview_header.dart';
import '../../../form_builder/form_editor/design/designer_shell.dart';
import '../../../form_builder/form_editor/design/designer_status_banner.dart';
import '../../../../core/widgets/states.dart';
import '../../../../core/widgets/template_text.dart';
import '../../data/personnel_introduction_letter_repository.dart';

class PersonnelIntroductionLetterTemplateBuilderPage extends StatefulWidget {
  const PersonnelIntroductionLetterTemplateBuilderPage({
    required this.company,
    this.canManageTemplate = false,
    super.key,
  });
  final String company;
  final bool canManageTemplate;

  @override
  State<PersonnelIntroductionLetterTemplateBuilderPage> createState() =>
      _PersonnelIntroductionLetterTemplateBuilderPageState();
}

class _PersonnelIntroductionLetterTemplateBuilderPageState
    extends State<PersonnelIntroductionLetterTemplateBuilderPage> {
  late final PersonnelIntroductionLetterRepository _repository =
      RepositoryProvider.of<PersonnelIntroductionLetterRepository>(context, listen: false);

  bool _preview = false;
  bool _dirty = false;
  bool _actionError = false;
  String? _notice;
  bool _loading = true;
  String? _error;
  bool _saving = false;
  late bool _canManageTemplate = widget.canManageTemplate;
  String _workflow = '';
  List<IntroductionLetterWorkflowOption> _workflowOptions = const [];

  int _revision = 1;
  int? _publishedRevision;
  String _status = 'Draft';
  bool _requiredRecipient = true;
  bool _requiredPurpose = true;
  bool _hasExpiry = false;
  List<IntroductionLetterClause> _clauses = [];

  // Clause editing
  int? _expandedIndex = 0;
  int? _editingIndex;
  final _editTitleController = TextEditingController();
  final _editBodyController = TemplateTextController(_fieldLabels);

  // New clause
  bool _showNewClauseForm = false;
  final _newTitleController = TextEditingController();
  final _newBodyController = TemplateTextController(_fieldLabels);

  static const _fieldGroups = <String, List<Map<String, String>>>{
    'personnel': [
      {'label': 'نام و نام خانوادگی پرسنل', 'token': '{{employee.employee_name}}'},
      {'label': 'کد پرسنلی', 'token': '{{employee.employee_number}}'},
      {'label': 'کد ملی', 'token': '{{employee.national_id}}'},
      {'label': 'عنوان شغلی', 'token': '{{employee.designation}}'},
      {'label': 'واحد سازمانی', 'token': '{{employee.department}}'},
      {'label': 'تاریخ استخدام', 'token': '{{employee.date_of_joining}}'},
      {'label': 'محل خدمت', 'token': '{{employee.work_location}}'},
      {'label': 'شماره همراه', 'token': '{{employee.cell_number}}'},
      {'label': 'نشانی محل سکونت', 'token': '{{employee.current_address}}'},
    ],
    'company': [
      {'label': 'نام قانونی شرکت', 'token': '{{company.company_name}}'},
      {'label': 'نام نماینده قانونی', 'token': '{{company.representative}}'},
      {'label': 'سمت نماینده قانونی', 'token': '{{company.representative_position}}'},
      {'label': 'نشانی شرکت', 'token': '{{company.address}}'},
      {'label': 'تلفن شرکت', 'token': '{{company.phone}}'},
      {'label': 'شناسه ملی شرکت', 'token': '{{company.national_id}}'},
    ],
    'letter': [
      {'label': 'نام مرجع دریافت‌کننده', 'token': '{{letter.recipient}}'},
      {'label': 'هدف معرفی‌نامه', 'token': '{{letter.purpose}}'},
      {'label': 'توضیحات اختصاصی معرفی‌نامه', 'token': '{{letter.notes}}'},
      {'label': 'شماره معرفی‌نامه', 'token': '{{letter.number}}'},
      {'label': 'تاریخ صدور معرفی‌نامه', 'token': '{{letter.issue_date}}'},
      {'label': 'تاریخ اعتبار معرفی‌نامه', 'token': '{{letter.validity_date}}'},
      {'label': 'نام بانک مقصد', 'token': '{{letter.bank_name}}'},
      {'label': 'نام شعبه مقصد', 'token': '{{letter.branch_name}}'},
    ],
  };

  static final _fieldLabels = {
    for (final fields in _fieldGroups.values)
      for (final field in fields) field['token']!: field['label']!,
  };

  // Preview sample inputs
  final _previewRecipientController = TextEditingController(text: 'بانک ملت ـ شعبه مرکزی');
  final _previewPurposeController = TextEditingController(text: 'افتتاح حساب بانکی');
  final _previewPersonController = TextEditingController(text: 'علی محمدی');
  final _previewDateController = TextEditingController(text: '۱۴۰۵/۰۹/۳۰');

  @override
  void initState() {
    super.initState();
    _loadTemplate();
  }

  @override
  void dispose() {
    _editTitleController.dispose();
    _editBodyController.dispose();
    _newTitleController.dispose();
    _newBodyController.dispose();
    _previewRecipientController.dispose();
    _previewPurposeController.dispose();
    _previewPersonController.dispose();
    _previewDateController.dispose();
    super.dispose();
  }

  Future<void> _loadTemplate() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final tmpl = await _repository.getTemplate(company: widget.company);
      if (!mounted) return;
      if (!tmpl.canManageTemplate) {
        setState(() {
          _loading = false;
          _canManageTemplate = false;
          _error = 'دسترسی مدیریت قالب معرفی‌نامه برای شما فعال نیست.';
        });
        return;
      }
      setState(() {
        _canManageTemplate = tmpl.canManageTemplate;
        _workflow = tmpl.workflow;
        _workflowOptions = tmpl.workflowOptions;
        _revision = tmpl.revision;
        _status = tmpl.status;
        _requiredRecipient = tmpl.requiredRecipient;
        _requiredPurpose = tmpl.requiredPurpose;
        _hasExpiry = tmpl.hasExpiry;
        _clauses = List.from(tmpl.clauses);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = failureMessage(e);
      });
    }
  }

  void _beginEditClause(int index) {
    setState(() {
      _editingIndex = index;
      _expandedIndex = index;
      _editTitleController.text = _clauses[index].title;
      _editBodyController.loadSource(_clauses[index].body);
      _showNewClauseForm = false;
    });
  }

  void _saveEditClause() {
    final title = _editTitleController.text.trim();
    final body = _editBodyController.source;
    if (title.isEmpty || body.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('عنوان و متن بند را کامل کنید.')),
      );
      return;
    }

    setState(() {
      _clauses[_editingIndex!] = _clauses[_editingIndex!].copyWith(title: title, body: body);
      _editingIndex = null;
      _dirty = true;
    });
  }

  void _addNewClause() {
    final title = _newTitleController.text.trim();
    final body = _newBodyController.source;
    if (title.isEmpty || body.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('عنوان و متن بند را کامل کنید.')),
      );
      return;
    }

    final ids = _clauses.map((clause) => clause.id).toSet();
    var next = _clauses.length + 1;
    while (ids.contains('clause_$next')) { next++; }
    final newId = 'clause_$next';
    setState(() {
      _clauses.add(IntroductionLetterClause(id: newId, title: title, body: body, enabled: true));
      _showNewClauseForm = false;
      _newTitleController.clear();
      _newBodyController.clear();
      _expandedIndex = _clauses.length - 1;
      _dirty = true;
    });
  }

  void _moveClause(int fromIndex, int toIndex) {
    if (toIndex < 0 || toIndex >= _clauses.length) return;
    setState(() {
      final item = _clauses.removeAt(fromIndex);
      _clauses.insert(toIndex, item);
      _expandedIndex = toIndex;
      _dirty = true;
      _editingIndex = null;
    });
  }


  // The formal renderer only receives these families from save_draft.
  // Keep old labels for reading legacy clauses, but don't insert unbound tokens.
  static const _unboundTokens = {
    '{{employee.cell_number}}', '{{employee.current_address}}',
    '{{company.address}}', '{{company.phone}}', '{{company.national_id}}',
  };

  Future<void> _showPlaceholderPicker(TemplateTextController controller) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => InsertFieldDrawer(
        catalog: {
          for (final entry in _fieldGroups.entries)
            entry.key: [
              for (final field in entry.value)
                if (!_unboundTokens.contains(field['token'])) field['token']!,
            ],
        },
        groupLabels: const {
          'personnel': 'اطلاعات پرسنل',
          'company': 'مشخصات شرکت',
          'letter': 'اطلاعات معرفی‌نامه',
        },
        fieldLabel: (token) => _fieldLabels[token]!,
        resolveTag: (_, token) => token,
        onFieldSelected: controller.insertToken,
      ),
    );
  }

  bool _applyOpenClause() {
    if (_editingIndex != null) {
      _saveEditClause();
      return _editingIndex == null;
    }
    if (_showNewClauseForm) {
      _addNewClause();
      return !_showNewClauseForm;
    }
    return true;
  }

  bool get _hasOpenClause => _editingIndex != null || _showNewClauseForm;

  void _togglePreview() {
    if (_loading || _error != null || _saving) return;
    if (!_preview && !_applyOpenClause()) return;
    setState(() => _preview = !_preview);
  }

  Future<void> _back() async {
    if (_saving) return;
    if (_preview) {
      _togglePreview();
      return;
    }
    if (_dirty || _hasOpenClause) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('تغییرات ذخیره نشده'),
          content: const Text('بدون ذخیره از طراح معرفی‌نامه خارج می‌شوید؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ادامه ویرایش')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('خروج بدون ذخیره')),
          ],
        ),
      );
      if (!mounted || leave != true) return;
    }
    Navigator.pop(context);
  }

  void _updateSetting(VoidCallback update) => setState(() {
    update();
    _dirty = true;
  });

  void _acceptTemplate(PersonnelIntroductionTemplate result, String notice) {
    setState(() {
      _revision = result.revision;
      _publishedRevision = null;
      _status = result.status;
      _clauses = List.of(result.clauses);
      _requiredRecipient = result.requiredRecipient;
      _requiredPurpose = result.requiredPurpose;
      _hasExpiry = result.hasExpiry;
      _workflow = result.workflow;
      _dirty = false;
      _notice = notice;
      _actionError = false;
      _saving = false;
    });
  }

  void _showActionError(Object error) {
    setState(() {
      _saving = false;
      _actionError = true;
      _notice = failureMessage(error);
    });
  }

  Future<void> _saveDraft() async {
    if (!_canManageTemplate || _saving || !_applyOpenClause()) return;
    setState(() {
      _saving = true;
      _notice = null;
    });
    try {
      final result = await _repository.saveTemplateDraft(
        company: widget.company,
        revision: _revision,
        clauses: List.of(_clauses),
        requiredRecipient: _requiredRecipient,
        requiredPurpose: _requiredPurpose,
        hasExpiry: _hasExpiry,
        workflow: _workflow,
      );
      if (mounted) _acceptTemplate(result, 'پیش‌نویس قالب با موفقیت ذخیره شد.');
    } catch (error) {
      if (mounted) _showActionError(error);
    }
  }

  Future<void> _publish() async {
    if (!_canManageTemplate || _saving || _dirty || _hasOpenClause) return;
    setState(() {
      _saving = true;
      _notice = null;
    });
    try {
      final result = await _repository.publishTemplate(
        company: widget.company,
        revision: _revision,
      );
      if (!mounted) return;
      setState(() {
        // Publication returns the public version, not the draft lock revision.
        _publishedRevision = result.revision;
        _status = result.status;
        _saving = false;
        _actionError = false;
        _notice = 'قالب معرفی‌نامه با موفقیت منتشر شد.';
      });
    } catch (error) {
      if (mounted) _showActionError(error);
    }
  }

  Widget _buildSettingsSection() => AsoudFormSection(
    title: 'تنظیمات قالب معرفی‌نامه',
    collapsible: false,
    leading: const AsoudIconBox(icon: Icons.tune, color: AsoudColors.primary),
    children: [
      CheckboxListTile(
        value: _requiredRecipient, dense: true, contentPadding: EdgeInsets.zero,
        title: const Text('تعیین مخاطب هنگام صدور الزامی باشد'),
        onChanged: (value) => _updateSetting(() => _requiredRecipient = value ?? true),
      ),
      CheckboxListTile(
        value: _requiredPurpose, dense: true, contentPadding: EdgeInsets.zero,
        title: const Text('تعیین هدف معرفی‌نامه الزامی باشد'),
        onChanged: (value) => _updateSetting(() => _requiredPurpose = value ?? true),
      ),
      CheckboxListTile(
        value: _hasExpiry, dense: true, contentPadding: EdgeInsets.zero,
        title: const Text('نمایش تاریخ اعتبار معرفی‌نامه در پیش‌نمایش'),
        onChanged: (value) => _updateSetting(() => _hasExpiry = value ?? false),
      ),
      const Divider(),
      DropdownButtonFormField<String>(
        key: ValueKey(_revision),
        initialValue: _workflow,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'گردش کار صدور'),
        items: [
          const DropdownMenuItem(value: '', child: Text('صدور مستقیم طبق سیاست منابع انسانی', overflow: TextOverflow.ellipsis)),
          if (_workflow.isNotEmpty && !_workflowOptions.any((option) => option.name == _workflow))
            DropdownMenuItem(value: _workflow, child: const Text('گردش کار تنظیم‌شده در دسترس نیست', overflow: TextOverflow.ellipsis)),
          ..._workflowOptions.map((option) => DropdownMenuItem(
            value: option.name, child: Text(option.title, overflow: TextOverflow.ellipsis),
          )),
        ],
        onChanged: _saving ? null : (value) => _updateSetting(() => _workflow = value ?? ''),
      ),
      const SizedBox(height: 10),
      const Text('شماره، تاریخ سند و مشخصات صادرکننده در مسیر صدور تکمیل می‌شوند. قالب متضمن ضمانت مالی یا افشای حقوق نیست.',
        style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
    ],
  );

  Widget _clauseEditor({required bool isNew}) {
    final body = isNew ? _newBodyController : _editBodyController;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AsoudFormField(controller: isNew ? _newTitleController : _editTitleController, label: 'عنوان بند'),
        TemplateTextInput(controller: body, label: 'متن بند'),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.add_circle_outline, size: 18),
          label: const Text('درج فیلد در متن بند'),
          onPressed: () => _showPlaceholderPicker(body),
        ),
        const SizedBox(height: 8),
        Row(spacing: 8, children: [
          Expanded(child: FilledButton(
            onPressed: isNew ? _addNewClause : _saveEditClause,
            child: Text(isNew ? 'افزودن بند' : 'ذخیره تغییرات'),
          )),
          Expanded(child: OutlinedButton(
            onPressed: () => setState(() {
              if (isNew) {
                _showNewClauseForm = false;
                _newTitleController.clear();
                _newBodyController.loadSource('');
              } else {
                _editingIndex = null;
              }
            }),
            child: const Text('انصراف'),
          )),
        ]),
      ],
    );
  }

  Widget _buildClauseCard(int index, IntroductionLetterClause clause) {
    final isEditing = _editingIndex == index;
    final isExpanded = _expandedIndex == index || isEditing;
    final displayBody = clause.body.replaceAllMapped(
      RegExp(r'\{\{[^{}\r\n]+\}\}'),
      (match) => '«${_fieldLabels[match[0]] ?? 'متغیر قدیمی'}»',
    );
    return Card(
      key: ValueKey(clause.id),
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            onTap: _hasOpenClause ? null : () => setState(() => _expandedIndex = isExpanded ? null : index),
            leading: CircleAvatar(radius: 15, backgroundColor: AsoudColors.primary.withValues(alpha: .1),
              child: Text(toPersianDigits('${index + 1}'), style: const TextStyle(fontSize: 12, color: AsoudColors.primary))),
            title: Text(clause.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            subtitle: clause.enabled ? null : const Text('غیرفعال'),
            trailing: Icon(isExpanded ? Icons.expand_less : Icons.expand_more),
          ),
          if (isExpanded) Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: isEditing ? _clauseEditor(isNew: false) : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(displayBody, style: const TextStyle(fontSize: 12, height: 1.8)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('بند فعال'),
                  value: clause.enabled,
                  onChanged: _hasOpenClause ? null : (enabled) => _updateSetting(
                    () => _clauses[index] = clause.copyWith(enabled: enabled),
                  ),
                ),
                Row(spacing: 8, children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: const Text('ویرایش'),
                    onPressed: _hasOpenClause ? null : () => _beginEditClause(index),
                  ),
                  if (_clauses.length > 1)
                    PopupMenuButton<String>(
                      tooltip: 'ترتیب بند',
                      enabled: !_hasOpenClause,
                      onSelected: (value) => _moveClause(index, index + (value == 'up' ? -1 : 1)),
                      itemBuilder: (_) => [
                        if (index > 0) const DesignerOrderItem.up(),
                        if (index < _clauses.length - 1) const DesignerOrderItem.down(),
                      ],
                    ),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClausesSection() => AsoudFormSection(
    title: 'بندهای متن معرفی‌نامه',
    collapsible: false,
    leading: const AsoudIconBox(icon: Icons.format_list_numbered, color: AsoudColors.primary),
    children: [
      for (var index = 0; index < _clauses.length; index++) _buildClauseCard(index, _clauses[index]),
      if (_showNewClauseForm)
        _clauseEditor(isNew: true)
      else
        OutlinedButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('افزودن بند جدید'),
          onPressed: _hasOpenClause ? null : () => setState(() => _showNewClauseForm = true),
        ),
    ],
  );
  Widget _buildPreviewTab() {
    String resolveTokens(String text) {
      final map = {
        '{{letter.recipient}}': _previewRecipientController.text,
        '{{letter.purpose}}': _previewPurposeController.text,
        '{{employee.employee_name}}': _previewPersonController.text,
        '{{letter.validity_date}}': _previewDateController.text,
        '{{employee.national_id}}': '[کد ملی]',
        '{{employee.employee_number}}': '[کد پرسنلی]',
        '{{employee.designation}}': '[عنوان شغلی]',
        '{{employee.department}}': '[واحد سازمانی]',
        '{{employee.work_location}}': '[محل خدمت]',
        '{{employee.date_of_joining}}': '[تاریخ استخدام]',
        '{{company.company_name}}': '[نام شرکت]',
        '{{company.representative}}': '[نماینده قانونی]',
        '{{company.representative_position}}': '[سمت نماینده]',
        '{{letter.notes}}': '[توضیحات اختصاصی]',
        '{{letter.number}}': '[شماره]',
        '{{letter.issue_date}}': '[تاریخ صدور]',
        '{{letter.bank_name}}': 'بانک ملت',
        '{{letter.branch_name}}': 'مرکزی',
        '[نام مرجع دریافت‌کننده]': _previewRecipientController.text,
        '[هدف معرفی‌نامه]': _previewPurposeController.text,
        '[نام و نام خانوادگی پرسنل]': _previewPersonController.text,
      };

      return text.replaceAllMapped(
        RegExp(r'\{\{[^{}\r\n]+\}\}|\[[^\[\]\r\n]+\]'),
        (match) => map[match[0]] ?? (match[0]!.startsWith('{{') ? '' : match[0]!),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DesignerPreviewHeader(
            title: 'پیش‌نمایش نمونهٔ معرفی‌نامه',
            subtitle: 'اطلاعات آزمایشی؛ بدون شماره، امضا و اعتبار رسمی',
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0.5,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('اطلاعات نمونه برای پیش‌نمایش سند', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _previewRecipientController,
                    decoration: const InputDecoration(
                      labelText: 'مخاطب نمونه',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _previewPurposeController,
                    decoration: const InputDecoration(
                      labelText: 'هدف نمونه',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _previewPersonController,
                    decoration: const InputDecoration(
                      labelText: 'نام پرسنل نمونه',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          DesignerPreviewFrame(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.corporate_fare, color: Color(0xFF2379BE), size: 22),
                    SizedBox(width: 8),
                    Text(
                      'سربرگ سازمان',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF243F60)),
                    ),
                  ],
                ),
                const Divider(height: 20),
                const Text(
                  'معرفی‌نامه پرسنل',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF243F60)),
                ),
                const SizedBox(height: 4),
                const Text(
                  'پیش‌نمایش قالب ـ فاقد اعتبار نهایی',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF9EACBC)),
                ),
                const SizedBox(height: 12),
                const Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    Text('شماره: [شماره معرفی‌نامه]', style: TextStyle(fontSize: 10, color: Color(0xFF62768C))),
                    Text('تاریخ: [تاریخ صدور]', style: TextStyle(fontSize: 10, color: Color(0xFF62768C))),
                  ],
                ),
                if (_hasExpiry) ...[
                  const SizedBox(height: 4),
                  Text(
                    'اعتبار تا: ${_previewDateController.text}',
                    style: const TextStyle(fontSize: 10, color: Color(0xFF62768C)),
                  ),
                ],
                const SizedBox(height: 14),
                for (int i = 0; i < _clauses.length; i++) ...[
                  if (_clauses[i].enabled) ...[
                    Text(
                      _clauses[i].title,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF243F60)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      resolveTokens(_clauses[i].body),
                      style: const TextStyle(fontSize: 11, height: 1.8, color: Color(0xFF42556B)),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
                const SizedBox(height: 24),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('نام و امضای مقام مجاز', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                    Text('مهر شرکت', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                  ],
                ),
                const Divider(height: 24),
                const Text(
                  'پابرگ و اطلاعات شرکت از تنظیمات مشترک چاپ ASOUD ERP',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 9, color: Color(0xFF748398)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text('چاپ و دریافت پی‌دی‌اف از صفحهٔ سند پرسنلی انجام می‌شود.',
            style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = !_loading && _error == null;
    final version = toPersianDigits('${_publishedRevision ?? _revision}');
    return PopScope(
      canPop: !_preview && !_saving && !_dirty && !_hasOpenClause,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: DesignerShell(
        title: 'قالب معرفی‌نامه پرسنل',
        subtitle: 'نسخهٔ $version · ${_status == 'Published' ? 'منتشرشده' : 'پیش‌نویس'}',
        previewMode: _preview,
        busy: _saving,
        showActions: ready,
        onBack: _back,
        onTogglePreview: _togglePreview,
        onSave: _saveDraft,
        body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
            ? ErrorState(failure: _error!, onRetry: _loadTemplate)
            : _preview
              ? _buildPreviewTab()
              : ListView(
                  padding: AsoudFormStyle.pagePadding,
                  children: [
                    if (_notice != null) DesignerStatusBanner(_notice!, isError: _actionError),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.publish_outlined, size: 18),
                        label: const Text('انتشار نسخه رسمی قالب'),
                        onPressed: _dirty || _hasOpenClause || _status == 'Published' ? null : _publish,
                      ),
                    ),
                    if (_dirty || _hasOpenClause)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text('برای انتشار، ابتدا پیش‌نویس را ذخیره کنید.',
                          style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
                      ),
                    _buildSettingsSection(),
                    _buildClausesSection(),
                  ],
                ),
      ),
    );
  }
}
