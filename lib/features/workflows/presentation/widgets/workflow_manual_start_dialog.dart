import 'package:flutter/material.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/utils/failure_message.dart';
import '../../data/repositories/workflow_start_execution_repository.dart';

/// The initiator enters a reason now; no designer-supplied fixed reason is used.
class WorkflowManualStartDialog extends StatefulWidget {
  const WorkflowManualStartDialog(
      {required this.definition,
      required this.client,
      this.referenceDoctype,
      this.referenceName,
      this.restarting = false,
      this.initialSubject = '',
      this.company,
      super.key});
  final String definition;
  final FrappeApiClient client;
  final String? referenceDoctype, referenceName, company;
  final bool restarting;
  final String initialSubject;
  @override
  State<WorkflowManualStartDialog> createState() =>
      _WorkflowManualStartDialogState();
}

class _WorkflowManualStartDialogState extends State<WorkflowManualStartDialog> {
  late final _repository = WorkflowStartExecutionRepository(widget.client);
  late final subject = TextEditingController(text: widget.initialSubject);
  final reason = TextEditingController();
  bool busy = false, unknown = false, retryAllowed = false;
  String? error;
  @override
  void dispose() {
    subject.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<void> start({bool checkOnly = false}) async {
    if (busy) return;
    if (!checkOnly && (subject.text.trim().length < 3 || reason.text.trim().isEmpty)) {
      setState(() => error = 'عنوان حداقل سه نویسه و علت شروع را وارد کنید.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final instance = checkOnly
          ? await _repository.checkReceipt(widget.definition, company: widget.company)
          : await _repository
          .start(
              definition: widget.definition,
              subject: subject.text.trim(),
              reason: reason.text.trim(),
              company: widget.company,
              referenceDoctype: widget.referenceDoctype,
              referenceName: widget.referenceName,
              restart: widget.restarting);
      if (mounted) {
        if (instance != null) {
          Navigator.pop(context, instance);
        } else {
          setState(() {
            retryAllowed = true;
            error = 'نتیجهٔ شروع هنوز مشخص نیست؛ می‌توانید همین درخواست را دوباره ثبت کنید.';
          });
        }
      }
    } catch (failure) {
      if (mounted) {
        setState(() {
          unknown = failure is! ApiException ||
              const {
                ApiFailureKind.timeout,
                ApiFailureKind.network,
                ApiFailureKind.protocol,
                ApiFailureKind.server,
                ApiFailureKind.cancelled,
                ApiFailureKind.responseTooLarge
              }.contains(failure.kind);
          error = unknown
              ? 'نتیجهٔ شروع هنوز مشخص نیست؛ با بررسی دوباره، نتیجهٔ همین درخواست بازیابی می‌شود.'
              : failureDetail(failure);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
          canPop: !busy,
          child: AlertDialog(
              title: Text(widget.restarting
                  ? 'شروع مجدد گردش کار'
                  : 'شروع دستی گردش کار'),
              content: SizedBox(
                  width: 360,
                  child: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        controller: subject,
                        enabled: !busy && !unknown,
                        readOnly: widget.restarting,
                        maxLength: 140,
                        hintLocales: const [Locale('fa')],
                        decoration: const InputDecoration(
                            labelText: 'عنوان اجرای گردش کار *')),
                    const SizedBox(height: 16),
                    TextField(
                        controller: reason,
                        enabled: !busy && !unknown,
                        minLines: 2,
                        maxLines: 5,
                        maxLength: 1000,
                        hintLocales: const [Locale('fa')],
                        decoration: const InputDecoration(
                            labelText: 'علت شروع گردش کار *',
                            hintText: 'علت شروع دستی را وارد کنید…')),
                    if (error != null)
                      Text(error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                  ]))),
              actions: [
                TextButton(
                    onPressed: busy ? null : () => Navigator.pop(context),
                    child: const Text('انصراف')),
                if (unknown && retryAllowed)
                  TextButton(
                    onPressed: busy ? null : () => start(),
                    child: const Text('تلاش دوباره با همین شناسه'),
                  ),
                FilledButton(
                    onPressed: busy ? null : () => start(checkOnly: unknown),
                    child: Text(busy
                        ? 'در حال شروع…'
                        : unknown ? 'بررسی نتیجهٔ شروع' : widget.restarting
                            ? 'شروع مجدد با ثبت علت'
                            : 'شروع گردش کار'))
              ])));
}
