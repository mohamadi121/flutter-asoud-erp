import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/frappe_client.dart';
import '../../../office_setup/presentation/cubit/offices_cubit.dart';

/// Hide retained party state immediately when its authenticated scope ends.
/// The hidden subtree stays alive so unsent form input is not overwritten.
class PartyScopeGuard extends StatefulWidget {
  const PartyScopeGuard({required this.child, super.key});
  final Widget child;

  @override
  State<PartyScopeGuard> createState() => _PartyScopeGuardState();
}

class _PartyScopeGuardState extends State<PartyScopeGuard> {
  StreamSubscription<bool>? auth;
  StreamSubscription<OfficesState>? office;
  FrappeClient? client;
  ({int session, int office})? scope;
  bool invalid = false;

  @override
  void initState() {
    super.initState();
    final api = context.read<FrappeApiClient?>();
    if (api is FrappeClient && api.isAuthenticated) {
      client = api;
      scope = api.queueContext;
      auth = api.authenticationChanges.listen((_) => _check());
      office = context.read<OfficesCubit?>()?.stream.listen((_) => _check());
    }
  }

  void _check() {
    if (!mounted || invalid || client == null) return;
    if (!client!.isAuthenticated || client!.queueContext != scope) {
      setState(() => invalid = true);
    }
  }

  @override
  void dispose() {
    auth?.cancel();
    office?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        Offstage(offstage: invalid, child: widget.child),
        if (invalid)
          const Scaffold(
              body: SafeArea(
                  child: Center(
                      child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
                'دفتر یا حساب تغییر کرده است. پرونده را از دفتر فعال دوباره باز کنید.'),
          )))),
      ]);
}
