import 'hr_models.dart';

abstract interface class HrRepository {
  Future<HrDashboard> dashboard(String company);
  Future<HrEmployee> myProfile();
  Future<List<HrEmployee>> team({String query = ''});
  Future<List<Map<String, dynamic>>> organization(String company);
  Future<List<WorkReport>> reports();
  Future<WorkReport> saveReport(WorkReport report);
  Future<List<HrCommunication>> communications({String box = 'inbox'});
  Future<HrCommunication> sendCommunication(HrCommunication communication);
  Future<List<Map<String, dynamic>>> notifications();
}


/// Production work-report methods keep office and paging explicit without
/// changing the existing preview/fake repository contract.
class WorkReportBatch {
  const WorkReportBatch(this.items, {required this.hasMore, this.cached = false});
  final List<WorkReport> items;
  final bool hasMore, cached;
}

abstract interface class ScopedWorkReportRepository implements HrRepository {
  Future<WorkReportBatch> reportsForOffice(String company, {required int start, required int length});
  Future<WorkReport> saveReportForOffice(String company, WorkReport report);
}
