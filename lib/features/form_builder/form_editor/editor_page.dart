import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/offline/offline_failure.dart';
import '../form_repository.dart';
import '../form_runtime.dart';
import 'design/designer_shell.dart';
import 'design/designer_status_banner.dart';
import 'design/form_spec_card.dart';
import 'design/unsaved_changes_dialog.dart';
import 'editor_design_step.dart';
import 'editor_field_sheet.dart';
import 'editor_info_step.dart';
import 'editor_preview_step.dart';
import 'editor_rules_step.dart';
import 'editor_widgets.dart';
import 'request_review_editor.dart';

export 'design/designer_header.dart';
export 'design/editor_bottom_bar.dart';
export 'design/form_spec_card.dart';
export 'design/section_palette.dart';
export 'design/unsaved_changes_dialog.dart';
export 'editor_design_step.dart';
export 'editor_field_sheet.dart';
export 'editor_info_step.dart';
export 'editor_preview_step.dart';
export 'editor_rules_step.dart';
export 'editor_widgets.dart';

class FormEditorPage extends StatefulWidget {
  const FormEditorPage({
    required this.repository,
    required this.initial,
    super.key,
  });

  final FormRepository repository;
  final FormMap initial;

  @override
  State<FormEditorPage> createState() => _FormEditorPageState();
}

