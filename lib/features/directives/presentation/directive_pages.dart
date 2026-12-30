import 'dart:convert';

import '../../office_setup/data/repositories/frappe_office_repository.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/frappe_client.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/asoud_ui.dart';
import '../data/directive_repository.dart';
import '../domain/directive_models.dart';
import '../directive_navigation.dart';
import 'widgets/directive_widgets.dart';
import 'widgets/directive_scope_guard.dart';
import 'widgets/directive_people_picker.dart';

class DirectiveCreatePage extends StatefulWidget {
  const DirectiveCreatePage(
      {required this.company, this.id, this.repository, super.key});
  final String company;
  final String? id;
  final DirectiveRepository? repository;
  @override
  State<DirectiveCreatePage> createState() => _DirectiveCreatePageState();
}

class _DirectiveCreatePageState extends State<DirectiveCreatePage> {
  late final DirectiveRepository repo = widget.repository ??
      ApiDirectiveRepository(context.read<FrappeApiClient>());
  final form = GlobalKey<FormState>();
  final subject = TextEditingController(), body = TextEditingController();
  DirectiveOptions? options;
  Set<String> recordActions = {};
  final people = <DirectivePerson>[];
  String? id, primary, error;
  String priority = 'Medium';
  DateTime? due, reminder;
  bool allowTransfer = false, busy = false, uploading = false, loading = true;
  bool confidential = false;
  String? savedState;
  String _snapshot() => jsonEncode([
    subject.text, body.text, priority, due?.microsecondsSinceEpoch,
    reminder?.microsecondsSinceEpoch, people.map((p) => p.id).toList(),
    primary, allowTransfer, confidential, attachments.map((f) => f.id).toList(),
  ]);
  bool get dirty => savedState != null && _snapshot() != savedState;
  List<DirectiveAttachment> attachments = [];
  Future<void> Function()? pending;
  bool get locked => busy || uploading || pending != null;
  @override
  void initState() {
    super.initState();
    id = widget.id;
    _load();
  }

