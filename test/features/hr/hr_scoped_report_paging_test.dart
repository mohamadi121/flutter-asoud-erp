import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/features/hr/domain/hr_models.dart';
import 'package:asoud_erp/features/hr/domain/hr_repository.dart';
import 'package:asoud_erp/features/hr/presentation/cubit/hr_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

class _ReportRepository implements ScopedWorkReportRepository {
  final calls = <(String, int, int)>[];
  final savedOffices = <String>[];
  ApiException? failure;
  final items = List.generate(35, (i) =>
      WorkReport(id: 'report-$i', date: DateTime(2025, 1, 1)));

  @override
  Future<WorkReportBatch> reportsForOffice(String company,
      {required int start, required int length}) async {
    calls.add((company, start, length));
    final error = failure;
    if (error != null) throw error;
    return WorkReportBatch(items.skip(start).take(length).toList(),
      hasMore: items.length > start + length);
  }

  @override
  Future<WorkReport> saveReportForOffice(String company, WorkReport report) async {
    savedOffices.add(company);
    return report;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('selected office is explicit and reports after 30 remain accessible', () async {
    final repository = _ReportRepository();
    final cubit = HrCubit(repository, 'Office A');
    addTearDown(cubit.close);

    await cubit.loadReports();
    expect(cubit.state.reports.length, 30);
    expect(cubit.state.reportsHasMore, isTrue);
    await cubit.loadMoreReports();
    expect(cubit.state.reports.length, 35);
    expect(cubit.state.reports.map((report) => report.id).toSet().length, 35);
    expect(cubit.state.reportsHasMore, isFalse);
    expect(repository.calls, [('Office A', 0, 30), ('Office A', 30, 30)]);

    await cubit.saveReport(repository.items.first);
    expect(repository.savedOffices, ['Office A']);
    expect(repository.calls.last, ('Office A', 0, 30));
  });

  test('revoked report access clears previously loaded rows', () async {
    final repository = _ReportRepository();
    final cubit = HrCubit(repository, 'Office A');
    addTearDown(cubit.close);
    await cubit.loadReports();
    expect(cubit.state.reports.length, 30);

    repository.failure = const ApiException(
      kind: ApiFailureKind.forbidden, message: 'دسترسی ندارید.');
    await cubit.loadMoreReports();
    expect(cubit.state.status, HrStatus.failure);
    expect(cubit.state.reports, isEmpty);
    expect(cubit.state.reportsHasMore, isFalse);

    repository.failure = null;
    await cubit.loadReports();
    expect(cubit.state.reports.length, 30);
    expect(cubit.state.reportsHasMore, isTrue);
  });
}