class _FormEditorPageState extends State<FormEditorPage> {
  late FormMap record = copyForm(widget.initial);
  late FormMap schema = migrateFormSchema(formMap(record['schema']));
  FormMap preview = {}, options = {};
  String? error, notice;
  bool busy = false, dirty = false, previewMode = false;
  // Set after a successful publish so the caller can bind the new revision.
  FormMap? result;
  Timer? autosave;
  final previewKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    record.putIfAbsent('client_id', newFormId);
    if (record['draft_local_only'] == true) {
      notice = record['draft_conflict'] == true ? localFormConflictMessage
          : 'نسخهٔ سرور در دسترس نیست؛ تغییرات فقط روی دستگاه ذخیره می‌شوند.';
    }
    loadOptions();
  }

  Future<void> loadOptions() async {
    try {
      final data = formMap(
        await widget.repository.call('get_options', {
          'company': widget.repository.company,
          if (schema['kind'] == 'Request') 'kind': 'Request',
          if (record['name'] != null && record['local'] != true)
            'form': record['name'],
        }),
      );
      if (mounted) {
        setState(() {
          options = data;
          final warning = data['department_notice'];
          if (record['draft_local_only'] != true && warning is String && warning.isNotEmpty) notice = warning;
        });
      }
    } catch (_) {
      if (mounted) {
        if (record['draft_local_only'] != true) {
          setState(() => notice = 'فهرست نقش و واحد در دسترس نیست؛ پیش‌نویس محلی قابل ذخیره است.');
        }
      }
    }
  }

  @override
  void dispose() {
    autosave?.cancel();
    super.dispose();
  }

  void change(VoidCallback update) {
    setState(() {
      update();
      dirty = true;
      error = null;
    });
    autosave?.cancel();
    autosave = Timer(const Duration(milliseconds: 1000), () async {
      try {
        await widget.repository.keepDraft({...record, 'schema': schema});
      } catch (e) {
        if (mounted) setState(() => error = offlineFailureMessage(e));
      }
    });
  }

  Future<bool> save([String? action]) async {
    autosave?.cancel();
    if (action != null && record['draft_local_only'] == true) {
      setState(() => error = record['draft_conflict'] == true ? localFormConflictMessage
          : 'انتشار پیش‌نویس دستگاه نیازمند دسترسی به نسخهٔ سرور است.');
      return false;
    }
    final problems = schemaProblems(schema);
    if (problems.isNotEmpty) {
      setState(() => error = problems.join('\n'));
      return false;
    }
    if (action != null &&
        !await formConfirm(
          context,
          action == 'publish'
              ? 'این نسخه برای کاربران مجاز فعال شود؟ ثبت‌های قبلی تغییر نمی‌کنند.'
              : 'فرم برای بررسی مدیر سیستم ارسال شود؟',
        )) {
      return false;
    }
    if (!mounted) return false;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved =
          await widget.repository.save({...record, 'schema': schema});
      if (!mounted) return false;
      record = saved;
      if (action != null && saved['local'] == true) {
        throw StateError(
          'پیش‌نویس روی دستگاه ذخیره شد؛ انتشار یا ارسال به سرور نیاز دارد.',
        );
      }
      if (action != null) {
        record = {
          ...formMap(await widget.repository.call('transition', {
            'name': record['name'],
            'action': action,
            'expected_version': record['draft_version'],
            'note': schema['change_note'] ?? '',
          })),
          'client_id': record['client_id'],
        };
        if (action == 'publish') result = record;
      }
      if (mounted) {
        setState(() {
          dirty = false;
          notice = record['draft_conflict'] == true ? localFormConflictMessage : record['local'] == true
              ? 'پیش‌نویس روی این دستگاه ذخیره شد؛ انتشار انجام نشده است.'
              : 'اطلاعات در سرور ذخیره شد.';
        });
      }
      return true;
    } catch (e) {
      if (mounted) setState(() => error = offlineFailureMessage(e));
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editField(FormMap section, [int? index]) async {
    final fields = formMaps(section['fields']);
    final result = await editSchemaField(
      context,
      schema,
      index == null
          ? {'key': 'f_${newFormId()}', 'label': '', 'type': 'Text'}
          : fields[index],
      repository: widget.repository,
    );
    if (result == null || !mounted) return;
    change(() {
      index == null ? fields.add(result) : fields[index] = result;
      section['fields'] = fields;
    });
  }

  Future<void> handleBack() async {
    if (previewMode) {
      setState(() => previewMode = false);
      return;
    }
    if (!dirty) {
      Navigator.pop(context, result);
      return;
    }
    final action = await showUnsavedChangesDialog(context);
    if (!mounted) return;
    if (action == UnsavedChangesAction.discardAndExit) {
      Navigator.pop(context, result);
    } else if (action == UnsavedChangesAction.saveAndExit) {
      final success = await save();
      if (success && mounted) Navigator.pop(context, result);
    }
  }

  Future<void> editFormInfo() async {
    await formSheet<void>(
      context,
      'مشخصات فرم',
      (sheetCtx, _) => EditorInfoStep(
        repository: widget.repository,
        schema: schema,
        options: options,
        change: change,
      ),
    );
  }

  Widget previewStep() => EditorPreviewStep(
        schema: schema,
        record: record,
        options: options,
        preview: preview,
        previewKey: previewKey,
        repository: widget.repository,
        busy: busy,
        change: change,
        save: save,
        onPreviewChanged: (v) => setState(() => preview = v),
        onError: (e) => setState(() { error = e; notice = null; }),
        onNotice: (n) => setState(() { notice = n; error = null; }),
      );

  @override
  Widget build(BuildContext context) {
    final company = widget.repository.company.isNotEmpty
        ? widget.repository.company
        : 'شرکت نمونه آسود';

    return PopScope(
      // After a publish the route must return the record, so the system back
      // gesture is routed through handleBack instead of popping with null.
      canPop: !dirty && !previewMode && result == null,
      onPopInvokedWithResult: (popped, _) async {
        if (!popped) await handleBack();
      },
      child: DesignerShell(
        title: previewMode ? 'پیش‌نمایش فرم' : 'طراحی فرم',
        subtitle: company,
        previewMode: previewMode,
        busy: busy,
        onBack: handleBack,
        onTogglePreview: () => setState(() => previewMode = !previewMode),
        onSave: () => save(),
        body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (previewMode) ...[
                  if (error != null) DesignerStatusBanner(error!, isError: true),
                  if (notice != null) DesignerStatusBanner(notice!, isError: false),
                  previewStep(),
                  const SizedBox(height: 16),
                ] else ...[
                  FormSpecCard(
                    schema: schema,
                    record: record,
                    onEdit: editFormInfo,
                  ),
                  const SizedBox(height: 16),
                  if (error != null) DesignerStatusBanner(error!, isError: true),
                  if (notice != null) DesignerStatusBanner(notice!, isError: false),
                  EditorDesignStep(
                    schema: schema,
                    change: change,
                    onEditField: editField,
                  ),
                  ExpansionTile(
                    title: const Text('قواعد شرطی فرم'),
                    children: [EditorRulesStep(schema: schema, change: change)],
                  ),
                  if (schema['kind'] == 'Request')
                    RequestReviewEditor(schema: schema, change: change),
                ],
              ],
        ),
      ),
    );
  }

}
