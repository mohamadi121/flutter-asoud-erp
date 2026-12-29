import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/network/frappe_client.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../data/directive_repository.dart';

Future<bool> confirmDirectiveExit(BuildContext context, bool dirty) async {
  if (!dirty) return true;
  return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
                title: const Text('تغییرات ذخیره نشده'),
                content: const Text(
                    'اطلاعات این فرم هنوز روی سرور ثبت نشده است. خارج می‌شوید؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('ادامه ویرایش')),
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('خروج')),
                ],
              )) ??
      false;
}

/// Discards the mounted form when its authenticated office changes. Reopening
/// creates a new repository and obtains fresh server permissions.
class DirectiveScopeGuard extends StatefulWidget {
  const DirectiveScopeGuard(
      {required this.repository, required this.child, this.isDirty, super.key});
  final DirectiveRepository repository;
  final Widget child;
  final bool Function()? isDirty;

  @override
  State<DirectiveScopeGuard> createState() => _DirectiveScopeGuardState();
}

class _DirectiveScopeGuardState extends State<DirectiveScopeGuard> {
  StreamSubscription<void>? subscription;
  bool invalid = false;
  bool leaving = false, confirming = false;

  @override
  void initState() {
    super.initState();
    final repository = widget.repository;
    if (repository is ApiDirectiveRepository &&
        repository.client is FrappeClient) {
      subscription =
          (repository.client as FrappeClient).accessChanges.listen((_) {
        if (mounted) setState(() => invalid = true);
      });
    }
  }

  @override
  void didUpdateWidget(DirectiveScopeGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      subscription?.cancel();
      invalid = false;
      final repository = widget.repository;
      if (repository is ApiDirectiveRepository && repository.client is FrappeClient) {
        subscription = (repository.client as FrappeClient).accessChanges.listen((_) {
          if (mounted) setState(() => invalid = true);
        });
      }
    }
  }

  @override
  void dispose() {
    subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => invalid
      ? const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
              appBar: AsoudHeader(title: 'دسترسی تغییر کرده است'),
              body: Center(
                  child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                          'دفتر یا نشست تغییر کرده است. به کارتابل برگردید و دستور را دوباره باز کنید.')))))
      : PopScope(
          canPop: leaving || widget.isDirty == null,
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop || confirming) return;
            confirming = true;
            final leave = await confirmDirectiveExit(
                context, widget.isDirty?.call() ?? false);
            confirming = false;
            if (!mounted || !leave) return;
            setState(() => leaving = true);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) Navigator.of(context).pop(result);
            });
          },
          child: widget.child);
}