  @override
  void dispose() {
    subject.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final opts = await repo.options(widget.company);
      final detail =
          id == null ? null : await repo.getDirective(widget.company, id!);
      if (!mounted) return;
      if (detail != null && !detail.can('save_draft')) {
        throw StateError('این دستور قابل ویرایش نیست.');
      }
      setState(() {
        options = opts;
        recordActions = detail?.allowedActions ?? opts.allowedActions;
        loading = false;
        error = null;
        if (detail != null) {
          subject.text = detail.subject;
          body.text = detail.body;
          priority = detail.priority;
          due = detail.dueDate;
          reminder = detail.reminderAt;
          people
            ..clear()
            ..addAll(detail.executors.map((e) => e.person));
          primary =
              detail.executors.where((e) => e.isPrimary).firstOrNull?.person.id;
          allowTransfer = detail.allowTransfer;
          confidential = detail.confidential;
          attachments = List.of(detail.attachments);
        }
        savedState = _snapshot();
        if (detail != null) attachments.addAll(detail.stagedAttachments);
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          error = directiveError(e);
          loading = false;
        });
      }
    }
  }

  DirectiveDraft _draft() => DirectiveDraft(
      id: id,
      subject: subject.text.trim(),
      body: body.text.trim(),
      priority: priority,
      dueDate: due,
      reminderAt: reminder,
      executorIds: people.map((p) => p.id).toList(),
      primaryId: primary,
      allowTransfer: allowTransfer,
      confidential: confidential,
      attachments: List.of(attachments));
  void _markAttachmentsBound() {
    attachments = attachments.map((file) => DirectiveAttachment(
        id: file.id, filename: file.filename, size: file.size,
        contentType: file.contentType)).toList();
  }

  Future<void> _save(bool issue) async {
    if (busy || uploading || !recordActions.contains(issue ? 'issue' : 'save_draft')) return;
    if (pending == null) {
      if (issue &&
          (!(form.currentState?.validate() ?? false) ||
              people.isEmpty ||
              primary == null ||
              due == null)) {
        setState(() => error =
            'موضوع، شرح، مهلت، حداقل یک مجری و یک مسئول اصلی را مشخص کنید.');
        return;
      }
      final draft = _draft();
      final key = directiveRequestKey();
      pending = () async {
        final saved = issue
            ? await repo.issue(widget.company, draft, requestKey: key,
                onDraftSaved: (savedId) {
                if (mounted) {
                  setState(() {
                    id = savedId;
                    _markAttachmentsBound();
                  });
                }
              })
            : await repo.saveDraft(widget.company, draft, requestKey: key);
        if (!mounted) return;
        setState(() {
          id = saved;
          _markAttachmentsBound();
          pending = null;
          savedState = _snapshot();
        });
        if (!issue) {
          final current = await repo.getDirective(widget.company, saved);
          if (!mounted) return;
          setState(() => recordActions = current.allowedActions);
        }
        if (issue) {
          await Navigator.of(context).pushReplacement<void, void>(
              MaterialPageRoute(
                  builder: (_) => DirectiveDetailPage(
                      company: widget.company, id: saved, repository: repo)));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('پیش‌نویس روی سرور ذخیره شد.')));
        }
      };
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await pending!();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = directiveError(e);
          if (e is ApiException &&
              [
                ApiFailureKind.validation,
                ApiFailureKind.forbidden,
                ApiFailureKind.conflict
              ].contains(e.kind)) {
            pending = null;
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => DirectiveScopeGuard(repository: repo,
      isDirty: () => dirty || pending != null, child: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          backgroundColor: AsoudColors.background,
          appBar: const AsoudHeader(
              title: 'صدور دستور',
              action:
                  Icon(Icons.assignment_outlined, color: AsoudColors.primary),
              subtitle: 'پیش‌نویس · اطلاعات تا ابلاغ قابل تغییر است'),
          bottomNavigationBar: DirectiveBottomBar(
              company: widget.company,
              selectedIndex: 2,
              beforeLeave: () => confirmDirectiveExit(context, dirty || pending != null),
              enabled: !busy && !uploading),
          body: loading
              ? const Center(child: CircularProgressIndicator())
              : Form(
                  key: form,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    if (error != null)
                      DirectiveError(error!,
                          onRetry: options == null ? _load : null),
                    if (pending != null && !busy)
                      const Text(
                          'نتیجه درخواست هنوز قطعی نیست؛ با «تلاش دوباره» همان درخواست پیگیری می‌شود.'),
                    if (options != null && id == null &&
                        !options!.allowedActions.contains('save_draft'))
                      const DirectiveError(
                          'مجوز ایجاد و صدور دستور در این دفتر را ندارید.'),
                    if (options != null && (id != null || options!.allowedActions.contains('save_draft'))) ...[
                      DirectiveSection(
                          title: 'مشخصات دستور',
                          child: Column(children: [
                            TextFormField(
                                controller: subject,
                                readOnly: locked,
                                maxLength: 200,
                                decoration: InputDecoration(
                                    label:
                                        directiveFieldLabel('موضوع دستور *')),
                                validator: (v) => (v ?? '').trim().isEmpty
                                    ? 'موضوع را وارد کنید.'
                                    : null),
                            const SizedBox(height: 12),
                            TextFormField(
                                controller: body,
                                readOnly: locked,
                                minLines: 4,
                                maxLines: 9,
                                decoration: InputDecoration(
                                    label: directiveFieldLabel('شرح دستور *')),
                                validator: (v) => (v ?? '').trim().isEmpty
                                    ? 'شرح را وارد کنید.'
                                    : null),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                                initialValue: priority,
                                key: ValueKey(priority),
                                decoration:
                                    const InputDecoration(labelText: 'اولویت'),
                                items: options!.priorities
                                    .map((p) => DropdownMenuItem(
                                        value: p.value,
                                        child: Text(p.label,
                                            style: TextStyle(
                                                color: directivePriorityColor(
                                                    p.value)))))
                                    .toList(),
                                onChanged: locked
                                    ? null
                                    : (v) => setState(() => priority = v!)),
                            const SizedBox(height: 12),
                            DirectiveDateField(
                                label: 'مهلت انجام *',
                                value: due,
                                firstDate: options!.today,
                                onChanged: locked
                                    ? null
                                    : (v) => setState(() => due = v)),
                            const SizedBox(height: 12),
                            DirectiveDateField(
                                label: 'روز یادآوری (اختیاری)',
                                value: reminder,
                                firstDate: options!.today,
                                lastDate: due,
                                onChanged: locked
                                    ? null
                                    : (day) async {
                                        final time = await showTimePicker(
                                            context: context,
                                            initialTime: reminder == null
                                                ? TimeOfDay.now()
                                                : TimeOfDay.fromDateTime(
                                                    reminder!),
                                            helpText:
                                                'ساعت یادآوری به وقت دستگاه شما',
                                            builder: (context, child) =>
                                                MediaQuery(
                                                    data: MediaQuery.of(context)
                                                        .copyWith(
                                                            alwaysUse24HourFormat:
                                                                true),
                                                    child: child!));
                                        if (time != null && mounted) {
                                          setState(() => reminder = DateTime(
                                              day.year,
                                              day.month,
                                              day.day,
                                              time.hour,
                                              time.minute));
                                        }
                                      }),
                            if (reminder != null)
                              ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(formatJalaliDateTime(reminder!)),
                                  subtitle: const Text(
                                      'به وقت دستگاه شما، تبدیل‌شده به ساعت سازمان؛ ارسال پس از ابلاغ دستور و فقط با فعال بودن زمان‌بند سرور'),
                                  trailing: IconButton(
                                      tooltip: 'حذف یادآوری',
                                      onPressed: locked
                                          ? null
                                          : () =>
                                              setState(() => reminder = null),
                                      icon: const Icon(Icons.close))),
                          ])),
                      DirectiveSection(
                          title: 'مجریان و مسئول اصلی',
                          color: AsoudColors.cyan,
                          child: Column(children: [
                            for (final p in people)
                              ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(p.name),
                                  subtitle: Text(primary == p.id
                                      ? 'مسئول اصلی'
                                      : p.description),
                                  leading: IconButton(
                                      tooltip: 'انتخاب مسئول اصلی',
                                      icon: Icon(
                                          primary == p.id
                                              ? Icons.radio_button_checked
                                              : Icons.radio_button_off,
                                          color: AsoudColors.primary),
                                      onPressed: locked
                                          ? null
                                          : () =>
                                              setState(() => primary = p.id)),
                                  trailing: IconButton(
                                      tooltip: 'حذف مجری',
                                      icon: const Icon(Icons.close),
                                      onPressed: locked
                                          ? null
                                          : () => setState(() {
                                                people.remove(p);
                                                if (primary == p.id) {
                                                  primary = null;
                                                }
                                              }))),
                            OutlinedButton.icon(
                                icon: const Icon(Icons.person_add_alt),
                                label: const Text('انتخاب مجریان'),
                                onPressed: locked
                                    ? null
                                    : () async {
                                        final selected = repo is DirectivePeopleRepository
                                            ? await pickPagedDirectivePeople(context,
                                                repo as DirectivePeopleRepository, widget.company, selected: people)
                                            : await pickDirectivePeople(context, options!.people, people);
                                        if (selected != null && mounted) {
                                          setState(() {
                                            people..clear()..addAll(selected);
                                            if (!people.any((p) => p.id == primary)) {
                                              primary = null;
                                            }
                                            if (people.length == 1) {
                                              primary = people.single.id;
                                            }
                                          });
                                        }
                                      }),
                            const Text(
                                'هر مجری گزارش مستقل می‌دهد؛ تأیید نهایی فقط با صادرکننده است.',
                                style: TextStyle(
                                    fontSize: 12, color: AsoudColors.muted)),
                          ])),
                      DirectiveSection(
                          title: 'پیوست‌های دستور',
                          color: AsoudColors.warning,
                          collapsible: true,
                          child: id == null
                              ? const Text(
                                  'برای افزودن پیوست، ابتدا پیش‌نویس را ذخیره کنید.')
                              : DirectiveAttachmentPicker(
                                  repository: repo,
                                  company: widget.company,
                                  directiveId: id,
                                  policy: options!.filePolicy,
                                  attachments: attachments,
                                  enabled: !busy && pending == null,
                                  canUpload: recordActions.contains('upload'),
                                  canDiscard: recordActions.contains('discard_attachment'),
                                  onChanged: (v) =>
                                      setState(() => attachments = v),
                                  onBusyChanged: (v) =>
                                      setState(() => uploading = v))),
                      DirectiveSection(
                          title: 'ارجاع و پیگیری',
                          color: AsoudColors.purple,
                          collapsible: true,
                          child: Column(children: [
                            SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text(
                                    'اجازه انتقال مسئولیت توسط مجری'),
                                value: allowTransfer,
                                onChanged: locked
                                    ? null
                                    : (v) => setState(() => allowTransfer = v)),
                            SwitchListTile(
                                title: const Text('دستور محرمانه'),
                                subtitle: const Text('متن دستور در اعلان نمایش داده نمی‌شود.'),
                                value: confidential,
                                onChanged: locked ? null : (v) =>
                                    setState(() => confidential = v)),
                            const Text(
                                'انتقال، لغو و تمدید با مجوز و دلیل ثبت می‌شوند؛ تعیین جانشین از کارتابل مدیر مجاز انجام می‌شود.'),
                          ])),
                      if (busy) const LinearProgressIndicator(),
                      if (pending != null && !busy)
                        FilledButton(
                            onPressed: () => _save(false),
                            child: const Text('تلاش دوباره'))
                      else
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          OutlinedButton(
                              onPressed: locked || !recordActions.contains('save_draft') ? null : () => _save(false),
                              child: const Text('ذخیره پیش‌نویس')),
                          FilledButton(
                              onPressed: locked || !recordActions.contains('issue') ? null : () => _save(true),
                              child: const Text('صدور دستور')),
                        ]),
                    ],
                  ])))));
}

