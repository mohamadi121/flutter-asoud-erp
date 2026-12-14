import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/network/frappe_client.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../hr/data/personnel_file_repository.dart';
import '../../../hr/data/personnel_repository.dart';
import '../../../hr/domain/personnel_file.dart';
import '../../../hr/presentation/pages/personnel_page.dart';

class MyInfoPage extends StatefulWidget {
  const MyInfoPage(
      {required this.repository,
      this.showDocuments = false,
      super.key});
  final PersonnelFileRepository repository;
  final bool showDocuments;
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
                readOnly: true,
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
