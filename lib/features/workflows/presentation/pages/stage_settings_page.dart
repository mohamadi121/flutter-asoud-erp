import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/api_exception.dart';
import '../../../form_builder/form_repository.dart';
import '../../../form_builder/execution_settings.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/module_vocabulary.dart';
import '../../../../core/utils/persian_format.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../data/repositories/preview_fallback_workflow_repository.dart';
import '../../data/workflow_automation_repository.dart';
import '../../domain/entities/workflow_definition.dart';
import '../cubit/workflow_designer_cubit.dart';
import '../widgets/document_template_visuals.dart';
import '../widgets/stage_pickers.dart';
import '../widgets/stage_people_sheet.dart';
import '../widgets/workflow_form_builder.dart';
import 'create_document_settings_page.dart';
import 'automatic_action_page.dart';
import '../widgets/action_result_form_picker.dart';
import '../widgets/workflow_graph_geometry.dart';
import '../widgets/workflow_graph_canvas.dart';
import 'workflow_end_settings_page.dart';
import 'workflow_stage_settings_page.dart';
import '../../../form_builder/form_runtime/form_fields_view.dart';
import '../../../form_builder/form_editor/editor_page.dart';
import '../../../form_builder/form_runtime/form_preview_page.dart';
import '../../../../core/auth/capabilities.dart';
import '../../../../core/utils/failure_message.dart';
import '../widgets/stage_form_sheet.dart';

part 'stage_user_action.dart';
part 'stage_approval.dart';

/// Decision routes by stage type; the first one is the main route.
const _routeActions = {
  WorkflowStageType.userTask: ['Complete', 'Reject', 'Return'],
  WorkflowStageType.approval: ['Approve', 'Reject', 'Return'],
  WorkflowStageType.systemAction: ['Success', 'Error'],
};
const _labelActions = {
  'تأیید': 'Approve',
  'رد': 'Reject',
  'بازگشت برای اصلاح': 'Return',
  'ادامه': 'Complete',
  'موفقیت': 'Success',
  'خطا': 'Error',
};

/// Current exit routes of [stage]: action -> destination stage id.
Map<String, String> stageRoutes(WorkflowDesign design, WorkflowStage stage) {
  final actions = _routeActions[stage.type] ?? const <String>[];
  final routes = <String, String>{};
  for (final edge in design.transitions.where((e) => e.fromStage == stage.id)) {
    var action = edge.condition['action']?.toString() ?? '';
    if (action.isEmpty) action = _labelActions[edge.label] ?? '';
    if (action.isEmpty && actions.isNotEmpty) action = actions.first;
    routes.putIfAbsent(action, () => edge.toStage);
  }
  return routes;
}

String _routeActionLabel(String action) => switch (action) {
      'Approve' => 'تأیید',
      'Reject' => 'رد',
      'Return' => 'بازگشت برای اصلاح',
      'Complete' => 'ادامه',
      'Success' => 'موفقیت',
      'Error' => 'خطا',
      _ => action,
    };

/// Short Persian name of a stage type, used to disambiguate same-titled
/// destinations in the route pickers.
String _stageTypeLabel(WorkflowStageType type) => switch (type) {
      WorkflowStageType.userTask => 'اقدام کاربر',
      WorkflowStageType.approval => 'تأیید',
      WorkflowStageType.systemAction => 'اقدام خودکار',
      WorkflowStageType.condition => 'شرط',
      WorkflowStageType.wait => 'انتظار',
      WorkflowStageType.end => 'پایان فرایند',
      WorkflowStageType.start => 'شروع',
    };

/// Persian warnings for a stage's exit routes, checked before saving.
/// An empty target is the engine default (end / latest editable task) and is
/// not a problem. A correction loop (Return to an earlier task) is allowed;
/// only a main route that cycles without reaching an End is flagged.
List<String> routeProblems({
  required WorkflowDesign design,
  required WorkflowStage stage,
  required Map<String, String> routes,
}) {
  final actions = _routeActions[stage.type] ?? const <String>[];
  final problems = <String>[];
  final byId = {for (final item in design.stages) item.id: item};
  for (final action in actions) {
    final target = routes[action] ?? '';
    if (target.isEmpty) continue;
    final destination = byId[target];
    if (destination == null) {
      problems.add(
          'مقصد «${_routeActionLabel(action)}» به مرحله‌ای خارج از این گردش‌کار اشاره می‌کند؛ دوباره انتخاب کنید.');
    } else if (destination.id == stage.id) {
      problems.add('مقصد «${_routeActionLabel(action)}» نمی‌تواند خودِ این مرحله باشد.');
    } else if (destination.type == WorkflowStageType.start) {
      problems.add('مقصد «${_routeActionLabel(action)}» نمی‌تواند مرحلهٔ شروع باشد.');
    } else if (action == 'Return' && destination.type == WorkflowStageType.end) {
      problems.add(
          'مقصد بازگشت برای اصلاح نباید پایان فرایند باشد؛ یک ایستگاه قابل‌اجرای قبلی را انتخاب کنید.');
    } else if (action == 'Return' && destination.type == WorkflowStageType.wait) {
      problems.add(
          'مقصد بازگشت برای اصلاح باید یک ایستگاه قابل‌اجرا باشد؛ مرحلهٔ انتظار قابل اجرا نیست.');
    }
  }
  if (_mainRouteLoops(design, stage.id, override: routes)) {
    problems.add(
        'مسیرهای اصلی حلقه‌ای بدون خروج به پایان فرایند می‌سازند؛ یک مسیر باید به پایان برسد.');
  }
  return problems;
}

/// Follows the main route (Approve/Complete/Success) from [startId]; a cycle
/// that never reaches an End is an unintended endless loop. [override] holds
/// the routes being edited for the start stage, so a loop the user is fixing
/// is not flagged and one they create is.
bool _mainRouteLoops(WorkflowDesign design, String startId,
    {Map<String, String>? override}) {
  final byId = {for (final item in design.stages) item.id: item};
  final seen = <String>{};
  var current = startId;
  while (true) {
    final stage = byId[current];
    if (stage == null || stage.type == WorkflowStageType.end) return false;
    if (!seen.add(current)) return true;
    final actions = _routeActions[stage.type];
    if (actions == null) return false;
    final source = current == startId && override != null ? override : stageRoutes(design, stage);
    final target = source[actions.first] ?? '';
    if (target.isEmpty) return false;
    current = target;
  }
}

/// Settings of a user task, approval or automatic stage, laid out per type.
class StageSettingsPage extends StatefulWidget {
  const StageSettingsPage({
    required this.stage,
    required this.design,
    this.options,
    this.automation,
    this.onCommitted,
    super.key,
  });
  final WorkflowStage stage;
  final WorkflowDesign design;
  final WorkflowFormOptions? options;
  final WorkflowAutomationRepository? automation;
  final VoidCallback? onCommitted;

  @override
  State<StageSettingsPage> createState() => _StageSettingsPageState();
}

class _StageSettingsPageState extends State<StageSettingsPage> {
  late bool modernAutomaticAction =
      widget.stage.config['schema_version'] == 2 ||
          !widget.stage.config.containsKey('action_type');
  late final WorkflowAutomationRepository automation = widget.automation ??
      WorkflowAutomationRepository(context.read<FrappeApiClient>());
  Map<String, dynamic> get config => widget.stage.config;
  WorkflowStageType get type => widget.stage.type;
  String get prefix =>
      type == WorkflowStageType.approval ? 'approver' : 'assignee';
  String? get company => widget.design.workflow.company;
  List<WorkflowTargetOption> get departments =>
      widget.options?.departments ?? const [];
  List<WorkflowTargetOption> get employees =>
      widget.options?.employees ?? const [];
  List<String> get roles => widget.options?.roles ?? const [];

  late final title = TextEditingController(text: widget.stage.title);
  late final description = TextEditingController(
      text: (config['description'] ?? config['instructions'] ?? '').toString());
  late final deadline = TextEditingController(
      text: ((config['deadline_value'] as num?) ?? 0) == 0
          ? ''
          : config['deadline_value'].toString());
  late final message =
      TextEditingController(text: (config['message'] ?? '').toString());
  late final status =
      TextEditingController(text: (config['request_status'] ?? '').toString());
  late String deadlineUnit = config['deadline_unit']?.toString() ?? 'Day';