class DirectiveDetailPage extends StatefulWidget {
  const DirectiveDetailPage(
      {required this.id, this.company = '', this.repository, super.key});
  final String id, company;
  final DirectiveRepository? repository;
  @override
  State<DirectiveDetailPage> createState() => _DirectiveDetailPageState();
}

class _DirectiveDetailPageState extends State<DirectiveDetailPage> {
  late DirectiveRepository repo = widget.repository ??
      ApiDirectiveRepository(context.read<FrappeApiClient>());
  DirectiveDetail? detail;
  List<DirectiveReport> reports = [];
  List<DirectiveHistory> history = [];
  String? reportCursor, historyCursor, error;
  String? reportError, historyError;
  int loadGeneration = 0;
  DirectivePerson? reportAuthor;
  bool loading = true, busy = false;
  int tab = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++loadGeneration;
    try {
      final d = await repo.getDirective(widget.company, widget.id);
      if (mounted && generation == loadGeneration) {
        setState(() {
          detail = d;
          reports = [];
          history = [];
          reportCursor = historyCursor = null;
          loading = false;
          error = null;
        });
        await Future.wait([
          _loadTab(true, generation),
          _loadTab(false, generation),
        ]);
      }
    } catch (e) {
      if (mounted && generation == loadGeneration) {
        setState(() {
          detail = null;
          reports = [];
          history = [];
          error = directiveError(e);
          loading = false;
        });
      }
    }
  }

  bool _accessLost(Object e) => e is ApiException && const {
    ApiFailureKind.forbidden, ApiFailureKind.unauthenticated,
    ApiFailureKind.cancelled,
  }.contains(e.kind);

  Future<void> _loadTab(bool report, int generation) async {
    try {
      if (report) {
        final page = await repo.reports(widget.company, widget.id,
            author: reportAuthor?.id);
        if (!mounted || generation != loadGeneration) return;
        setState(() {
          reports = page.items;
          reportCursor = page.nextCursor;
          reportError = null;
        });
      } else {
        final page = await repo.history(widget.company, widget.id);
        if (!mounted || generation != loadGeneration) return;
        setState(() {
          history = page.items;
          historyCursor = page.nextCursor;
          historyError = null;
        });
      }
    } catch (e) {
      if (!mounted || generation != loadGeneration) return;
      setState(() {
        if (_accessLost(e)) {
          loadGeneration++;
          detail = null;
          reports = [];
          history = [];
          error = directiveError(e);
        } else if (report) {
          reportError = directiveError(e);
        } else {
          historyError = directiveError(e);
        }
      });
    }
  }

  Future<void> _more(bool report) async {
    if (busy) return;
    final generation = loadGeneration;
    setState(() => busy = true);
    try {
      if (report) {
        final page = await repo.reports(widget.company, widget.id,
            cursor: reportCursor, author: reportAuthor?.id);
        if (mounted && generation == loadGeneration) {
          setState(() {
            reports.addAll(page.items);
            reportCursor = page.nextCursor;
          });
        }
      } else {
        final page = await repo.history(widget.company, widget.id,
            cursor: historyCursor);
        if (mounted && generation == loadGeneration) {
          setState(() {
            history.addAll(page.items);
            historyCursor = page.nextCursor;
          });
        }
      }
    } catch (e) {
      if (mounted && generation == loadGeneration) {
        if (_accessLost(e)) {
          await _load();
        } else {
          setState(() {
            if (report) { reportError = directiveError(e); }
            else { historyError = directiveError(e); }
          });
        }
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _activeOffice() async {
    final current = repo;
    if (current is! ApiDirectiveRepository || current.client is! FrappeClient) return true;
    final client = current.client as FrappeClient;
    if (client.queueOffice == detail?.company) return true;
    final company = detail!.company;
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('تغییر دفتر برای انجام عملیات'),
      content: Text('برای انجام این عملیات، دفتر فعال به «$company» تغییر کند؟'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تغییر دفتر'))],
    ));
    if (confirmed != true || !mounted) return false;
    try {
      final offices = FrappeOfficeRepository(client);
      final available = await offices.listOffices();
      final office = available.where((row) => row.companyId == company).firstOrNull;
      if (office == null) throw StateError('دفتر مقصد در دسترس نیست.');
      await offices.setDefaultOffice(office);
      if (!mounted || client.queueOffice != company) return false;
      await client.getCurrentUser();
      if (!mounted) return false;
      setState(() {
        loadGeneration++;
        repo = ApiDirectiveRepository(client);
        detail = null;
        reports = []; history = [];
        loading = true;
      });
      await _load();
    } catch (e) {
      if (mounted) setState(() => error = directiveError(e));
    }
    // The user acts on newly loaded permissions, never on a pre-switch action.
    return false;
  }

  Future<void> _action(String action, {DirectiveReport? report}) async {
    if (!await _activeOffice() || !mounted || detail == null) return;
    final d = detail!;
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => _DirectiveActionPage(
            detail: d,
            company: d.company,
            repository: repo,
            action: action,
            report: report)));
    if (mounted) await _load();
  }

  Future<void> _filterReports(DirectivePerson? person) async {
    if (busy) return;
    final generation = loadGeneration;
    setState(() => busy = true);
    try {
      final page =
          await repo.reports(widget.company, widget.id, author: person?.id);
      if (!mounted || generation != loadGeneration) return;
      setState(() {
        reportAuthor = person;
        reports = page.items;
        reportCursor = page.nextCursor;
        tab = 1;
        reportError = null;
      });
    } catch (e) {
      if (mounted && generation == loadGeneration) {
        if (_accessLost(e)) {
          await _load();
        } else {
          setState(() => reportError = directiveError(e));
        }
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _line(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: const TextStyle(fontSize: 12, color: AsoudColors.muted)),
        const SizedBox(height: 4),
        SelectableText(value.isEmpty ? '—' : value)
      ]));
  @override
  Widget build(BuildContext context) {
    final d = detail;
    return DirectiveScopeGuard(repository: repo, child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            backgroundColor: AsoudColors.background,
            appBar: const AsoudHeader(
                title: 'جزئیات دستور', subtitle: 'کارتابل من / دستورات'),
            bottomNavigationBar:
                DirectiveBottomBar(company: widget.company, enabled: !busy),
            body: loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        children: [
                          if (error != null)
                            DirectiveError(error!, onRetry: _load),
                          if (d != null) ...[
                            Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: 12,
                                children: [
                                  Text(d.number,
                                      style: const TextStyle(
                                          color: AsoudColors.primary)),
                                  Chip(label: Text(d.status)),
                                  Text('مهلت: ${directiveDate(d.dueDate)}'),
                                ]),
                            const SizedBox(height: 12),
                            AsoudSegmentedControl<int>(
                                value: tab,
                                options: const [
                                  AsoudSegmentedOption(
                                      value: 0, label: 'جزئیات'),
                                  AsoudSegmentedOption(
                                      value: 1, label: 'گزارش‌ها'),
                                  AsoudSegmentedOption(value: 2, label: 'سوابق')
                                ],
                                onChanged: (v) => setState(() => tab = v)),
                            const SizedBox(height: 12),
                            if (tab == 0) ...[
                              DirectiveSection(
                                  title: 'مشخصات دستور',
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        _line('موضوع دستور', d.subject),
                                        _line('شرح دستور', d.body),
                                        if (d.confidential)
                                          const Chip(label: Text('محرمانه')),
                                        if (d.discarded)
                                          const Text('پیش‌نویس کنار گذاشته شده؛ سوابق حفظ شده‌اند.'),
                                        _line('پیشرفت کلی', d.progress == null
                                            ? 'نامشخص؛ گزارش درصد همه مجریان موجود نیست.'
                                            : '${toPersianDigits(d.progress.toString())}٪ (میانگین مجریان فعال)'),
                                        if (d.lastActionAt != null)
                                          _line('آخرین اقدام', formatJalaliDateTime(d.lastActionAt!)),
                                        _line('صادرکننده', d.originalIssuer?.name ?? d.issuer.name),
                                        if (d.originalIssuer != null)
                                          _line('مدیر مسئول فعلی', d.issuer.name),
                                        if (!d.isDraft && !d.issuerAvailable)
                                          const DirectiveError('صادرکننده اکنون صلاحیت اقدام ندارد؛ تصمیم مدیر تا تعیین تکلیف مجاز متوقف است.'),
                                        _line('تاریخ صدور',
                                            directiveDate(d.issueDate)),
                                        _line('مهلت انجام',
                                            directiveDate(d.dueDate)),
                                        Align(
                                            alignment: AlignmentDirectional
                                                .centerStart,
                                            child: Chip(
                                                label: Text(d.priorityLabel),
                                                avatar: Icon(
                                                    Icons.flag_outlined,
                                                    color:
                                                        directivePriorityColor(
                                                            d.priority)),
                                                backgroundColor:
                                                    directivePriorityColor(
                                                            d.priority)
                                                        .withValues(
                                                            alpha: .08))),
                                        if (d.reminderAt != null)
                                          _line(
                                              'یادآوری (به وقت سازمان)',
                                              formatJalaliDateTime(
                                                  d.reminderAt!)),
                                      ])),
                              DirectiveSection(
                                  title: 'پیوست‌های دستور',
                                  color: AsoudColors.warning,
                                  collapsible: true,
                                  child: Column(children: [
                                    if (d.attachments.isEmpty)
                                      const Text('پیوستی ثبت نشده است.'),
                                    for (final f in d.attachments)
                                      DirectiveAttachmentTile(
                                          file: f,
                                          repository: repo,
                                          company: widget.company),
                                  ])),
                              DirectiveSection(
                                  title: d.status == 'لغوشده' ? 'آخرین وضعیت مجریان پیش از لغو' : 'وضعیت مجریان',
                                  color: AsoudColors.cyan,
                                  child: Column(children: [
                                    for (final e in d.executors)
                                      ListTile(
                                          contentPadding: EdgeInsets.zero,
                                          onTap: busy
                                              ? null
                                              : () => _filterReports(e.person),
                                          title: Text(e.person.name),
                                          subtitle: Text(
                                              '${e.isPrimary ? 'مسئول اصلی' : 'مجری'} · ${e.status}${e.overdue ? ' · معوق' : ''}\n'
                                              'پیشرفت: ${e.progress == null ? 'نامشخص' : '${toPersianDigits(e.progress.toString())}٪'}\n'
                                              '${e.readAt == null ? 'مشاهده ثبت نشده' : 'مشاهده: ${formatJalaliDateTime(e.readAt!)}'}'
                                              '${e.startedAt == null ? '' : '\nشروع: ${formatJalaliDateTime(e.startedAt!)}'}'
                                              '${e.lastReportAt == null ? '' : '\nآخرین گزارش: ${formatJalaliDateTime(e.lastReportAt!)}'}'
                                              '${e.reviewNote.isEmpty ? '' : '\nدلیل اصلاح: ${e.reviewNote.length > 160 ? '${e.reviewNote.substring(0, 160)}…' : e.reviewNote}'}'),
                                          trailing: const Icon(
                                              Icons.chevron_left,
                                              color: AsoudColors.cyan)),
                                  ])),
                              DirectiveSection(
                                  title: 'مدیریت دستور',
                                  color: AsoudColors.purple,
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        if (d.can('save_draft'))
                                          FilledButton(
                                              onPressed: () async {
                                                if (!await _activeOffice() || !context.mounted) return;
                                                await Navigator.of(context).push<
                                                        void>(
                                                    MaterialPageRoute(
                                                        builder: (_) =>
                                                            DirectiveCreatePage(
                                                                company:
                                                                    d.company,
                                                                id: d.id,
                                                                repository:
                                                                    repo)));
                                                if (mounted) await _load();
                                              },
                                              child:
                                                  const Text('ادامه پیش‌نویس')),
                                        for (final entry in const {
                                          'mark_read': 'ثبت مشاهده دستور',
                                          'archive': 'بایگانی دستور مختومه',
                                          'discard_draft': 'حذف پیش‌نویس از فهرست فعال',
                                        }.entries)
                                          if (repo is DirectiveLifecycleRepository && d.can(entry.key))
                                            OutlinedButton(
                                                onPressed: busy ? null : () => _action(entry.key),
                                                child: Text(entry.value)),
                                        if (d.can('start'))
                                          OutlinedButton(
                                              onPressed: () => _action('start'),
                                              child: const Text('شروع کار')),
                                        if (d.can('progress'))
                                          OutlinedButton(
                                              onPressed: () =>
                                                  _action('progress'),
                                              child:
                                                  const Text('گزارش پیشرفت')),
                                        if (d.can('report'))
                                          FilledButton(
                                              onPressed: () =>
                                                  _action('report'),
                                              child: const Text(
                                                  'ارسال گزارش نهایی')),
                                        if (d.currentUserId == d.issuer.id)
                                          OutlinedButton(
                                              onPressed: () =>
                                                  setState(() => tab = 1),
                                              child:
                                                  const Text('بررسی گزارش‌ها')),
                                        if (d.can('transfer'))
                                          OutlinedButton(
                                              onPressed: () =>
                                                  _action('transfer'),
                                              child:
                                                  const Text('انتقال مسئولیت')),
                                        if (repo is ApiDirectiveRepository && d.can('extend'))
                                          OutlinedButton(onPressed: busy ? null : () => _action('extend'),
                                            child: const Text('تمدید مهلت')),
                                        if (repo is ApiDirectiveRepository && d.can('cancel'))
                                          OutlinedButton(onPressed: busy ? null : () => _action('cancel'),
                                            child: const Text('لغو دستور')),
                                        if (d.can('close'))
                                          FilledButton(
                                              onPressed: () => _action('close'),
                                              child: const Text(
                                                  'تأیید نهایی و مختومه کردن')),
                                        if (!d.can('close') &&
                                            !d.isDraft &&
                                            d.currentUserId == d.issuer.id)
                                          const Text(
                                              'اختتام پس از تأیید مستقل همه گزارش‌ها و بسته‌شدن اقدامات الزامی ممکن است.',
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  color: AsoudColors.muted)),
                                      ])),
                            ],
                            if (tab == 1) ...[
                              if (reportError != null)
                                DirectiveError(reportError!, onRetry: () => _loadTab(true, loadGeneration)),
                              if (reportAuthor != null)
                                ListTile(
                                    title:
                                        Text('گزارش‌های ${reportAuthor!.name}'),
                                    trailing: TextButton(
                                        onPressed: busy
                                            ? null
                                            : () => _filterReports(null),
                                        child: const Text('همه گزارش‌ها'))),
                              if (reports.isEmpty)
                                const Text('گزارشی ثبت نشده است.'),
                              for (final r in reports)
                                DirectiveSection(
                                    title:
                                        '${r.author.name} · نسخه ${toPersianDigits(r.version)}',
                                    color: AsoudColors.cyan,
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          _line('تاریخ انجام',
                                              directiveDate(r.doneDate)),
                                          _line(
                                              'زمان ثبت',
                                              formatJalaliDateTimeIso(
                                                  r.createdAt)),
                                          _line('شرح اقدامات', r.body),
                                          _line('نوع گزارش', switch (r.reportType) {
                                            'progress' => 'پیشرفت',
                                            'correction' => 'اصلاحی',
                                            _ => 'نهایی',
                                          }),
                                          if (r.percentage != null)
                                            _line('درصد پیشرفت', '${toPersianDigits(r.percentage.toString())}٪'),
                                          if (r.obstacles.isNotEmpty) _line('موانع', r.obstacles),
                                          if (r.nextSteps.isNotEmpty) _line('اقدامات بعدی', r.nextSteps),
                                          _line('وضعیت', r.status),
                                          if (r.reviewer != null)
                                            _line('بررسی‌کننده',
                                                r.reviewer!.name),
                                          if (r.reviewedAt != null)
                                            _line(
                                                'زمان تصمیم',
                                                formatJalaliDateTimeIso(
                                                    r.reviewedAt!)),
                                          if (r.reviewNote.isNotEmpty)
                                            _line(
                                                'نظر صادرکننده', r.reviewNote),
                                          for (final f in r.attachments)
                                            DirectiveAttachmentTile(
                                                file: f,
                                                repository: repo,
                                                company: widget.company),
                                          if (r.allowedActions
                                              .contains('approve'))
                                            FilledButton(
                                                onPressed: () => _action(
                                                    'approve',
                                                    report: r),
                                                child:
                                                    const Text('تأیید گزارش')),
                                          if (r.allowedActions
                                              .contains('request_changes'))
                                            OutlinedButton(
                                                onPressed: () => _action(
                                                    'return',
                                                    report: r),
                                                child: const Text(
                                                    'درخواست اصلاح')),
                                        ])),
                              if (reportCursor != null)
                                TextButton(
                                    onPressed: busy ? null : () => _more(true),
                                    child: const Text('گزارش‌های بیشتر')),
                            ],
                            if (tab == 2) ...[
                              if (historyError != null)
                                DirectiveError(historyError!, onRetry: () => _loadTab(false, loadGeneration)),
                              if (history.isEmpty)
                                const Text('رویدادی در دسترس نیست.'),
                              for (final h in history)
                                DirectiveSection(
                                    title: h.action,
                                    color: AsoudColors.purple,
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Text(h.actor),
                                          Text(
                                              formatJalaliDateTimeIso(
                                                  h.createdAt),
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: AsoudColors.muted)),
                                          if (h.description.isNotEmpty)
                                            Text(h.description),
                                          if (h.reference.isNotEmpty)
                                            Text(h.reference),
                                        ])),
                              if (historyCursor != null)
                                TextButton(
                                    onPressed: busy ? null : () => _more(false),
                                    child: const Text('سوابق بیشتر')),
                            ],
                          ],
                        ])))));
  }
}

