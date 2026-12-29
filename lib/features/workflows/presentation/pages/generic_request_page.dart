import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../../../hr/presentation/widgets/hr_document_print.dart';
import '../../../hr/data/personnel_file_repository.dart';
import '../../../hr/presentation/pages/personnel_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/frappe_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/offline/queued_offline_exception.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/persian_format.dart';
import '../../../../core/widgets/asoud_form.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../data/generic_request_repository.dart';
import '../../data/new_request_catalog.dart';
import '../../../request_types/domain/request_type_catalog.dart';
import '../../../form_builder/forms_page.dart';
import '../../../form_builder/form_repository.dart';
import '../../../form_builder/form_runtime/traffic_request_details.dart';
import '../../../form_builder/form_runtime/request_review_dialog.dart';
import '../../domain/entities/workflow_definition.dart';
import '../../domain/entities/request_models.dart';
import '../request_screen_registry.dart';
import '../widgets/request_status.dart';
import '../widgets/request_attachments.dart';
import '../widgets/request_field_widgets.dart';
import '../widgets/request_form_controller.dart';
import '../widgets/request_review_fields.dart';
import '../widgets/request_list_view.dart';
import 'request_flow_pages.dart';

/// «درخواست‌های من»: every request of the signed-in user, with a filter for
/// the system templates. Built on [RequestListView].
class GenericRequestsPage extends StatefulWidget {
  const GenericRequestsPage({
    required this.company,
    this.repository,
    this.createOnOpen = false,
    this.initialStatusGroup = 'all',
    this.personalWorkspace = false,
    this.documents = false,
    super.key,
  });
  final String company;
  final GenericRequestRepository? repository;
  final bool createOnOpen;
  final String initialStatusGroup;
  final bool personalWorkspace;
  final bool documents;
  @override
  State<GenericRequestsPage> createState() => _GenericRequestsPageState();
}

