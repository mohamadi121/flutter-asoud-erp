import '../../../../core/utils/persian_format.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../data/personnel_repository.dart';
import '../../domain/personnel_record.dart';

class PersonnelState {
  const PersonnelState(
      {this.rows = const [],
      this.loading = false,
      this.error,
      this.offline = false,
      this.pendingSync = false,
      this.syncFailed = false,
      this.canEdit = false,
      this.query = '',
      this.department = '',
      this.departments = const {},
      this.orderBy = 'name',
      this.status = 'all'});
  final List<Map<String, dynamic>> rows;
  final bool loading, canEdit;
  final bool offline, pendingSync, syncFailed;

  /// The raw failure of the last list load, kept so the page can show the
  /// shared error state (forbidden vs network vs server) instead of an
  /// empty-looking list.
  final Object? error;
  final String query, department, status;
  final String orderBy;
  final Map<String, String> departments;
  static String statusOf(Map<String, dynamic> row) => switch (
          (row['collaboration_status'] as Map?)?['code']) {
        'active' => 'active',
        'unlinked' => 'pending',
        null => _statusOfOlder(row),
        _ => 'inactive',
      };
  static String _statusOfOlder(Map<String, dynamic> row) =>
      row['record_state'] == 'legacy_incomplete' ||
              row['needs_employee_details'] == true
          ? 'pending'
          : row['disabled'] == true
              ? 'inactive'
              : 'active';
  static bool matchesStatus(Map<String, dynamic> row, String status) =>
      status == 'all' || status == statusOf(row) ||
      (status == 'pending' && (row['completion_missing'] as List? ?? []).isNotEmpty);
  static String collaborationOf(Map<String, dynamic> row) =>
      row['employee_status']?.toString() ??
      (row['needs_employee_details'] == true
          ? ''
          : row['disabled'] == true ? 'Inactive' : 'Active');
  static String collaborationLabel(String status) => switch (status) {
        'Active' => 'فعال',
        'Left' => 'پایان همکاری',
        'Retired' => 'بازنشسته',
        'Suspended' => 'تعلیق',
        'Inactive' => 'غیرفعال',
        _ => 'همکاری ثبت نشده',
      };
  List<Map<String, dynamic>> get scopedRows => rows.where((r) {
        final reference = PersonnelReference.fromJson(r);
        final haystack = [
          r['display_name'],
          reference.sharedPersonCode,
          reference.personnelNumber,
          reference.effectivePersonnelNumber,
          r['national_id'],
          r['job_title'],
          r['department'],
          r['department_label'],
        ].whereType<String>().join(' ').toLowerCase();
        return toLatinDigits(haystack).contains(toLatinDigits(query.toLowerCase().trim())) &&
            (department.isEmpty || r['department'] == department);
      }).toList();
  List<Map<String, dynamic>> get visible {
    final result = scopedRows.where((row) => matchesStatus(row, status)).toList();
    result.sort((a, b) {
      String value(Map<String, dynamic> row) => orderBy == 'number'
        ? toLatinDigits(PersonnelReference.fromJson(row).effectivePersonnelNumber ??
            PersonnelReference.fromJson(row).personnelNumber ?? '')
        : '${row['display_name'] ?? ''}';
      final left = value(a), right = value(b);
      final leftNumber = orderBy == 'number' ? BigInt.tryParse(left) : null;
      final rightNumber = orderBy == 'number' ? BigInt.tryParse(right) : null;
      final compared = leftNumber != null && rightNumber != null
        ? leftNumber.compareTo(rightNumber) : left.compareTo(right);
      return compared != 0 ? compared : '${a['id']}'.compareTo('${b['id']}');
    });
    return result;
  }
}

class PersonnelCubit extends Cubit<PersonnelState> {
  PersonnelCubit(this.repository, this.company) : super(const PersonnelState());
  final PersonnelRepository repository;
  final String company;
  Future<void>? _loading;
  @override
  Future<void> close() {
    repository.dispose();
    return super.close();
  }

  void filter({String? query, String? department, String? status, String? orderBy,
      Map<String, String>? departments}) =>
      emit(PersonnelState(
          rows: state.rows,
          loading: state.loading,
          error: state.error,
          canEdit: state.canEdit,
          offline: state.offline,
          pendingSync: state.pendingSync,
          syncFailed: state.syncFailed,
          query: query ?? state.query,
          department: department ?? state.department,
          departments: departments ?? state.departments,
          orderBy: orderBy ?? state.orderBy,
          status: status ?? state.status));
  Future<Map<String, String>> loadDepartments() async {
    final result = await repository.departments(company);
    if (!isClosed) filter(departments: result);
    return result;
  }
  Future<void> load() => _loading ??= _loadOnce().whenComplete(() {
        _loading = null;
      });

  Future<void> refreshAfterRegistration() async {
    await _loading;
    if (!isClosed) await load();
  }

  Future<void> _loadOnce() async {
    final previous = state;
    emit(PersonnelState(
        rows: previous.rows,
        loading: true,
        canEdit: previous.canEdit,
        offline: previous.offline,
        pendingSync: previous.pendingSync,
        syncFailed: previous.syncFailed,
        query: previous.query,
        department: previous.department,
        departments: previous.departments, orderBy: previous.orderBy,
        status: previous.status));
    try {
      final data = await repository.list(company);
      if (isClosed) return;
      emit(PersonnelState(
          rows: (data['rows'] as List)
              .map((r) => Map<String, dynamic>.from(r as Map))
              .toList(),
          canEdit: data['can_edit'] == true,
          offline: data['offline'] == true,
          pendingSync: data['pending_sync'] == true,
          syncFailed: data['sync_failed'] == true,
          query: state.query,
          department: state.department,
          departments: state.departments, orderBy: state.orderBy,
          status: state.status));
    } catch (error) {
      if (!isClosed) {
        emit(PersonnelState(error: error, query: state.query,
            department: state.department, status: state.status,
            departments: state.departments, orderBy: state.orderBy));
      }
    }
  }
}