  // Responsible person.
  String ownerMode = 'role';
  String role = directManagerRole;
  OrgUnitChoice? unit;
  bool specificPerson = false;
  Set<String> selectedPeople = {};
  late final String initialApprovalOwner;
  String get approvalOwnerFingerprint => [ownerMode, role, unit?.kind,
      unit?.id, specificPerson, ...(selectedPeople.toList()..sort())].join('|');
  late String resultMode = config['result_mode']?.toString() ?? 'Simple';
  late FormMap? resultForm = config['result_form'] is Map ? formMap(config['result_form']) : null;
  late FormMap resultSchema = config['result_schema'] is Map ? formMap(config['result_schema']) : {};
  late bool addActionAttachments = config['allow_add_attachments'] == true;
  late bool allowOriginalAccess = config['allow_original_access'] != false;
  late bool allowReassign = config['allow_reassign'] == true;
  bool selectingActionForm = false;
  String actionBasis = 'Subject', actionSubject = 'Initiator', actionEmployeeField = '', roleScope = 'Company';
  List<FormMap> sourceEmployeeFields = [];
  bool loadingEmployeeFields = false;
  late bool hasDeadline = ((config['deadline_value'] as num?) ?? 0) > 0;
  late final TextEditingController reminder = TextEditingController(
      text: ((config['reminder_before_minutes'] as num?) ?? 0) == 0
          ? ''
          : (config['reminder_before_minutes'] as num).toString());
  late Set<String> escalationRoles =
      ((config['escalation_roles'] as List?) ?? const [])
          .map((item) => item.toString())
          .toSet();
  late bool reassignOnOverdue = config['reassign_on_overdue'] == true;

  // Decisions and extra settings.
  late bool allowReject =
      config['allow_reject'] ?? (type == WorkflowStageType.approval);
  late bool allowReturn =
      config['allow_return'] ?? (type == WorkflowStageType.approval);
  final bool rejectComment = true;
  late bool commentRequired = config['comment_required'] == true;
  late bool allowDraft = config['allow_draft'] != false;
  late bool requireAll = config['require_all_fields'] == true;
  late bool editAfterSubmit = config['allow_edit_after_submit'] == true;
  // A saved value is kept as-is; a missing value shows «همه» (All), matching
  // the server, which treats a missing `approval_mode` as All.
  late String approvalMode = config['approval_mode']?.toString() ?? 'All';
  /// Whether the approval assignment can resolve to more than one approver,
  /// in which case the decision mode (هر یک / همه / اکثریت) is meaningful.
  bool get _severalApprovers {
    if (type != WorkflowStageType.approval) return false;
    if (ownerMode == 'role') {
      return role != directManagerRole && role != initiatorRole;
    }
    // A unit (department / initiator department) or a specific person.
    if (specificPerson && selectedPeople.length <= 1) return false;
    return true;
  }
  // The stored value is kept as-is. 'Limited Edit' is a legacy value the
  // radio list no longer offers: it is not converted, not selected, and is
  // sent back unchanged until the user explicitly picks an option.
  late String access = config['document_access']?.toString() ?? 'Read Only';
  bool accessChanged = false;
  late String activityType =
      config['activity_type']?.toString() ?? 'Data Entry';
  late String taskPurpose = config['task_purpose']?.toString() ?? 'Existing';
  late String requestDefinition =
      config['request_definition']?.toString() ?? '';
  late String requestLabel = config['request_label']?.toString() ?? '';
  late List<WorkflowFormFieldDefinition> formFields =
      ((config['form_fields'] as List?) ?? const [])
          .whereType<Map>()
          .map(WorkflowFormFieldDefinition.fromMap)
          .toList();
  late List<Map<String, dynamic>> formLayout =
      ((config['form_layout'] as List?) ?? const [])
          .whereType<Map>()
          .map(Map<String, dynamic>.from)
          .toList();
  // A real ASOUD Form (kind 'Stage') bound to this approval stage.
  late Map<String, dynamic>? supplementaryForm =
      config['supplementary_form'] is Map
          ? formMap(config['supplementary_form'])
          : null;
  // The bound form's title, filled by the server from the pinned revision.
  String get _boundFormTitle =>
      '${supplementaryForm?['title'] ?? ''}'.trim();

  // Automatic action.
  late String action = switch (config['action_type']?.toString()) {
    'Send Notification' => 'Send Notification',
    'Change Status' => 'Change Status',
    _ => 'Create Document',
  };
  CreateDocumentConfig document = const CreateDocumentConfig();
  late Set<String> targetRoles =
      ((config['target_roles'] as List?) ?? const []).map((e) => '$e').toSet();
  late bool notifyInitiator = config['notify_initiator'] == true;

  late Map<String, String> routes = stageRoutes(widget.design, widget.stage);
  bool saving = false;
  bool previewingApprovalSource = false;
  bool changingApprovalDecision = false;
  final confirmedDisabledApprovalRoutes = <String>{};
  // Whether the signed-in user may edit or copy stage forms (designer roles).
  bool canEditForms = false;
  void _updateAction(VoidCallback update) => setState(update);

  @override
  void initState() {
    super.initState();
    _initOwner();
    initialApprovalOwner = approvalOwnerFingerprint;
    if (type == WorkflowStageType.userTask) _initAction();
    _loadFormCapabilities();
    document = CreateDocumentConfig(
        transferValues: config['transfer_values'] != false,
        remark: (config['document_remark'] ?? '').toString());
    final template = config['document_template']?.toString() ?? '';
    if (template.isNotEmpty) {
      _loadTemplate(template);
    }
  }

  // Designer roles may create or copy stage forms; others only bind existing.
  Future<void> _loadFormCapabilities() async {
    final capabilities = await capabilitiesOf(context);
    if (mounted) setState(() => canEditForms = capabilities.canManageForms);
  }

  void _initOwner() {
    final kind = config['assignment_type']?.toString() ??
        (type == WorkflowStageType.approval ? 'Direct Manager' : 'Initiator');
    List<String> values(String suffix) =>
        ((config['${prefix}_$suffix'] as List?) ?? const [])
            .map((e) => '$e')
            .toList();
    String label(List<WorkflowTargetOption> list, String id) =>
        list.where((item) => item.id == id).firstOrNull?.label ?? id;
    switch (kind) {
      case 'Direct Manager':
        role = directManagerRole;
      case 'Initiator':
        role = initiatorRole;
      case 'Role':
        role = values('roles').firstOrNull ?? directManagerRole;
      case 'Initiator Department':
        ownerMode = 'unit';
        unit = const OrgUnitChoice.initiatorDepartment();
      case 'Department':
        ownerMode = 'unit';
        final id = values('departments').firstOrNull ?? '';
        unit = id.isEmpty
            ? null
            : OrgUnitChoice.department(id, label(departments, id));
      case 'Employee':
        ownerMode = 'unit';
        specificPerson = true;
        selectedPeople = values('employees').toSet();
        final id = values('employees').firstOrNull ?? '';
        if (id.isNotEmpty) {
          final department =
              employees.where((item) => item.id == id).firstOrNull?.department;
          if (department != null) {
            unit = OrgUnitChoice.department(
                department, label(departments, department));
          }
        }
    }
  }

  Future<void> _loadTemplate(String name) async {
    try {
      final template = await automation.template(name);
      if (!mounted) return;
      setState(() => document = CreateDocumentConfig(
          template: template,
          module: template.module,
          documentType: template.documentType,
          transferValues: document.transferValues,
          remark: document.remark));
    } catch (_) {
      // The stage keeps its template name; picking again reloads it.
    }
  }