class _DirectiveActionPage extends StatefulWidget {
  const _DirectiveActionPage(
      {required this.detail,
      required this.company,
      required this.repository,
      required this.action,
      this.report});
  final DirectiveDetail detail;
  final String company, action;
  final DirectiveRepository repository;
  final DirectiveReport? report;
  @override
  State<_DirectiveActionPage> createState() => _DirectiveActionPageState();
}

class _DirectiveActionPageState extends State<_DirectiveActionPage> {
  final text = TextEditingController();
  final percentage = TextEditingController();
  final obstacles = TextEditingController();
  final nextSteps = TextEditingController();
  DateTime? date;
  DirectivePerson? target;
  String? source, error;
  List<DirectiveAttachment> attachments = [];
  bool busy = false, uploading = false;
  bool completed = false;
  bool get dirty => !completed && (text.text.isNotEmpty || percentage.text.isNotEmpty ||
      obstacles.text.isNotEmpty || nextSteps.text.isNotEmpty || date != null ||
      target != null || source != null || attachments.isNotEmpty || pending != null);
  Future<void> Function()? pending;
  @override
  void initState() {
    super.initState();
    if (['report', 'progress'].contains(widget.action)) {
      attachments = List.of(widget.detail.stagedAttachments);
    }
  }

  @override
  void dispose() {
    text.dispose();
    percentage.dispose();
    obstacles.dispose();
    nextSteps.dispose();
    super.dispose();
  }

