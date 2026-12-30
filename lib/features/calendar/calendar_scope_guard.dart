import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/network/frappe_client.dart';
import 'calendar_repository.dart';

/// Dispose protected content as soon as the server/account/office scope changes.
/// Authorization itself remains in the existing repository and server catalog.
class CalendarScopeGuard extends StatefulWidget {
  const CalendarScopeGuard({required this.repository, required this.child, super.key});
  final CalendarRepository repository;
  final Widget child;
  @override
  State<CalendarScopeGuard> createState() => _CalendarScopeGuardState();
}

class _CalendarScopeGuardState extends State<CalendarScopeGuard> {
  StreamSubscription<bool>? subscription;
  bool invalid = false;
  void bind() {
    final client = widget.repository.client;
    subscription = (client is FrappeClient ? client.accessChanges : client?.authenticationChanges)?.listen((_) {
      if (mounted) setState(() => invalid = true);
    });
  }
  @override
  void initState() { super.initState(); bind(); }
  @override
  void didUpdateWidget(CalendarScopeGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) { subscription?.cancel(); invalid = false; bind(); }
  }
  @override
  void dispose() { subscription?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) => invalid
      ? const Center(child: Padding(padding: EdgeInsets.all(24),
          child: Text('نشست، دفتر یا مجوزها تغییر کرده‌اند؛ تقویم را دوباره باز کنید.', textDirection: TextDirection.rtl)))
      : widget.child;
}