  @override
  void dispose() {
    for (final controller in [title, description, deadline, reminder, message, status]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Map<String, dynamic> _assignment() {
    if (type == WorkflowStageType.userTask) return _actionAssignment();
    if (type == WorkflowStageType.approval && approvalOwnerFingerprint == initialApprovalOwner) {
      final kind = config['assignment_type'];
      final key = kind == 'Role' ? 'approver_roles' : 'approver_departments';
      final original = config[key];
      if ((kind == 'Role' || kind == 'Department') && original is List && original.length > 1) {
        return {'assignment_type': kind, key: List<String>.from(original)};
      }
    }
    if (ownerMode == 'role') {
      return switch (role) {
        directManagerRole => {'assignment_type': 'Direct Manager'},
        initiatorRole => {'assignment_type': 'Initiator'},
        _ => {
            'assignment_type': 'Role',
            '${prefix}_roles': [role]
          },
      };
    }
    if (specificPerson && selectedPeople.isNotEmpty) {
      return {
        'assignment_type': 'Employee',
        '${prefix}_employees': selectedPeople.toList()
      };
    }
    if (unit?.kind == 'initiator') {
      return {'assignment_type': 'Initiator Department'};
    }
    return {
      'assignment_type': 'Department',
      '${prefix}_departments': [unit!.id]
    };
  }

  Map<String, dynamic> _deadline() => {
        'deadline_value': hasDeadline ? _deadlineValue : 0,
        'deadline_unit': deadlineUnit,
        'reminder_before_minutes': hasDeadline ? _reminderValue : 0,
        'escalation_roles': hasDeadline ? escalationRoles.toList() : const [],
        'reassign_on_overdue': hasDeadline && reassignOnOverdue,
      };

  int? _parseDigits(String text) {
    var value = text.trim();
    for (var i = 0; i < 10; i++) {
      value = value
          .replaceAll('۰۱۲۳۴۵۶۷۸۹'[i], '$i')
          .replaceAll('٠١٢٣٤٥٦٧٨٩'[i], '$i');
    }
    return int.tryParse(value);
  }

  int? get _deadlineValue => _parseDigits(deadline.text);

  int? get _reminderValue => _parseDigits(reminder.text);

  String? _validate() {
    if (type == WorkflowStageType.userTask) {
      final problem = _validateAction();
      if (problem != null) return problem;
    }
    if (title.text.trim().length < 2) return 'عنوان مرحله را وارد کنید.';
    if (type != WorkflowStageType.systemAction && type != WorkflowStageType.userTask && ownerMode == 'unit') {
      if (!specificPerson && unit == null) {
        return 'واحد سازمانی مسئول را انتخاب کنید.';
      }
      if (specificPerson && selectedPeople.isEmpty) {
        return 'افراد مسئول را انتخاب کنید.';
      }
    }
    if (type != WorkflowStageType.systemAction &&
        hasDeadline &&
        (_deadlineValue == null ||
            _deadlineValue! <= 0 ||
            _deadlineValue! > 3650)) {
      return 'مهلت انجام باید یک عدد صحیح بین ۱ تا ۳۶۵۰ باشد.';
    }
    if (hasDeadline) {
      final reminder = _reminderValue;
      if (reminder != null &&
          (reminder < 1 || reminder > 525600)) {
        return 'زمان یادآوری باید عددی مثبت و حداکثر ۵۲۵۶۰۰ دقیقه باشد.';
      }
      final duration = (_deadlineValue ?? 0) *
          (deadlineUnit == 'Day' ? 1440 : deadlineUnit == 'Hour' ? 60 : 1);
      if (reminder != null && reminder > duration) {
        return 'زمان یادآوری نباید قبل از شروع مهلت باشد.';
      }
      if (reassignOnOverdue && escalationRoles.isEmpty) {
        return 'برای ارجاع خودکار پس از سررسید، حداقل یک نقش تشدید انتخاب کنید.';
      }
    }
    if (type == WorkflowStageType.systemAction) {
      if (action == 'Create Document' && document.template == null) {
        return 'الگوی سند را انتخاب کنید.';
      }
      if (action == 'Change Status' && status.text.trim().length < 2) {
        return 'عنوان وضعیت را وارد کنید.';
      }
      if (action == 'Send Notification' &&
          (message.text.trim().isEmpty ||
              (targetRoles.isEmpty && !notifyInitiator))) {
        return 'گیرنده و متن اعلان را مشخص کنید.';
      }
    }
    final main = _routeActions[type]!.first;
    if (type != WorkflowStageType.userTask && (routes[main] ?? '').isEmpty) return 'مسیر خروجی اصلی را انتخاب کنید.';
    if (type == WorkflowStageType.approval) {
      for (final action in ['Approve', if (allowReject) 'Reject', if (allowReturn) 'Return']) {
        final target = routes[action] ?? '';
        if (target.isNotEmpty && !_approvalDestinations(action).any((stage) => stage.id == target)) {
          return 'مقصد انتخاب‌شده معتبر نیست؛ مسیر ${action == 'Return' ? 'اصلاح' : action == 'Reject' ? 'رد' : 'تأیید'} را بازبینی کنید.';
        }
      }
    }
    final routeProblem = routeProblems(
      design: context.read<WorkflowDesignerCubit>().state.design ?? widget.design,
      stage: widget.stage, routes: routes).firstOrNull;
    if (routeProblem != null) return routeProblem;
    return null;
  }

  Map<String, dynamic> _config() {
    final text = description.text.trim();
    switch (type) {
      case WorkflowStageType.userTask:
        return {
          'action_contract_version': 1, 'result_mode': resultMode,
          'simple_result_style': 'Report',
          'allow_original_access': allowOriginalAccess,
          'allow_reassign': allowReassign,
          'result_form': resultMode == 'Form' ? resultForm : null,
          'allow_add_attachments': addActionAttachments,
          'title': title.text.trim(),
          'description': text,
          'instructions': text,
          'activity_type': activityType,
          'task_purpose': 'Existing',
          if (taskPurpose == 'Create Request') ...{
            'request_definition': requestDefinition,
            'request_label': requestLabel,
          },
          if (taskPurpose == 'Create Document') ...{
            'document_template': document.template!.name,
            'transfer_values': document.transferValues,
            'document_remark': document.remark,
          },
          ..._assignment(),
          'document_access': access,
          if (accessChanged) 'document_access_changed': true,
          'form_fields': formFields.map((field) => field.toMap()).toList(),
          if (formLayout.isNotEmpty)
            'form_layout': [
              for (final item in formLayout)
                if (item['key'].toString().startsWith('base:') ||
                    formFields.any((field) => field.key == item['key']))
                  Map<String, dynamic>.from(item),
            ],
          'allow_reject': false,
          'allow_return': false,
          'comment_required': false,
          'reject_comment_required': rejectComment,
          'allow_draft': allowDraft,
          'require_all_fields': requireAll,
          'allow_edit_after_submit': editAfterSubmit,
          ..._deadline(),
        };
      case WorkflowStageType.approval:
        return {
          'title': title.text.trim(),
          'description': text,
          ..._assignment(),
          'approval_mode': approvalMode,
          // A bound stage form and the legacy inline fields are mutually
          // exclusive; the server rejects a config that carries both.
          'supplementary_form': supplementaryForm,
          'form_fields': supplementaryForm == null
              ? formFields.map((field) => field.toMap()).toList()
              : <Map<String, dynamic>>[],
          if (supplementaryForm == null && formLayout.isNotEmpty)
            'form_layout': formLayout,
          'document_access': access,
          if (accessChanged) 'document_access_changed': true,
          'allow_reject': allowReject,
          'allow_return': allowReturn,
          'comment_required': commentRequired,
          'reject_comment_required': rejectComment,
          ..._deadline(),
        };
      default:
        return {
          'title': title.text.trim(),
          'description': text,
          'action_type': action,
          if (action == 'Create Document') ...{
            'document_template': document.template!.name,
            'transfer_values': document.transferValues,
            'document_remark': document.remark,
          },
          if (action == 'Change Status') 'request_status': status.text.trim(),
          if (action == 'Send Notification') ...{
            'target_roles': targetRoles.toList(),
            'notify_initiator': notifyInitiator,
            'message': message.text.trim(),
          },
        };
    }
  }

  Future<void> save() async {
    if (saving) return;
    if (type == WorkflowStageType.approval) {
      final cubit = context.read<WorkflowDesignerCubit>();
      setState(() => saving = true);
      await cubit.load();
      if (!mounted) return;
      setState(() => saving = false);
      if (cubit.state.status == WorkflowDesignerStatus.failure) {
        _message('دریافت مقصدهای فعلی ممکن نشد؛ هیچ تغییری ذخیره نشد.');
        return;
      }
    }
    final problem = _validate();
    if (problem != null) return _message(problem);
    final cubit = context.read<WorkflowDesignerCubit>();
    setState(() => saving = true);
    final saved = await cubit.saveStage(widget.stage, _config());
    if (!saved || !mounted) {
      if (mounted) setState(() => saving = false);
      return;
    }
    if (type == WorkflowStageType.userTask) { widget.onCommitted?.call(); Navigator.pop(context); return; }
    final current = stageRoutes(widget.design, widget.stage);
    final wanted = {
      for (final action in _routeActions[type]!)
        action: switch (action) {
          'Reject' when !allowReject => type == WorkflowStageType.approval && !confirmedDisabledApprovalRoutes.contains('Reject') ? current['Reject'] ?? '' : '',
          'Return' when !allowReturn => type == WorkflowStageType.approval && !confirmedDisabledApprovalRoutes.contains('Return') ? current['Return'] ?? '' : '',
          _ => routes[action] ?? '',
        },
    };
    final changed = {
      for (final entry in wanted.entries)
        if ((current[entry.key] ?? '') != entry.value) entry.key: entry.value
    };
    try {
      if (changed.isNotEmpty) {
        final local = cubit.repository;
        if (automation.isLocal && local is PreviewFallbackWorkflowRepository) {
          await local.saveStageRoutesLocally(
              definition: widget.design.workflow.id,
              stage: widget.stage.id,
              routes: changed);
        } else {
          await automation.saveStageRoutes(
              definition: widget.design.workflow.id,
              stage: widget.stage.id,
              routes: changed);
        }
        await cubit.load();
      }
      if (mounted) { widget.onCommitted?.call(); Navigator.pop(context); }
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      _message(e is ApiException
          ? e.message
          : 'تنظیمات ذخیره شد اما مسیرهای خروجی ذخیره نشد.');
    }
  }

  @override
  Widget build(BuildContext context) => type ==
              WorkflowStageType.systemAction &&
          modernAutomaticAction
      ? AutomaticActionPage(
          stage: widget.stage,
          design: widget.design,
          repository: automation,
          initialRoutes: routes,
          onSaved: () async { await context.read<WorkflowDesignerCubit>().load(); widget.onCommitted?.call(); })
      : Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: type == WorkflowStageType.userTask ? const Color(0xfff7f9fd) : AsoudColors.background,
            appBar: PreferredSize(
              preferredSize: const Size.fromHeight(64),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Row(children: [
                    IconButton(
                        tooltip: 'بستن',
                        onPressed: saving ? null : () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded)),
                    Expanded(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text('تنظیمات مرحله',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w900)),
                        Text(_typeInfo.$1,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11, color: AsoudColors.muted)),
                      ]),
                    ),
                    IconButton(
                        tooltip: 'بازگشت',
                        onPressed: saving ? null : () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_forward_ios_rounded,
                            size: 18)),
                  ]),
                ),
              ),
            ),
            bottomNavigationBar: Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom),
              child: AsoudBottomActions(
                primaryLabel: saving ? 'در حال ذخیره...' : selectingActionForm ? 'در حال دریافت فرم…' : 'ذخیره',
                onPrimary: saving || selectingActionForm ? null : save,
                secondaryLabel: 'انصراف',
                onSecondary: saving ? null : () => Navigator.pop(context),
              ),
            ),
            body: AbsorbPointer(
                absorbing: saving,
                child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    children: [
                      if (type == WorkflowStageType.approval) ...[
                        _typeCard(),
                        const SizedBox(height: 14),
                        _actionTitleFields(),
                        const SizedBox(height: 14),
                      ],
                      if (type == WorkflowStageType.userTask) _actionTitleFields(),
                      if (type != WorkflowStageType.userTask && type != WorkflowStageType.approval) ...[
                      _typeCard(),
                      const SizedBox(height: 14),
                      _label('عنوان مرحله', required: true),
                      TextField(
                          controller: title,
                          decoration: const InputDecoration(
                              hintText: 'مثلاً: تأیید مدیر مستقیم')),
                      const SizedBox(height: 14),
                      _label('توضیحات'),
                      TextField(
                        controller: description,
                        minLines: 3,
                        maxLines: 4,
                        maxLength: 500,
                        buildCounter: (context,
                                {required currentLength,
                                required isFocused,
                                maxLength}) =>
                            Text(formatCounter(currentLength, maxLength),
                                style: const TextStyle(
                                    fontSize: 10, color: AsoudColors.muted)),
                        decoration: const InputDecoration(
                            hintText: 'شرح کوتاهی از کار این مرحله...'),
                      ),
                      ],
                      ...switch (type) {
                        WorkflowStageType.userTask => _userTask(),
                        WorkflowStageType.approval => _approval(),
                        _ => _systemAction(),
                      },
                    ])),
          ));

  (String, String, IconData, Color) get _typeInfo => switch (type) {
        WorkflowStageType.userTask => (
            'اقدام کاربر',
            'انجام کار توسط کاربر یا تکمیل فرم',
            Icons.assignment_ind_outlined,
            AsoudColors.primary
          ),
        WorkflowStageType.approval => (
            'تأیید / رد',
            'بررسی و تصمیم‌گیری توسط کاربر',
            Icons.approval_outlined,
            AsoudColors.purple
          ),
        _ => (
            'اقدام خودکار',
            'اجرای عملیات سیستمی بدون نیاز به دخالت کاربر',
            Icons.settings_suggest_outlined,
            AsoudColors.success
          ),
      };

  Widget _label(String text, {bool required = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text.rich(TextSpan(children: [
          TextSpan(
              text: text,
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
          if (required)
            const TextSpan(
                text: ' *', style: TextStyle(color: AsoudColors.danger)),
        ])),
      );

  Widget _typeCard() {
    final info = _typeInfo;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: info.$4.withValues(alpha: .06),
            border: Border.all(color: AsoudColors.border),
            borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          AsoudIconBox(icon: info.$3, color: info.$4, size: 44),
          const SizedBox(width: 10),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(info.$1,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w900)),
              Text(info.$2,
                  style:
                      const TextStyle(fontSize: 11, color: AsoudColors.muted)),
            ]),
          ),
        ]),
      ),
    ]);
  }

  Widget _notice(String text, {Color color = AsoudColors.primary}) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: color.withValues(alpha: .07),
            borderRadius: BorderRadius.circular(11)),
        child: Row(children: [
          Icon(Icons.info_outline_rounded, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
              child: Text(text,
                  style: const TextStyle(fontSize: 11, height: 1.6))),
        ]),
      );

  // --- responsible person -------------------------------------------------------------

  Future<void> _pickPeople() async {
    if (type == WorkflowStageType.userTask && unit == null) {
      _message('ابتدا واحد سازمانی را انتخاب کنید.'); return;
    }
    if (unit == null && !specificPerson) {
      _message('ابتدا واحد سازمانی را انتخاب کنید.');
      return;
    }
    if (unit?.kind == 'initiator') {
      _message('افراد این واحد هنگام اجرا از واحد درخواست‌کننده مشخص می‌شوند.');
      return;
    }
    final candidates = <String, WorkflowTargetOption>{
      for (final item in employees)
        if (item.department == unit?.id || (type != WorkflowStageType.userTask && selectedPeople.contains(item.id)))
          item.id: item,
      for (final id in selectedPeople)
        if (type != WorkflowStageType.userTask && !employees.any((item) => item.id == id))
          id: WorkflowTargetOption(id: id, label: id),
    };
    final result = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => StagePeopleSheet(
        employees: candidates.values.toList(),
        selected: selectedPeople,
        allSelected: !specificPerson,
        allowAll: unit != null && type != WorkflowStageType.userTask,
        singleSelection: type == WorkflowStageType.userTask,
        unitLabel: unit?.label ?? 'واحد',
      ),
    );
    if (result != null && mounted) {
      setState(() {
        selectedPeople = result;
        specificPerson = result.isNotEmpty;
      });
    }
  }

  List<Widget> _owner() => type == WorkflowStageType.userTask ? _actionOwner() : [
        const SizedBox(height: 6),
        _label(type == WorkflowStageType.approval ? 'مسئول تأیید' : 'مسئول انجام', required: true),
        AsoudSegmentedControl<String>(
          value: ownerMode,
          options: const [
            AsoudSegmentedOption(value: 'role', label: 'نقش'),
            AsoudSegmentedOption(value: 'unit', label: 'واحد سازمانی'),
          ],
          onChanged: (next) => setState(() => ownerMode = next),
        ),
        const SizedBox(height: 10),
        if (ownerMode == 'role')
          PickerField(
            value: roleLabel(role),
            icon: roleVisual(role).icon,
            iconColor: roleVisual(role).color,
            onTap: () async {
              final choice = await showModalBottomSheet<String>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                showDragHandle: true,
                builder: (sheetContext) => Directionality(
                  textDirection: TextDirection.rtl,
                  child: SizedBox(
                      height: MediaQuery.sizeOf(sheetContext).height * .7,
                      child: ChoiceListPage<String>(
                        title: 'انتخاب نقش مسئول',
                        searchHint: 'جستجوی نقش‌ها...',
                        items: [
                          directManagerRole,
                          initiatorRole,
                          ...roles.where((item) => item != 'Administrator')
                        ],
                        selected: role,
                        labelOf: roleLabel,
                        iconOf: roleVisual,
                      )),
                ),
              );
              if (choice != null && mounted) setState(() => role = choice);
            },
          )
        else ...[
          PickerField(
            label: 'انتخاب واحد سازمانی',
            value: unit?.label ?? '',
            placeholder: 'انتخاب واحد',
            icon: Icons.apartment_rounded,
            onTap: () async {
              final choice = await showModalBottomSheet<OrgUnitChoice>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                showDragHandle: true,
                builder: (sheetContext) => Directionality(
                  textDirection: TextDirection.rtl,
                  child: SizedBox(
                    height: MediaQuery.sizeOf(sheetContext).height * .75,
                    child: OrgUnitPickerPage(
                      departments: departments,
                      selected: unit,
                    ),
                  ),
                ),
              );
              if (choice != null && mounted) {
                setState(() {
                  unit = choice;
                  selectedPeople.clear();
                  specificPerson = false;
                });
              }
            },
          ),
          const SizedBox(height: 10),
          _label('انتخاب افراد'),
          if (unit != null) ...[
            AsoudSegmentedControl<bool>(
              value: specificPerson,
              options: const [
                AsoudSegmentedOption(value: false, label: 'همه افراد واحد'),
                AsoudSegmentedOption(value: true, label: 'یک فرد مشخص'),
              ],
              onChanged: (value) => setState(() {
                specificPerson = value;
                if (!value) selectedPeople.clear();
              }),
            ),
            if (!specificPerson) ...[
              const SizedBox(height: 8),
              _notice(
                  'این مرحله برای تمامی افراد واحد انتخاب‌شده قابل انجام خواهد بود.'),
            ],
          ],
          if (specificPerson)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: PickerField(
                value: selectedPeople
                    .map((id) =>
                        employees
                            .where((item) => item.id == id)
                            .firstOrNull
                            ?.label ??
                        id)
                    .join('، '),
                placeholder: 'انتخاب فرد',
                icon: Icons.people_outline_rounded,
                onTap: _pickPeople,
              ),
            ),
        ],
      ];

  Widget _deadlineRow() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 14),
          _label('مهلت انجام'),
          AsoudSegmentedControl<bool>(
            value: hasDeadline,
            options: const [
              AsoudSegmentedOption(value: true, label: 'مهلت دارد'),
              AsoudSegmentedOption(value: false, label: 'بدون مهلت'),
            ],
            onChanged: (value) => setState(() => hasDeadline = value),
          ),
          if (hasDeadline) ...[
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                flex: 3,
                child: TextField(
                  key: const ValueKey('stage-deadline-value'),
                  controller: deadline,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      hintText: 'مدت انجام',
                      prefixIcon:
                          Icon(Icons.calendar_today_outlined, size: 18)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: PickerField(
                  value: switch (deadlineUnit) {
                    'Day' => 'روز',
                    'Hour' => 'ساعت',
                    _ => 'دقیقه'
                  },
                  onTap: () async {
                    final value = await showModalBottomSheet<String>(
                      context: context,
                      showDragHandle: true,
                      useSafeArea: true,
                      builder: (context) => Directionality(
                          textDirection: TextDirection.rtl,
                          child: SafeArea(
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: Text('واحد زمان')),
                                for (final entry in const {
                                  'Day': 'روز',
                                  'Hour': 'ساعت',
                                  'Minute': 'دقیقه'
                                }.entries)
                                  ListTile(
                                      title: Text(entry.value),
                                      trailing: deadlineUnit == entry.key
                                          ? const Icon(Icons.check,
                                              color: AsoudColors.primary)
                                          : null,
                                      onTap: () =>
                                          Navigator.pop(context, entry.key)),
                              ]))),
                    );
                    if (value != null && mounted) {
                      setState(() => deadlineUnit = value);
                    }
                  },
                ),
              ),
            ]),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('stage-deadline-reminder'),
              controller: reminder,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  hintText: 'یادآوری چند دقیقه قبل از سررسید؟ (اختیاری)',
                  prefixIcon: Icon(Icons.notifications_outlined, size: 18)),
            ),
            const SizedBox(height: 8),
            _label('نقش‌های تشدید هنگام انقضا'),
            if (roles.isEmpty)
              const Text('نقشی از سرور دریافت نشده است.',
                  style: TextStyle(fontSize: 11, color: AsoudColors.warning))
            else
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final item in roles.where((item) => item != 'Administrator'))
                  FilterChip(
                    key: ValueKey('stage-escalation-role-$item'),
                    label: Text(roleLabel(item),
                        style: const TextStyle(fontSize: 11)),
                    selected: escalationRoles.contains(item),
                    onSelected: (checked) => setState(() {
                      checked
                          ? escalationRoles.add(item)
                          : escalationRoles.remove(item);
                    }),
                  ),
              ]),
            const SizedBox(height: 4),
            _switch('ارجاع خودکار پس از سررسید', reassignOnOverdue,
                (value) => setState(() => reassignOnOverdue = value),
                subtitle:
                    'در حالت خاموش فقط اعلان تشدید به نقش‌های انتخاب‌شده ارسال می‌شود.'),
          ],
        ],
      );

  Widget _switch(String title, bool value, ValueChanged<bool>? onChanged,
          {String? subtitle}) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title, style: const TextStyle(fontSize: 13)),
        subtitle: subtitle == null
            ? null
            : Text(subtitle, style: const TextStyle(fontSize: 11)),
        value: value,
        onChanged: onChanged,
      );

  Widget _accessControl() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          _label('دسترسی به سند اصلی'),
          const Text(
              'دسترسی مسئول در زمان انجام این مرحله به سند مرجع؛ نه مجوز پس از پایان.',
              style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
          const SizedBox(height: 8),
          for (final mode in const [
            ('Read Only', 'فقط مشاهده', 'بدون تغییر اطلاعات اصلی'),
            ('Edit', 'مشاهده و ثبت اقدام', 'ثبت نتیجه، نظر و مستندات اقدام در حدود مجوزهای موجود'),
          ])
            Padding(padding: const EdgeInsets.only(bottom: 7),
              child: Material(color: access == mode.$1 ? const Color(0xfff0f6ff) : Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: access == mode.$1 ? AsoudColors.primary : AsoudColors.border)),
                child: ListTile(key: ValueKey('stage-access-${mode.$1}'),
                  dense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                  leading: Icon(access == mode.$1 ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: access == mode.$1 ? AsoudColors.primary : AsoudColors.muted, size: 19),
                  title: Text(mode.$2, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  subtitle: Text(mode.$3, style: const TextStyle(fontSize: 10, color: AsoudColors.muted)),
                  onTap: saving ? null : () => setState(() {
                    access = mode.$1;
                    accessChanged = true;
                  })))),
          if (access == 'Limited Edit') ...[
            const SizedBox(height: 4),
            _notice('این مرحله تنظیم قدیمی «ویرایش محدود» دارد و تا انتخاب شما تغییر نمی‌کند.'),
          ],
          const SizedBox(height: 4),
          _notice('این انتخاب مجوز جدیدی نمی‌دهد. ویرایش پرونده از مسیر اصلی و فقط با مجوز و وضعیت مجاز آن انجام می‌شود؛ ثبت اصلی فرم ارسال‌شده تغییر نمی‌کند.'),
        ],
      );

  Widget _extra(List<Widget> children) => Card(
        margin: const EdgeInsets.only(top: 16),
        child: ExpansionTile(
          leading: const AsoudIconBox(icon: Icons.tune_rounded, color: AsoudColors.primary, size: 34),
          title: const Text('تنظیمات اضافی (اختیاری)',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          subtitle: const Text('دسترسی، پیوست‌ها و یادآوری',
              style: TextStyle(fontSize: 10, color: AsoudColors.muted)),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: children,
        ),
      );

  // --- routes --------------------------------------------------------------------------

  List<WorkflowStage> get _destinations => [
        ...(context.read<WorkflowDesignerCubit>().state.design ?? widget.design).stages.where((stage) =>
            stage.id != widget.stage.id &&
            stage.type != WorkflowStageType.start),
      ]..sort((a, b) => a.sequence.compareTo(b.sequence));

  Widget _route(String action, String label, IconData icon, Color color,
      {String? emptyLabel}) {
    final value = routes[action] ?? '';
    final stages = _destinations;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        AsoudPickerIcon(icon: icon, color: color),
        const SizedBox(width: 8),
        Expanded(
            flex: 2,
            child: Text(label,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700))),
        Expanded(
          flex: 3,
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: stages.any((stage) => stage.id == value) ||
                    (value.isEmpty && emptyLabel != null)
                ? value
                : null,
            hint: const Text('انتخاب مرحله', style: TextStyle(fontSize: 12)),
            items: [
              if (emptyLabel != null)
                DropdownMenuItem(
                    value: '',
                    child: Text(emptyLabel,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12))),
              for (final stage in stages)
                DropdownMenuItem(
                    value: stage.id,
                    child: Text('${stage.title} (${_stageTypeLabel(stage.type)} · گام ${stage.sequence})',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12))),
            ],
            onChanged: (next) => setState(() => routes[action] = next ?? ''),
          ),
        ),
      ]),
    );
  }

  // --- user task --------------------------------------------------------------------------

  Future<void> _editForm() async {
    final fields = await Navigator.push<List<WorkflowFormFieldDefinition>>(
      context,
      MaterialPageRoute(builder: (_) => _StageFormPage(fields: formFields,
          executionRepository: FormRepository(automation.client, company ?? ''))),
    );
    if (fields != null && mounted) {
      setState(() => formFields = fields);
    }
  }

  Future<void> _pickForm() async {
    final repository = FormRepository(automation.client, company ?? '');
    final choice = await showStageFormSheet(
      context,
      repository: repository,
      company: company ?? '',
      selectedName: supplementaryForm?['form']?.toString(),
    );
    if (choice == null || !mounted) return;
    if (choice is StageFormCreate) {
      await _createStageForm();
      return;
    }
    if (choice is! StageFormPicked) return;
    // Resolve the picked form to a pinned {form, revision, title} binding.
    FormMap record;
    try {
      record = choice.builtinKey != null
          ? formMap(await repository.call('open_builtin', {
              'company': company ?? '',
              'key': choice.builtinKey,
            }))
          : formMap(await repository.call('get_form', {
              'name': choice.name,
            }));
    } catch (failure) {
      if (mounted) _message(failureMessage(failure));
      return;
    }
    if (!mounted) return;
    await _bindForm(record);
  }

  /// Opens the existing form editor to create a new stage form (kind 'Stage').
  /// On a successful save+publish the new form is bound automatically.
  Future<void> _createStageForm() async {
    if (!canEditForms) {
      _message('ساخت فرم به مجوز طراح نیاز دارد.');
      return;
    }
    final repository = FormRepository(automation.client, company ?? '');
    final schema = {...blankSchema('Stage'), 'title': '', 'usage': 'approval'};
    final record = await Navigator.push<FormMap>(
      context,
      MaterialPageRoute(builder: (_) => FormEditorPage(
          repository: repository,
          initial: {'schema': schema, 'client_id': newFormId()})),
    );
    if (record != null && mounted) {
      await _bindForm(record);
    }
  }

  /// Edits a bound stage form. A default or shared form is copied first so the
  /// original is never changed; the copy's new revision is then bound.
  Future<void> _editBoundForm() async {
    final binding = supplementaryForm;
    if (binding == null || saving) return;
    if (!canEditForms) {
      _message('ویرایش فرم به مجوز طراح نیاز دارد.');
      return;
    }
    final repository = FormRepository(automation.client, company ?? '');
    final name = binding['form']?.toString() ?? '';
    final usedElsewhere = widget.design.stages.any((stage) =>
        stage.id != widget.stage.id &&
        formMap(stage.config['supplementary_form'])['form'] == name);
    FormMap record;
    try {
      record = formMap(
          await repository.call('get_form', {'name': name, 'manage': 1}));
    } catch (failure) {
      if (mounted) {
        _message(failure is ApiException
            ? failure.message
            : 'دریافت فرم در دسترس نیست؛ اتصال و مجوز را بررسی کنید.');
      }
      return;
    }
    if (!mounted) return;
    if (record['builtin_key'] != null || usedElsewhere) {
      try {
        record = formMap(await repository.call('copy_form', {
          'company': company ?? '',
          'name': name,
        }));
      } catch (failure) {
        if (mounted) {
          _message(failure is ApiException
              ? failure.message
              : 'کپی فرم در دسترس نیست؛ اتصال و مجوز را بررسی کنید.');
        }
        return;
      }
      if (!mounted) return;
    }
    final edited = await Navigator.push<FormMap>(
      context,
      MaterialPageRoute(builder: (_) => FormEditorPage(
          repository: repository, initial: record)),
    );
    if (edited != null && mounted) {
      await _bindForm(edited);
    }
  }

  /// Binds [record] (a saved+published form) to this stage, clearing any legacy
  /// inline fields. Asks first when a legacy inline form exists.
  Future<void> _bindForm(FormMap record) async {
    if (formFields.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('جایگزینی فرم مرحله'),
          content: const Text(
              'فرم فعلی این مرحله با فرم انتخاب‌شده جایگزین شود؟ فیلدهای قبلی در سوابق اجراهای گذشته حفظ می‌شوند.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('انصراف')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('جایگزینی')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      formFields = [];
      formLayout = [];
      supplementaryForm = {
        'form': record['name'],
        'revision': record['active_revision'],
        'title': formMap(record['schema'])['title'] ?? '',
      };
    });
  }

  List<Widget> _userTask() => [
        _actionResultSection(),
        ..._owner(),
        _deadlineRow(),
        const SizedBox(height: 6),
        _actionExtras(),
        _notice('مرحلهٔ بعد فقط از اتصال‌های صفحهٔ طراحی فرایند تعیین می‌شود.'),
      ];

  // --- approval ---------------------------------------------------------------------------

  List<Widget> _approval() => [
        _approvalInformation(),
        _approvalPanel([
        ..._owner(),
        _existingApprovalOwners(),
        ]),
        _approvalPanel([
        _deadlineRow(),
        if (hasDeadline) ...[
          const SizedBox(height: 8),
          _notice('مهلت از زمان ارجاع کار در این مرحله محاسبه می‌شود.'),
        ],
        ]),
        _approvalPanel([
        _label('تصمیم‌های قابل انجام'),
        _decision('امکان تأیید', true, AsoudColors.success, null),
        _decision('امکان رد', allowReject, AsoudColors.danger,
            (value) => _setApprovalDecision('Reject', value).ignore()),
        _decision('امکان بازگشت برای اصلاح', allowReturn, AsoudColors.warning,
            (value) => _setApprovalDecision('Return', value).ignore()),
        ]),
        _approvalPanel([
        _label('مسیرهای خروجی'),
        _approvalRoute('Approve', 'در صورت تأیید', Icons.check_circle_outline,
            AsoudColors.success),
        if (allowReject)
          _approvalRoute(
              'Reject', 'در صورت رد', Icons.cancel_outlined, AsoudColors.danger,
              emptyLabel: 'پایان فرایند (رد درخواست)'),
        if (allowReturn)
          _approvalRoute('Return', 'در صورت بازگشت برای اصلاح',
              Icons.undo_rounded, AsoudColors.warning,
              emptyLabel: 'آخرین مرحله قابل اصلاح'),
        ]),
        _approvalDiagram(),
        _extra([
          const Text('طبق قواعد سامانه، دلیل رد همواره الزامی است.',
              style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
          const Text('دلیل بازگشت برای اصلاح نیز همواره الزامی است.',
              style: TextStyle(fontSize: 11, color: AsoudColors.muted)),
          const SizedBox(height: 4),
          if (_severalApprovers) ...[
            _label('حالت رأی‌گیری'),
            AsoudSegmentedControl<String>(
              value: approvalMode,
              options: const [
                AsoudSegmentedOption(
                    value: 'Any', label: 'هر یک از تأییدکنندگان'),
                AsoudSegmentedOption(
                    value: 'All', label: 'همهٔ تأییدکنندگان'),
                AsoudSegmentedOption(
                    value: 'Majority', label: 'اکثریت تأییدکنندگان'),
              ],
              onChanged: (next) => setState(() => approvalMode = next),
            ),
            const SizedBox(height: 8),
          ],
          _switch('الزام توضیح هنگام تأیید', commentRequired,
              (value) => setState(() => commentRequired = value)),
          _accessControl(),
        ]),
        const SizedBox(height: 12),
        if (_severalApprovers)
          _notice(_approvalModeNotice),
      ];

  String get _approvalModeNotice => switch (approvalMode) {
        'Any' =>
          'تأیید هر یک از مسئولان کافی است؛ پس از تأیید، کار سایر مسئولان این مرحله بسته می‌شود.',
        'Majority' =>
          'تأیید اکثریت مسئولان لازم است؛ تا رسیدن به اکثریت، مرحله ادامه نمی‌یابد.',
        _ =>
          'تأیید همهٔ مسئولان لازم است؛ تا تکمیل همهٔ تأییدها، مرحله ادامه نمی‌یابد.',
      };

  Widget _decision(String label, bool value, Color color,
          ValueChanged<bool>? onChanged) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: CheckboxListTile(
          controlAffinity: ListTileControlAffinity.leading,
          fillColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected) ? color : null),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          tileColor: color.withValues(alpha: .06),
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          activeColor: color,
          value: value,
          onChanged: onChanged == null
              ? null
              : (checked) => onChanged(checked ?? false),
          title: Text(label, style: const TextStyle(fontSize: 13)),
        ),
      );

  Future<void> _removeApprovalForm() async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف فرم تکمیلی'),
        content: const Text('فرم تکمیلی از تنظیمات این مرحله حذف شود؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('انصراف')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (remove == true && mounted) {
      setState(() {
        formFields = [];
        formLayout = [];
      });
    }
  }

  Widget _approvalRoute(String action, String label, IconData icon, Color color,
      {String? emptyLabel}) {
    final target = routes[action] ?? '';
    final selected =
        _approvalDestinations(action).where((stage) => stage.id == target).firstOrNull;
    return Container(
      key: ValueKey('approval-route-$action'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .05),
        border: Border.all(color: color.withValues(alpha: .15)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 8),
          Expanded(child: _label(label, required: true)),
        ]),
        const SizedBox(height: 6),
        PickerField(
          value:
              selected?.title ?? (target.isEmpty ? emptyLabel ?? '' : 'مقصد نیازمند بازبینی است'),
          placeholder:
              action == 'Return' ? 'انتخاب مقصد برگشت' : 'انتخاب مرحله بعد',
          icon: action == 'Return'
              ? Icons.undo_rounded
              : Icons.account_tree_outlined,
          onTap: () => _pickApprovalRoute(action, emptyLabel: emptyLabel),
        ),
      ]),
    );
  }

  // --- automatic action ----------------------------------------------------------------

  List<Widget> _systemAction() => [
        OutlinedButton.icon(
          icon: const Icon(Icons.upgrade),
          label: const Text('ویرایش با فرم جدید اقدام خودکار'),
          onPressed: saving
              ? null
              : () async {
                  final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                            title: const Text('انتقال به فرم جدید'),
                            content: const Text(
                                'عنوان و مسیرها حفظ می‌شوند، اما تنظیمات اختصاصی عملیات باید دوباره تکمیل شوند. تا ذخیره، نسخه قبلی تغییر نمی‌کند.'),
                            actions: [
                              TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('انصراف')),
                              FilledButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text('ادامه'))
                            ],
                          ));
                  if (confirmed == true && mounted) {
                    setState(() => modernAutomaticAction = true);
                  }
                },
        ),
        _notice(
            'این مرحله به صورت خودکار توسط سیستم اجرا می‌شود و نیازی به تعیین مسئول ندارد.'),
        const SizedBox(height: 16),
        _label('عملیات خودکار', required: true),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 6,
          childAspectRatio: .95,
          children: [
            _actionTile(
                'Create Document', 'ایجاد سند', Icons.description_outlined),
            _actionTile('Change Status', 'تغییر وضعیت', Icons.sync_rounded),
            _actionTile('Send Notification', 'ارسال اعلان',
                Icons.notifications_none_rounded),
            _actionTile('API', 'اجرای API', Icons.link_rounded, enabled: false),
          ],
        ),
        const SizedBox(height: 14),
        ...switch (action) {
          'Create Document' => _createDocument(),
          'Change Status' => _changeStatus(),
          _ => _notification(),
        },
        const SizedBox(height: 16),
        _label('مسیرهای خروجی', required: true),
        _route('Success', 'در صورت موفقیت', Icons.check_rounded,
            AsoudColors.success),
        _route('Error', 'در صورت خطا', Icons.close_rounded, AsoudColors.danger,
            emptyLabel: 'اطلاع به مدیر سیستم'),
        _extra([
          _notice(
              'نتیجه هر اجرا در سوابق فرایند ثبت می‌شود و در صورت خطا تغییرات برگشت داده می‌شوند.'),
        ]),
      ];

  Widget _actionTile(String key, String label, IconData icon,
      {bool enabled = true}) {
    final active = action == key;
    return InkWell(
      onTap: enabled ? () => setState(() => action = key) : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
            color: active ? AsoudColors.primary : Colors.white,
            border: Border.all(
                color: active ? AsoudColors.primary : AsoudColors.border),
            borderRadius: BorderRadius.circular(12)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon,
              color: active
                  ? Colors.white
                  : enabled
                      ? AsoudColors.text
                      : AsoudColors.border),
          const SizedBox(height: 4),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: active
                      ? Colors.white
                      : enabled
                          ? AsoudColors.text
                          : AsoudColors.muted)),
          if (!enabled)
            const Text('به‌زودی',
                style: TextStyle(fontSize: 8, color: AsoudColors.muted)),
        ]),
      ),
    );
  }

  List<Widget> _createDocument() {
    final template = document.template;
    Future<void> edit() async {
      // The offline preview keeps templates on the device, without a company.
      final value = company ?? (automation.isLocal ? '' : null);
      if (value == null || (value.isEmpty && !automation.isLocal)) {
        return _message('شرکت این گردش کار مشخص نیست.');
      }
      final result = await Navigator.push<CreateDocumentConfig>(
          context,
          MaterialPageRoute(
              builder: (_) => CreateDocumentSettingsPage(
                  company: value,
                  repository: automation,
                  initial: document,
                  sourceWorkflow: widget.design.workflow.targetDoctype ==
                          'ASOUD Workflow Request'
                      ? widget.design.workflow.id
                      : null)));
      if (result != null) setState(() => document = result);
    }

    final rows = [
      ('ماژول مقصد', template == null ? '' : _moduleLabel(template.module)),
      ('نوع سند', template == null ? '' : _typeLabel(template.documentType)),
      ('الگوی سند', template?.title ?? ''),
    ];
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Row(children: [
              const Expanded(
                  child: Text('تنظیمات ایجاد سند',
                      style: TextStyle(fontWeight: FontWeight.w900))),
              AsoudPickerIcon(
                  icon: Icons.description_outlined, color: AsoudColors.primary),
            ]),
            const SizedBox(height: 8),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(
                      flex: 2,
                      child:
                          Text(row.$1, style: const TextStyle(fontSize: 12))),
                  Expanded(
                    flex: 3,
                    child: PickerField(
                        value: row.$2, placeholder: 'انتخاب', onTap: edit),
                  ),
                ]),
              ),
            _switch('انتقال اطلاعات', document.transferValues, (value) {
              setState(() => document = CreateDocumentConfig(
                  template: document.template,
                  module: document.module,
                  documentType: document.documentType,
                  transferValues: value,
                  remark: document.remark));
            },
                subtitle:
                    'مقادیر مورد نیاز از فرم مرحله قبل به صورت خودکار منتقل می‌شود.'),
            if (document.remark.isNotEmpty)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text('توضیحات سند: ${document.remark}',
                    style: const TextStyle(
                        fontSize: 11, color: AsoudColors.muted)),
              ),
          ]),
        ),
      ),
    ];
  }

  String _typeLabel(String key) => switch (key) {
        'Journal Entry' => 'سند حسابداری',
        'Material Request' => 'درخواست خرید کالا',
        _ => key,
      };

  String _moduleLabel(String key) => moduleLabel(key);

  List<Widget> _changeStatus() => [
        _label('وضعیت جدید درخواست', required: true),
        TextField(
          controller: status,
          decoration: const InputDecoration(hintText: 'مثلاً: تأیید شده'),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final label in const [
            'تأیید شده',
            'در حال بررسی',
            'در حال تأمین',
            'تکمیل شده'
          ])
            ActionChip(
                label: Text(label),
                onPressed: () => setState(() => status.text = label)),
        ]),
      ];

  List<Widget> _notification() => [
        _label('گیرندگان', required: true),
        _switch('ارسال به درخواست‌کننده', notifyInitiator,
            (value) => setState(() => notifyInitiator = value)),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final item in roles.where((item) => item != 'Administrator'))
            FilterChip(
              label: Text(roleLabel(item)),
              selected: targetRoles.contains(item),
              onSelected: (checked) => setState(() =>
                  checked ? targetRoles.add(item) : targetRoles.remove(item)),
            ),
        ]),
        const SizedBox(height: 12),
        _label('متن اعلان', required: true),
        TextField(
          controller: message,
          minLines: 2,
          maxLines: 4,
          decoration:
              const InputDecoration(hintText: 'درخواست {{RequestNo}} ثبت شد.'),
        ),
      ];
}

