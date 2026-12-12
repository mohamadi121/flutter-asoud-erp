import 'package:flutter/material.dart';

import '../../../core/offline/offline_failure.dart';
import '../../../core/theme/asoud_colors.dart';
import '../../../core/utils/jalali_date.dart';
import '../../../core/widgets/asoud_ui.dart';

typedef ReviewLine = ({String label, String value});

Future<T?> showRequestReview<T extends Object>(
  BuildContext context, {
  required String title,
  required List<ReviewLine> rows,
  required Future<T> Function() send,
  List<ReviewLine> notes = const [],
  List<String> attachments = const [],
}) => showDialog<T>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _RequestReviewDialog<T>(title, rows, notes, attachments, send),
);

class _RequestReviewDialog<T extends Object> extends StatefulWidget {
  const _RequestReviewDialog(this.title, this.rows, this.notes, this.attachments, this.send);
  final String title;
  final List<ReviewLine> rows, notes;
  final List<String> attachments;
  final Future<T> Function() send;

  @override
  State<_RequestReviewDialog<T>> createState() => _RequestReviewDialogState<T>();
}

class _RequestReviewDialogState<T extends Object> extends State<_RequestReviewDialog<T>> {
  bool sending = false;
  String? error;

  Future<void> _send() async {
    if (sending) return;
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final result = await widget.send();
      if (mounted) Navigator.of(context).pop(result);
    } catch (failure) {
      if (mounted) {
        setState(() {
          sending = false;
          error = failure is StateError
              ? (RegExp(r'[\u0600-\u06FF]').hasMatch(failure.message)
                  ? failure.message : 'ارسال درخواست انجام نشد؛ اطلاعات فرم محفوظ است.')
              : offlineFailureMessage(failure);
        });
      }
    }
  }

  Widget _line(ReviewLine row) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(flex: 4, child: Text(row.label, style: const TextStyle(color: AsoudColors.muted))),
      const SizedBox(width: 8),
      Expanded(flex: 6, child: Text(row.value, textAlign: TextAlign.end,
          style: const TextStyle(color: AsoudColors.text))),
    ]),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !sending,
    child: Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        backgroundColor: AsoudColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: AsoudColors.border)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 480,
              maxHeight: MediaQuery.sizeOf(context).height * .84),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                const AsoudIconBox(icon: Icons.assignment_turned_in_outlined,
                    color: AsoudColors.primary, size: 36),
                const SizedBox(width: 8),
                Expanded(child: Text(widget.title, style: const TextStyle(
                    color: AsoudColors.text, fontSize: 16, fontWeight: FontWeight.w800))),
                IconButton(tooltip: 'بستن بازبینی', onPressed: sending ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 19)),
              ]),
              const Divider(color: AsoudColors.border),
              Flexible(child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                for (final row in widget.rows) _line(row),
                _line((label: 'پیوست‌ها', value: widget.attachments.isEmpty
                    ? 'بدون پیوست' : '${toPersianDigits(widget.attachments.length)} فایل')),
                for (final name in widget.attachments)
                  Text(name, style: const TextStyle(color: AsoudColors.text)),
                if (widget.notes.isNotEmpty) const Divider(color: AsoudColors.border),
                for (final note in widget.notes) ...[
                  Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(note.label)),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: AsoudColors.background,
                        borderRadius: BorderRadius.circular(10)),
                    child: Text(note.value, textAlign: TextAlign.start),
                  ),
                ],
              ])),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error!, maxLines: 5, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AsoudColors.danger)),
                ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: FilledButton(onPressed: sending ? null : _send,
                    child: sending ? const SizedBox.square(dimension: 19,
                        child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('ارسال درخواست', textAlign: TextAlign.center))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton(onPressed: sending ? null : () => Navigator.pop(context),
                    child: const Text('بازگشت به فرم', textAlign: TextAlign.center))),
              ]),
            ]),
          ),
        ),
      ),
    ),
  );
}
