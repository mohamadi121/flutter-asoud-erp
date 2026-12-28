import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/utils/failure_message.dart';

Future<void> showAnnouncementDetail(BuildContext context, FrappeApiClient client, String name) =>
    showDialog<void>(context: context, builder: (_) => _Detail(client: client, name: name));

class _Detail extends StatefulWidget {
  const _Detail({required this.client, required this.name});
  final FrappeApiClient client;
  final String name;
  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  late Future<Map<String, dynamic>> _future;
  StreamSubscription<bool>? _session;
  String? _sessionError;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _session = widget.client.authenticationChanges.listen((authenticated) {
      if (!mounted) return;
      ++_generation;
      setState(() {
        _sessionError = authenticated ? null : 'نشست تغییر کرده است؛ دوباره وارد شوید.';
        if (authenticated) _future = _load();
      });
    });
  }

  Future<Map<String, dynamic>> _load() async {
    final generation = ++_generation;
    final data = await widget.client.callAsoudMethod(
      'asoud_erp.api.v1.personnel_file.get_announcement', data: {'name': widget.name});
    if (!mounted || generation != _generation) {
      throw const ApiException(kind: ApiFailureKind.unauthenticated, message: 'نشست تغییر کرده است.');
    }
    if (data is! Map) throw const ApiException.protocol();
    await widget.client.callAsoudMethod(
      'asoud_erp.api.v1.personnel_file.mark_announcement_read', data: {'name': widget.name});
    if (!mounted || generation != _generation) {
      throw const ApiException(kind: ApiFailureKind.unauthenticated, message: 'نشست تغییر کرده است.');
    }
    return Map<String, dynamic>.from(data);
  }

  @override
  void dispose() {
    ++_generation;
    _session?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _future,
    builder: (context, snapshot) {
      final error = _sessionError ?? (snapshot.hasError ? failureMessage(snapshot.error!) : null);
      return AlertDialog(
        title: Text(error == null && snapshot.connectionState == ConnectionState.done ? '${snapshot.data?['title'] ?? 'اطلاعیه'}' : 'اطلاعیه'),
        content: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 400, maxWidth: 500),
          child: error != null ? Text(error) : snapshot.connectionState != ConnectionState.done
            ? const SizedBox(height: 60, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(child: SelectableText('${snapshot.data?['content'] ?? ''}'))),
        actions: [
          if (error != null && _sessionError == null) TextButton(
            onPressed: () => setState(() { _future = _load(); }), child: const Text('تلاش دوباره')),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('بستن')),
        ],
      );
    },
  );
}