class _StageRouteSheet extends StatefulWidget {
  const _StageRouteSheet(
      {required this.stages,
      required this.selected,
      required this.returning,
      required this.color,
      this.emptyLabel});
  final List<WorkflowStage> stages;
  final String selected;
  final bool returning;
  final Color color;
  final String? emptyLabel;

  @override
  State<_StageRouteSheet> createState() => _StageRouteSheetState();
}

class _StageRouteSheetState extends State<_StageRouteSheet> {
  String query = '';
  Widget _choice(BuildContext context, String id, String title, String subtitle,
      IconData icon) {
    final selected = widget.selected == id;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: selected ? widget.color.withValues(alpha: .08) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? widget.color : AsoudColors.border)),
      child: ListTile(
        key: ValueKey('approval-destination-${id.isEmpty ? 'default' : id}'),
        minTileHeight: 88,
        minVerticalPadding: 12,
        title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13)),
        subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11)),
        leading: Icon(icon, color: widget.color),
        trailing: selected ? Icon(Icons.check_circle_outline, color: widget.color) : null,
        onTap: () => Navigator.pop(context, id),
      ));
  }
  (String, IconData, Color) _visual(WorkflowStageType type) => switch (type) {
        WorkflowStageType.userTask => (
        'اقدام کاربر',
            Icons.person_outline,
            AsoudColors.primary
          ),
        WorkflowStageType.approval => (
            'تأیید',
            Icons.verified_user_outlined,
            AsoudColors.purple
          ),
        WorkflowStageType.systemAction => (
            'اقدام خودکار',
            Icons.settings_outlined,
            AsoudColors.success
          ),
        WorkflowStageType.end => (
            'پایان فرایند',
            Icons.stop_circle_outlined,
            AsoudColors.danger
          ),
        WorkflowStageType.condition => (
            'شرط',
            Icons.call_split_rounded,
            AsoudColors.warning
          ),
        WorkflowStageType.wait => (
            'انتظار',
            Icons.schedule_rounded,
            AsoudColors.cyan
          ),
        WorkflowStageType.start => (
            'شروع',
            Icons.play_circle_outline,
            AsoudColors.primary
          ),
      };

  @override
  Widget build(BuildContext context) {
    final visible = widget.stages.where((stage) =>
        stage.title.toLowerCase().contains(query.toLowerCase())).toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
          child: Padding(
        padding: EdgeInsets.fromLTRB(
            16, 0, 16, MediaQuery.viewInsetsOf(context).bottom + 12),
        child: SizedBox(
          key: const ValueKey('approval-destination-sheet'),
          height: MediaQuery.sizeOf(context).height * .65,
          child: Column(children: [
            Row(children: [
              Expanded(
                  child: Text('انتخاب مقصد',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800))),
              IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: 'بستن',
                  icon: const Icon(Icons.close_rounded)),
            ]),
            const SizedBox(height: 8),
            if (widget.stages.length > 8)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: TextField(
                key: const ValueKey('approval-destination-search'),
                decoration: const InputDecoration(hintText: 'جستجوی مرحله...', prefixIcon: Icon(Icons.search_rounded)),
                onChanged: (value) => setState(() => query = value.trim()),
              )),
            Expanded(
                child: ListView(children: [
              if (widget.emptyLabel != null)
                _choice(context, '', widget.emptyLabel!, widget.returning
                    ? 'آخرین مرحله قابل اصلاح از سابقه اجرا انتخاب می‌شود.'
                    : 'خاتمهٔ همین اجرا با نتیجهٔ رد', widget.returning
                    ? Icons.history_rounded : Icons.stop_circle_outlined),
              if (visible.isEmpty)
                Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                        query.isNotEmpty ? 'مرحله‌ای با این نام یافت نشد.' :
                        widget.emptyLabel != null ? 'مرحلهٔ دیگری برای این مسیر وجود ندارد.' :
                        'مرحلهٔ مقصد معتبری وجود ندارد؛ ابتدا طراحی مراحل را تکمیل کنید.')),
              for (final stage in visible)
                _choice(context, stage.id, stage.title, _visual(stage.type).$1, _visual(stage.type).$2),
            ])),
          ]),
        ),
      )),
    );
  }
}

/// Edits the form fields of a user task.
class _StageFormPage extends StatefulWidget {
  const _StageFormPage({required this.fields, required this.executionRepository});
  final FormRepository executionRepository;
  final List<WorkflowFormFieldDefinition> fields;
  @override
  State<_StageFormPage> createState() => _StageFormPageState();
}

class _StageFormPageState extends State<_StageFormPage> {
  late List<WorkflowFormFieldDefinition> fields = [...widget.fields];
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const AsoudHeader(title: 'فرم مرحله'),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          WorkflowFormBuilder(
              fields: fields,
              onChanged: (value) => setState(() => fields = value)),
          Builder(builder: (_) {
            final mapped = fields.map((field) => field.toMap()).toList();
            return ExecutionSettings(repository: widget.executionRepository, fields: mapped,
              onChanged: () => setState(() => fields = mapped.map(WorkflowFormFieldDefinition.fromMap).toList()));
          }),
        ]),
        bottomNavigationBar: AsoudBottomActions(
          primaryLabel: 'تأیید فرم',
          onPrimary: () => Navigator.pop(context, fields),
          secondaryLabel: 'انصراف',
          onSecondary: () => Navigator.pop(context),
        ),
      );
}
