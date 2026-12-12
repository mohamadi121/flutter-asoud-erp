import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../hr/data/personnel_file_repository.dart';
import '../../../hr/data/personnel_repository.dart';
import '../../../hr/domain/personnel_file.dart';
import '../../../hr/presentation/pages/personnel_page.dart';
import '../../../workflows/data/generic_request_repository.dart';
import '../../../workflows/presentation/pages/generic_request_page.dart';

class MyInfoPage extends StatefulWidget {
  const MyInfoPage(
      {required this.repository,
      this.showDocuments = false,
      this.requests,
      super.key});
  final PersonnelFileRepository repository;
  final bool showDocuments;
  final GenericRequestRepository? requests;
  @override
  State<MyInfoPage> createState() => _MyInfoPageState();
}

class _MyInfoPageState extends State<MyInfoPage> {
  late Future<PersonnelFile> future = widget.repository.myFile();
  PersonnelRepository? _ownedPeople;

  PersonnelRepository _people() =>
      context.read<PersonnelRepository?>() ??
      (_ownedPeople ??= PersonnelRepository(
          context.read<FrappeApiClient?>() ?? widget.repository.client));

  @override
  void dispose() {
    _ownedPeople?.dispose();
    super.dispose();
  }

  void _reload() => setState(() {
        future = widget.repository.myFile();
      });

  Future<void> _edit(PersonnelFile file) async {
    final proceed = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('درخواست ویرایش اطلاعات',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 18)),
                      const SizedBox(height: 12),
                      const Text(
                          'تغییر اطلاعات هویتی و تماس به صورت درخواست برای بررسی به واحد منابع انسانی ارسال می‌شود.'),
                      const SizedBox(height: 12),
                      FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('بررسی امکان ثبت درخواست')),
                    ]))));
    if (proceed != true || !mounted) return;
    GenericRequestRepository? repository;
    try {
      repository = widget.requests ??
          GenericRequestRepository(
              context.read<FrappeApiClient>(), file.header.company);
      final options = await repository.options();
      final suitable = options.where((option) {
        final title =
            '${option['workflow_title'] ?? option['title'] ?? option['name'] ?? ''}';
        return RegExp('اصلاح|ویرایش|تغییر|بروزرسانی|به‌روزرسانی')
                .hasMatch(title) &&
            RegExp('اطلاعات فردی|اطلاعات پرسنلی|اطلاعات هویتی|اطلاعات تماس|مشخصات فردی')
                .hasMatch(title);
      }).firstOrNull;
      if (!mounted) return;
      if (suitable != null) {
        await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => GenericRequestPage(
                repository: repository!, definition: suitable)));
      } else {
        _editUnavailable();
      }
    } catch (_) {
      if (mounted) _editUnavailable();
    } finally {
      if (widget.requests == null) repository?.dispose();
    }
  }

  void _editUnavailable() =>
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('برای ویرایش اطلاعات با واحد منابع انسانی هماهنگ کنید')));

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: FutureBuilder<PersonnelFile>(
          future: future,
          builder: (context, snapshot) {
            final file = snapshot.data;
            if (!snapshot.hasError && file != null) {
              return PersonnelDetailPage(
                key: ValueKey(file.profileId),
                id: file.profileId,
                repository: _people(),
                fileRepository: widget.repository,
                selfFile: file,
                showDocuments: widget.showDocuments,
                onRefreshSelf: _reload,
                onEditSelf: file.adminIdentity ? null : () => _edit(file),
              );
            }
            return Scaffold(
              appBar: AppBar(title: const Text('پرونده پرسنلی')),
              body: snapshot.hasError
                  ? Center(child: TextButton(
                      onPressed: _reload,
                      child: Text('${failureDetail(snapshot.error!)}؛ تلاش دوباره')))
                  : const Center(child: CircularProgressIndicator()),
            );
          }));
}