class _GenericRequestsPageState extends State<GenericRequestsPage> {
  @override
  void initState() {
    super.initState();
    if (widget.createOnOpen && !widget.documents) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _create();
      });
    }
  }

  late GenericRequestRepository repository = widget.repository ??
      GenericRequestRepository(context.read<FrappeApiClient>(), widget.company);
  var listKey = GlobalKey<RequestListViewState>();
  bool _openingPicker = false;
  late Future<List<Map<String, dynamic>>> types = _types();
  String? templateKey;

  @override
  void didUpdateWidget(covariant GenericRequestsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.company != oldWidget.company || widget.repository != oldWidget.repository) {
      if (oldWidget.repository == null) repository.dispose();
      repository = widget.repository ??
          GenericRequestRepository(context.read<FrappeApiClient>(), widget.company);
      listKey = GlobalKey<RequestListViewState>();
      templateKey = null;
      if (!widget.personalWorkspace) types = _types();
    }
  }

  Future<List<Map<String, dynamic>>> _types() async {
    try {
      final seen = <String>{};
      return [
        for (final row in await repository.options())
          if ('${row['template_key'] ?? ''}' case final key
              when key.isNotEmpty && seen.add(key))
            row,
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  void dispose() {
    if (widget.repository == null) repository.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final type = await pickRequestType(context, repository);
    if (type == null || !mounted) return;
    if (type['versioned_forms'] == true) {
      await Navigator.push(
          context,
          MaterialPageRoute<void>(
              builder: (_) => VersionedFormsPage(
                  company: widget.company, manage: false, fixedKind: true)));
      return;
    }
    final saved = await RequestScreenRegistry.openForm(
      context,
      repository,
      type,
    );
    if (saved == true) await listKey.currentState?.reload();
  }

  Future<void> _createPersonal() async {
    if (_openingPicker) return;
    final activeList = listKey;
    final company = widget.company;
    final currentRepository = repository;
    _openingPicker = true;
    final String? entry;
    try {
      entry = await Navigator.push<String>(context, MaterialPageRoute(
        builder: (_) => VersionedFormsPage(company: company,
            manage: false, initialKind: 'Request', fixedKind: true,
            personalRequestPicker: true, classicRequests: currentRepository),
      ));
    } finally {
      _openingPicker = false;
    }
    final submission = entry;
    if (!mounted || activeList != listKey || submission == null) return;
    await listKey.currentState?.reload();
    if (!mounted || activeList != listKey) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: const Text('درخواست ثبت شد.'),
      action: SnackBarAction(label: 'مشاهدهٔ درخواست', onPressed: () async {
        if (!mounted || activeList != listKey) return;
        if (submission.startsWith('request:')) {
          await RequestScreenRegistry.openDetail(context, repository, submission.substring(8));
        } else {
          await _openEntry(submission);
        }
        if (mounted && activeList == listKey) await listKey.currentState?.reload();
      }),
    ));
  }

  Future<void> _openPersonal(RequestSummary row) async {
    if (row.raw['source'] == 'entry') {
      await _openEntry('${row.raw['entry_name']}', builtin: '${row.raw['builtin_key'] ?? ''}');
    } else {
      await RequestScreenRegistry.openDetail(context, repository, row.name, templateKey: row.templateKey);
    }
  }

  Future<void> _openEntry(String entry, {String builtin = ''}) async {
    final forms = FormRepository(context.read<FrappeApiClient>(), widget.company);
    if (builtin.isEmpty) {
      try {
        final data = formMap(await forms.call('get_entry', {'name': entry}));
        builtin = '${data['builtin_key'] ?? ''}';
      } catch (_) {
        // The authorized detail page has the retry/error UI.
      }
    }
    if (!mounted) return;
    await Navigator.push<void>(context, MaterialPageRoute(
      builder: (_) => TrafficRequestDetailsPage(repository: forms, entry: entry,
        genericTitle: builtin.isEmpty ? 'جزئیات درخواست' : null,
        salaryAdvance: builtin == 'salary_advance',
        employmentCertificate: builtin == 'employment_certificate',
        shiftChange: builtin == 'shift_change', settlement: builtin == 'settlement',
        training: builtin == 'training', equipment: builtin == 'equipment',
        periodKind: const {'mission', 'overtime'}.contains(builtin) ? builtin : null,
      ),
    ));
  }

  Widget _templateFilter() => FutureBuilder<List<Map<String, dynamic>>>(
        future: types,
        builder: (context, snapshot) {
          final rows = snapshot.data ?? const [];
          if (rows.isEmpty) return const SizedBox.shrink();
          return Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('همه انواع'),
                selected: templateKey == null,
                onSelected: (_) => setState(() => templateKey = null),
              ),
              for (final row in rows)
                ChoiceChip(
                  label: Text(
                    '${row['workflow_title'] ?? row['short_title'] ?? ''}',
                  ),
                  selected: templateKey == row['template_key'],
                  onSelected: (_) =>
                      setState(() => templateKey = '${row['template_key']}'),
                ),
            ],
          );
        },
      );

  Future<void> _openDocument(RequestSummary row) async {
    final files = PersonnelFileRepository(context.read<FrappeApiClient>());
    Future<({String filename, String contentBase64})> download() async {
      final document = await repository.personalDocument(row.name);
      final source = document['source'];
      final native = '${document['native_name'] ?? ''}';
      if (source == 'contract' && native.isNotEmpty) {
        return files.contractFile(native);
      }
      if (source == 'certificate' && row.name.startsWith('certificate:')) {
        final file = await repository.certificate(row.name.substring('certificate:'.length));
        return (filename: file.filename, contentBase64: base64Encode(file.bytes));
      }
      if (document['has_print'] == true &&
          '${document['print_html'] ?? ''}'.trim().isNotEmpty) {
        final bytes = await convertHrDocument('${document['print_html']}');
        return (filename: 'document.pdf', contentBase64: base64Encode(bytes));
      }
      throw const FormatException('فایل سند در دسترس نیست.');
    }
    await Navigator.push<void>(context, MaterialPageRoute(
      builder: (_) => PersonnelDocumentDetailsPage.workspace(
        load: () => repository.personalDocument(row.name),
        download: download,
        preview: (context, filename) async {
          try {
            final file = await download();
            final bytes = base64Decode(file.contentBase64);
            if (bytes.length < 4 || ascii.decode(bytes.take(4).toList(), allowInvalid: true) != '%PDF') {
              throw const FormatException('فایل PDF معتبر نیست.');
            }
            if (!context.mounted) return;
            await Printing.layoutPdf(onLayout: (_) async => bytes, name: file.filename);
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('پیش‌نمایش فایل ممکن نشد.')));
            }
          }
        },
      ),
    ));
  }

  @override
  Widget build(BuildContext context) => widget.documents
      ? RequestListView(
          key: listKey, repository: repository, title: 'اسناد من',
          personalWorkspace: true, documents: true, onOpen: _openDocument,
          searchHint: 'جستجو در اسناد ...', emptyText: 'سندی در دسترس نیست.',
          cardBuilder: (_, item) => PersonalRequestCard(item, document: true),
        )
      : widget.personalWorkspace
      ? RequestListView(
            key: listKey, repository: repository, initialStatusGroup: widget.initialStatusGroup,
            title: 'درخواست‌های من', subtitle: widget.company,
            personalWorkspace: true, onCreate: _createPersonal, onOpen: _openPersonal,
            cardBuilder: (_, item) => PersonalRequestCard(item),
          )
      : RequestListView(
        key: listKey,
        repository: repository,
        initialStatusGroup: widget.initialStatusGroup,
        templateKey: templateKey,
        title: 'درخواست‌های من',
        subtitle: 'ثبت و پیگیری درخواست‌ها',
        header: Column(
          children: [
            _templateFilter(),
            TextButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => VersionedFormsPage(
                      company: widget.company, manage: false, initialKind: 'Request', fixedKind: true),
                ),
              ),
              icon: const Icon(Icons.dynamic_form_outlined),
              label: const Text('فرم‌های درخواست'),
            ),
          ],
        ),
      );
}