  String get title => switch (widget.action) {
        'report' => 'ارسال گزارش نهایی',
        'progress' => 'ارسال گزارش پیشرفت',
        'start' => 'شروع کار',
        'approve' => 'تأیید گزارش',
        'return' => 'درخواست اصلاح',
        'transfer' => 'انتقال مسئولیت',
        'mark_read' => 'ثبت مشاهده دستور',
        'archive' => 'بایگانی دستور',
        'discard_draft' => 'کنارگذاری پیش‌نویس',
        'cancel' => 'لغو دستور',
        'extend' => 'تمدید مهلت',
        _ => 'مختومه کردن دستور'
      };
  Future<void> _submit() async {
    if (busy || uploading) return;
    if (pending == null) {
      final action = widget.action;
      final reason = text.text.trim();
      final percentText = toLatinDigits(percentage.text.trim());
      final percent = percentText.isEmpty ? null : int.tryParse(percentText);
      if (['report', 'progress'].contains(action) && percentText.isNotEmpty &&
          (percent == null || percent < 0 || percent > 100)) {
        setState(() => error = 'درصد پیشرفت باید عدد صحیح بین صفر و صد باشد.');
        return;
      }
      final chosenObstacles = obstacles.text.trim();
      final chosenNextSteps = nextSteps.text.trim();
      final d = widget.detail;
      if ((['report', 'progress', 'return', 'transfer', 'cancel', 'extend'].contains(action) &&
              reason.isEmpty) ||
          (['report', 'progress', 'extend'].contains(action) && date == null) ||
          (action == 'transfer' &&
              (target == null ||
                  (d.currentUserId == d.issuer.id && source == null)))) {
        setState(() => error = 'اطلاعات الزامی را کامل کنید.');
        return;
      }
      final key = directiveRequestKey();
      final repo = widget.repository;
      final company = widget.company;
      final chosenDate = date,
          chosenTarget = target,
          chosenSource = source,
          files = List<DirectiveAttachment>.of(attachments);
      pending = () => switch (action) {
            'start' => repo.start(company, d.id, requestKey: key),
            'cancel' || 'extend' => (repo as ApiDirectiveRepository).manage(
                company, d.id, action, reason, dueDate: chosenDate, requestKey: key),
            'mark_read' || 'archive' || 'discard_draft' =>
              (repo as DirectiveLifecycleRepository).lifecycle(
                  company, d.id, action, requestKey: key),
            'report' || 'progress' => repo.report(company, d.id,
                progress: action == 'progress',
                percentage: percent,
                obstacles: chosenObstacles,
                nextSteps: chosenNextSteps,
                doneDate: chosenDate!,
                body: reason,
                attachments: files,
                requestKey: key),
            'approve' || 'return' => repo.review(
                company, d.id, widget.report!.id,
                approve: action == 'approve', reason: reason, requestKey: key),
            'transfer' => repo.transfer(company, d.id,
                recipientId: chosenTarget!.id,
                executorId: chosenSource,
                reason: reason,
                requestKey: key),
            _ => repo.close(company, d.id, requestKey: key),
          };
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await pending!();
      completed = true;
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = directiveError(e);
          if (e is ApiException &&
              [
                ApiFailureKind.validation,
                ApiFailureKind.forbidden,
                ApiFailureKind.conflict
              ].contains(e.kind)) {
            pending = null;
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = busy || pending != null;
    final d = widget.detail;
    return DirectiveScopeGuard(repository: widget.repository, isDirty: () => dirty, child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            backgroundColor: AsoudColors.background,
            appBar: AsoudHeader(title: title),
            bottomNavigationBar: DirectiveBottomBar(
                beforeLeave: () => confirmDirectiveExit(context, dirty),
                company: widget.company, enabled: !busy && !uploading),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              if (error != null) DirectiveError(error!),
              if (pending != null && !busy)
                const Text('نتیجه ارسال هنوز قطعی نیست؛ تلاش دوباره همان درخواست را پیگیری می‌کند.'),
              DirectiveSection(
                  title: d.subject,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (['report', 'progress'].contains(widget.action))
                          DirectiveDateField(
                              label: 'تاریخ انجام *',
                              value: date,
                              firstDate: d.issueDate ?? d.today,
                              lastDate: d.today,
                              onChanged: locked
                                  ? null
                                  : (v) => setState(() => date = v)),
                        if (widget.action == 'extend')
                          DirectiveDateField(label: 'مهلت جدید *', value: date,
                            firstDate: d.dueDate != null && !d.dueDate!.isBefore(d.today)
                                ? d.dueDate!.add(const Duration(days: 1)) : d.today,
                            lastDate: DateTime(d.today.year + 10, 12, 31),
                            onChanged: locked ? null : (v) => setState(() => date = v)),
                        if (widget.action == 'cancel')
                          const Text('با لغو دستور همه وظایف باز متوقف می‌شوند. گزارش‌ها و سوابق حفظ می‌شوند و لغو قابل بازگشت نیست.'),
                        if (widget.action == 'transfer') ...[
                          if (d.currentUserId == d.issuer.id)
                            DropdownButtonFormField<String>(
                                initialValue: source,
                                isExpanded: true,
                                decoration: InputDecoration(
                                    label: directiveFieldLabel(
                                        'انتقال مسئولیت از *')),
                                items: d.executors
                                    .where((e) => [
                                          'در انتظار انجام',
                                          'در حال انجام',
                                          'نیازمند اصلاح'
                                        ].contains(e.status))
                                    .map((e) => DropdownMenuItem(
                                        value: e.person.id,
                                        child: Text(e.person.name)))
                                    .toList(),
                                onChanged: locked
                                    ? null
                                    : (v) => setState(() => source = v)),
                          OutlinedButton(
                              onPressed: locked
                                  ? null
                                  : () async {
                                      final repository = widget.repository;
                                      final p = repository is DirectivePeopleRepository
                                          ? (await pickPagedDirectivePeople(context,
                                              repository as DirectivePeopleRepository, widget.company,
                                              directive: d.id))?.firstOrNull
                                          : await pickDirectivePerson(context, d.transferChoices);
                                      if (p != null && mounted) {
                                        setState(() => target = p);
                                      }
                                    },
                              child:
                                  Text(target?.name ?? 'انتخاب گیرنده جدید *')),
                          const Text(
                              'مسئولیت از مجری قبلی به گیرنده جدید منتقل می‌شود؛ سابقه حذف نمی‌شود.'),
                        ],
                        if (!['close', 'start', 'mark_read', 'archive', 'discard_draft'].contains(widget.action))
                          TextField(
                              controller: text,
                              readOnly: locked,
                              minLines: 4,
                              maxLines: 8,
                              decoration: InputDecoration(
                                  label: directiveFieldLabel([
                                'report',
                                'progress'
                              ].contains(widget.action)
                                      ? 'شرح اقدامات انجام‌شده *'
                                      : widget.action == 'approve'
                                          ? 'توضیح (اختیاری)'
                                          : 'دلیل *'))),
                        if (['report', 'progress'].contains(widget.action)) ...[
                          TextField(
                              controller: percentage,
                              readOnly: locked,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'درصد پیشرفت (۰ تا ۱۰۰، اختیاری)')),
                          TextField(
                              controller: obstacles, readOnly: locked,
                              minLines: 2, maxLines: 4, maxLength: 4000,
                              decoration: const InputDecoration(labelText: 'موانع انجام')),
                          TextField(
                              controller: nextSteps, readOnly: locked,
                              minLines: 2, maxLines: 4, maxLength: 4000,
                              decoration: const InputDecoration(labelText: 'اقدامات بعدی')),
                          const Text('درصد صد به معنی تأیید نهایی مدیر نیست.'),
                        ],
                        if (widget.action == 'mark_read')
                          const Text('فقط مشاهده دستور ثبت می‌شود؛ شروع کار و خواندن اعلان جدا هستند.'),
                        if (widget.action == 'archive')
                          const Text('دستور مختومه بایگانی می‌شود؛ سوابق و پیوست‌ها حفظ می‌شوند.'),
                        if (widget.action == 'discard_draft')
                          const Text('پیش‌نویس از فهرست فعال کنار می‌رود و قابل ادامه نیست. سوابق و فایل‌ها برای حسابرسی حفظ می‌شوند. ادامه می‌دهید؟'),
                        if (widget.action == 'start')
                          const Text(
                              'شروع کار ثبت می‌شود؛ گزارش نهایی همچنان برای تأیید مدیر لازم است.'),
                        if (widget.action == 'progress')
                          const Text(
                              'این گزارش برای اطلاع مدیر است و به معنی پایان کار یا درخواست تأیید نهایی نیست.'),
                        if (widget.action == 'close')
                          const Text(
                              'آیا تأیید نهایی و اختتام دستور را ثبت می‌کنید؟ این اقدام آن را خودکار بایگانی نمی‌کند.'),
                      ])),
              if (['report', 'progress'].contains(widget.action))
                DirectiveSection(
                    title: 'پیوست گزارش',
                    color: AsoudColors.warning,
                    collapsible: true,
                    child: DirectiveAttachmentPicker(
                        repository: widget.repository,
                        company: widget.company,
                        directiveId: d.id,
                        policy: d.filePolicy,
                        attachments: attachments,
                        enabled: !locked,
                        onChanged: (v) => setState(() => attachments = v),
                        canUpload: d.can('upload'), canDiscard: d.can('discard_attachment'),
                        onBusyChanged: (v) => setState(() => uploading = v))),
              if (busy) const LinearProgressIndicator(),
              FilledButton(
                  onPressed: busy || uploading ? null : _submit,
                  child: Text(pending != null ? 'تلاش دوباره' : title)),
            ]))));
  }
}
