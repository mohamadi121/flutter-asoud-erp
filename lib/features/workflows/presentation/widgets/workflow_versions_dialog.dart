import 'package:flutter/material.dart';

import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/persian_format.dart';
import '../../data/workflow_versions_repository.dart';
import '../../domain/entities/workflow_definition.dart';

class WorkflowVersionsDialog extends StatefulWidget {
  const WorkflowVersionsDialog({required this.workflow, required this.repository,
    required this.sourceModified, super.key});

  final WorkflowDefinition workflow;
  final WorkflowVersionsRepository repository;
  final Future<String?> Function() sourceModified;

  @override
  State<WorkflowVersionsDialog> createState() => _WorkflowVersionsDialogState();
}

class _WorkflowVersionsDialogState extends State<WorkflowVersionsDialog> {
  List<WorkflowVersion> _versions = [];
  bool _busy = false, _canManage = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run(_read);
  }

  Future<void> _read() async {
    final page = await widget.repository.list(widget.workflow.id);
    if (!mounted) return;
    setState(() {
      _versions = page.items;
      _canManage = page.canManage;
    });
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await task();
    } catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publish(WorkflowVersion version) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('انتشار نسخه'),
        content: const Text('اجراهای جدید از این نسخه استفاده می‌کنند. اجراهای جاری با نسخهٔ خود ادامه می‌یابند.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('انتشار')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      await widget.repository.publish(version);
      if (mounted) await _read();
    });
  }

  Future<void> _create() => _run(() async {
    final modified = await widget.sourceModified();
    if (!mounted) return;
    if (modified == null || modified.isEmpty) {
      throw StateError('زمان آخرین ویرایش فرایند از سرور دریافت نشد.');
    }
    final next = await widget.repository.createDraft(widget.workflow.id, modified,
        company: widget.workflow.company);
    if (mounted) Navigator.pop(context, next.id);
  });

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('مدیریت نسخه‌های گردش کار'),
      content: SizedBox(
        width: 440,
        child: ListView(shrinkWrap: true, children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            ListTile(title: Text(_error!), trailing: IconButton(
              tooltip: 'دریافت دوباره', onPressed: _busy ? null : () => _run(_read),
              icon: const Icon(Icons.refresh),
            )),
          for (final version in _versions)
            ListTile(
              title: Text(version.draft ? 'پیش‌نویس' :
                'نسخهٔ منتشرشدهٔ ${toPersianDigits(version.publishedVersion)}'),
              subtitle: Text(version.title),
              onTap: _busy ? null : () => Navigator.pop(context, version.id),
              trailing: _canManage && version.canPublish
                ? TextButton(onPressed: _busy ? null : () => _publish(version),
                    child: const Text('انتشار'))
                : null,
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('بستن')),
        if (_canManage && !_versions.any((version) => version.canPublish))
          FilledButton(onPressed: _busy ? null : _create,
            child: const Text('پیش‌نویس نسخهٔ جدید')),
      ],
    ),
  );
}