class GenericRequestPage extends StatefulWidget {
  const GenericRequestPage({
    required this.repository,
    this.definition,
    this.existing,
    this.onConfirmed,
    super.key,
  });
  final GenericRequestRepository repository;
  final void Function(Map<String, dynamic>)? onConfirmed;

  /// The request type chosen beforehand; without it the form offers a choice.
  final Map<String, dynamic>? definition;

  /// A submitted request to edit before it is reviewed.
  final Map<String, dynamic>? existing;
  @override
  State<GenericRequestPage> createState() => _GenericRequestPageState();
}

class _GenericRequestPageState extends State<GenericRequestPage> {
  final formKey = GlobalKey<FormState>();
  final subject = TextEditingController(),
      project = TextEditingController(),
      department = TextEditingController(),
      requiredBy = TextEditingController(),
      priority = TextEditingController(text: 'Normal');
  late Future<List<Map<String, dynamic>>> options = widget.repository.options();
  Map<String, dynamic>? selected;
  RequestFormController? form;
  String? error;
  bool saving = false;
  bool reviewing = false;
  final requestId = GenericRequestRepository.requestId();
  bool get editing => widget.existing != null;

  /// A system template shown by the generic form: the server derives its
  /// priority, project and department.
  bool get isTemplate => '${selected?['template_key'] ?? ''}'.isNotEmpty;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) subject.text = '${existing['subject'] ?? ''}';
    final definition = widget.definition;
    if (definition != null) select(definition);
  }

  /// Switches to a request type: a new form controller with its defaults.
  void select(Map<String, dynamic> row) {
    selected = row;
    form?.dispose();
    form = RequestFormController.fromType(
      row,
      existing: editing ? widget.existing : null,
      loadOptions: RequestFormController.loaderFor(widget.repository),
      subject: subject,
    );
  }

  @override
  void dispose() {
    form?.dispose();
    for (final c in [subject, project, department, requiredBy, priority]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _valid() {
    // Both run so that every error is shown.
    final fields = formKey.currentState!.validate();
    final values = form!.validate();
    return fields && values;
  }

  Future<void> save() async {
    if (saving || form == null || !_valid()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final name = '${widget.existing!['name']}';
      final uploads = form!.attachmentUploads();
      final removed = form!.removedAttachmentNames;
      final values = form!.payloadValues();
      final text = form!.subjectMode == 'input' ? subject.text.trim() : '';
      if (uploads.isEmpty && removed.isEmpty) {
        await widget.repository.update(name, text, values);
      } else {
        await widget.repository.update(
          name,
          text,
          values,
          attachments: uploads,
          removeAttachments: removed,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on QueuedOfflineException catch (e) {
      // Safe on the device; the queue sends it when the connection returns.
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = requestErrorMessage(e, 'ذخیره تغییرات انجام نشد.'),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> submit() async {
    if (editing) return save();
    if (saving || selected == null || form == null || !_valid()) return;
    final uploads = form!.attachmentUploads();
    final templateKey = '${selected!['template_key'] ?? ''}';
    final payload = <String, dynamic>{
      'workflow_definition': selected!['name'],
      if (templateKey.isNotEmpty) 'template_key': templateKey,
      'subject': form!.subjectMode == 'input' ? subject.text.trim() : '',
      // A system template derives these from its values on the server.
      if (!isTemplate) ...{
        'priority': priority.text,
        'project': project.text.trim(),
        'department': department.text.trim(),
        if (requiredBy.text.isNotEmpty) 'required_by': requiredBy.text,
      },
      'values': form!.payloadValues(),
      'attachments': uploads,
    };
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final client = context.read<FrappeApiClient?>();
      final user = client?.isAuthenticated == true ? await client!.getCurrentUser() : null;
      if (!mounted) return;
      final typeTitle = '${selected!['workflow_title']}';
      final entered = payload['values'] as Map<String, dynamic>;
      final fields = requestReviewFields(form!, entered);
      final rows = <ReviewLine>[
        if (user != null) (label: 'متقاضی', value: user.employeeName ?? user.fullName),
        if (subject.text.trim().isNotEmpty) (label: 'عنوان ثبت', value: subject.text.trim()),
        if (!isTemplate && priority.text.trim().isNotEmpty) (label: 'اولویت', value: priority.text.trim()),
        if (!isTemplate && project.text.trim().isNotEmpty) (label: 'پروژه', value: project.text.trim()),
        if (!isTemplate && department.text.trim().isNotEmpty) (label: 'واحد', value: department.text.trim()),
        if (!isTemplate && requiredBy.text.isNotEmpty)
          (label: 'مهلت', value: formatJalaliIso(requiredBy.text)),
        ...fields.rows,
      ];
      setState(() => reviewing = true);
      final result = await showRequestReview<Map<String, dynamic>>(context,
        title: 'بازبینی $typeTitle', rows: rows, notes: fields.notes,
        attachments: uploads.map((item) => item['filename'] ?? 'پیوست خصوصی').toList(),
        send: () async {
          final response = await widget.repository.create(payload, requestId);
          if (response == null || '${response['name'] ?? ''}'.isEmpty) {
            throw const ApiException(kind: ApiFailureKind.network, code: 'REQUEST_IN_PROGRESS',
                message: 'نتیجهٔ ارسال هنوز مشخص نیست. در تلاش دوباره، وضعیت همین ثبت بررسی می‌شود.');
          }
          return response;
        },
      );
      if (!mounted || result == null) return;
      if (widget.onConfirmed != null && result['local_preview'] != true) {
        widget.onConfirmed!(result);
        Navigator.pop(context, true);
        return;
      }
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => RequestSubmittedPage(
            request: result,
            repository: widget.repository,
            typeTitle: '${selected!['workflow_title']}',
          ),
        ),
        result: true,
      );
    } catch (failure) {
      if (mounted) {
        setState(
          () => error = requestErrorMessage(failure, 'بازبینی درخواست انجام نشد؛ اطلاعات فرم محفوظ است.'),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          reviewing = false;
          saving = false;
        });
      }
    }
  }

  List<WorkflowFormFieldDefinition> get _fields => form?.fields ?? const [];

  /// A section card; item tables carry their own title, so [title] may be empty.
  Widget _card(String title, List<Widget> children) =>
      RequestFormCard(title: title, children: children);

  Widget _banner(Map<String, dynamic> type) {
    final icon = requestIconFor('${type['icon_key']}');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: icon.color.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          AsoudIconBox(icon: icon.icon, color: icon.color, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'فرم ${type['workflow_title']}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  editing
                      ? 'تا پیش از بررسی می‌توانید درخواست را اصلاح کنید.'
                      : 'لطفاً موارد را تکمیل و ثبت کنید.',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AsoudColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) =>
      FutureBuilder<List<Map<String, dynamic>>>(
        future: options,
        builder: (context, snapshot) {
          final type = selected;
          final chooseType = widget.definition == null;
          // Existing records keep their own edit path.
          final choices = editing
              ? snapshot.data ?? const <Map<String, dynamic>>[]
              : (snapshot.data ?? const <Map<String, dynamic>>[])
                  .where(isApprovedHrRequestType)
                  .toList();
          final all = _fields;
          final controller = form;
          return AsoudFormPage(
            title:
                type == null ? 'ثبت درخواست جدید' : '${type['workflow_title']}',
            subtitle: editing
                ? 'ویرایش درخواست'
                : '${type?['short_title'] ?? ''}'.isEmpty
                    ? 'ثبت و پیگیری'
                    : '${type!['short_title']}',
            formKey: formKey,
            saving: saving && !reviewing,
            error: error,
            onSave: submit,
            saveLabel: editing ? 'ذخیره تغییرات' : 'ثبت درخواست',
            children: [
              if (chooseType && snapshot.hasError)
                TextButton(
                  onPressed: () =>
                      setState(() => options = widget.repository.options()),
                  child: const Text('دریافت انواع درخواست ناموفق؛ تلاش دوباره'),
                ),
              if (chooseType && !snapshot.hasData && !snapshot.hasError)
                const LinearProgressIndicator(),
              if (type != null) _banner(type),
              _card('اطلاعات درخواست', [
                if (chooseType) ...[
                  DropdownButtonFormField<String>(
                    decoration:
                        const InputDecoration(labelText: 'نوع درخواست *'),
                    initialValue: type?['name'] as String?,
                    items: [
                      for (final row in choices)
                        DropdownMenuItem(
                          value: '${row['name']}',
                          child: Text('${row['workflow_title']}'),
                        ),
                    ],
                    validator: (value) =>
                        value == null ? 'نوع درخواست را انتخاب کنید.' : null,
                    onChanged: saving
                        ? null
                        : (value) => setState(
                              () => select(
                                choices.firstWhere(
                                  (row) => row['name'] == value,
                                ),
                              ),
                            ),
                  ),
                  if (snapshot.hasData && choices.isEmpty)
                    const Text(
                      'گردش‌کار عمومی آماده‌ای برای این دفتر تعریف نشده است.',
                    ),
                  const SizedBox(height: 12),
                ],
                if (controller == null || controller.subjectMode == 'input')
                  AsoudFormField(
                    controller: subject,
                    label: 'عنوان درخواست *',
                    enabled: !saving,
                    validator: (value) => (value?.trim().length ?? 0) < 3 ||
                            (value?.length ?? 0) > 140
                        ? 'عنوان ۳ تا ۱۴۰ نویسه باشد.'
                        : null,
                  ),
                if (controller != null)
                  for (final field in all)
                    if (field.type != 'Item Table' &&
                        field.type != 'Attachment')
                      RequestFieldWidget(
                        controller: controller,
                        field: field,
                        enabled: !saving,
                        unified: true,
                      ),
              ]),
              if (controller != null)
                for (final field in all)
                  if (field.type == 'Item Table')
                    _card('', [
                      RequestFieldWidget(
                        controller: controller,
                        field: field,
                        enabled: !saving,
                        unified: true,
                      ),
                    ]),
              if (controller != null && !editing)
                _card('پیوست‌ها', [
                  RequestAttachmentsPicker(
                    controller: controller,
                    enabled: !saving,
                    onMessage: (text) => setState(() => error = text),
                  ),
                  for (final field in all)
                    if (field.type == 'Attachment')
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: RequestFieldWidget(
                          controller: controller,
                          field: field,
                          enabled: !saving,
                          unified: true,
                        ),
                      ),
                ]),
              if (controller != null && editing)
                for (final field in all)
                  if (field.type == 'Attachment')
                    _card('فایل پیوست', [
                      RequestFieldWidget(
                        controller: controller,
                        field: field,
                        enabled: !saving,
                        unified: true,
                      ),
                    ]),
              if (!isTemplate)
                Card(
                  margin: AsoudFormStyle.sectionMargin,
                  child: ExpansionTile(
                    initiallyExpanded: false,
                    maintainState: true,
                    tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                    childrenPadding: AsoudFormStyle.sectionPadding,
                    title: const Text(
                      'اطلاعات تکمیلی (اختیاری)',
                      style: AsoudFormStyle.sectionTitle,
                    ),
                    children: [
                      AsoudFormDropdown(
                        controller: priority,
                        label: 'اولویت',
                        enabled: !saving && !editing,
                        options: const {
                          'Low': 'پایین',
                          'Normal': 'متوسط',
                          'High': 'بالا',
                          'Urgent': 'فوری',
                        },
                      ),
                      AsoudFormField(
                        controller: project,
                        label: 'شناسه پروژه',
                        enabled: !saving && !editing,
                      ),
                      AsoudFormField(
                        controller: department,
                        label: 'شناسه واحد سازمانی',
                        enabled: !saving && !editing,
                      ),
                      AsoudFormDateField(
                        controller: requiredBy,
                        label: 'تاریخ نیاز',
                        enabled: !saving && !editing,
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      );
}
