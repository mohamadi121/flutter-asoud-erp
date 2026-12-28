import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/utils/failure_message.dart';
import '../../domain/hr_models.dart';
import '../../domain/hr_repository.dart';

enum HrStatus { initial, loading, success, failure }

class HrState extends Equatable {
  const HrState(
      {this.status = HrStatus.initial,
      this.dashboard,
      this.team = const [],
      this.reports = const [],
      this.reportsHasMore = false,
      this.reportsLoadingMore = false,
      this.reportsCached = false,
      this.communications = const [],
      this.notifications = const [],
      this.message});
  final HrStatus status;
  final HrDashboard? dashboard;
  final List<HrEmployee> team;
  final List<WorkReport> reports;
  final bool reportsHasMore, reportsLoadingMore, reportsCached;
  final List<HrCommunication> communications;
  final List<Map<String, dynamic>> notifications;
  final String? message;
  HrState copyWith(
          {HrStatus? status,
          HrDashboard? dashboard,
          List<HrEmployee>? team,
          List<WorkReport>? reports,
          bool? reportsHasMore,
          bool? reportsLoadingMore,
          bool? reportsCached,
          List<HrCommunication>? communications,
          List<Map<String, dynamic>>? notifications,
          String? message}) =>
      HrState(
          status: status ?? this.status,
          dashboard: dashboard ?? this.dashboard,
          team: team ?? this.team,
          reports: reports ?? this.reports,
          reportsHasMore: reportsHasMore ?? this.reportsHasMore,
          reportsLoadingMore: reportsLoadingMore ?? this.reportsLoadingMore,
          reportsCached: reportsCached ?? this.reportsCached,
          communications: communications ?? this.communications,
          notifications: notifications ?? this.notifications,
          message: message);
  @override
  List<Object?> get props => [
        status,
        dashboard,
        team,
        reports,
        reportsHasMore,
        reportsLoadingMore,
        reportsCached,
        communications,
        notifications,
        message
      ];
}

class HrCubit extends Cubit<HrState> {
  HrCubit(this.repository, this.company) : super(const HrState());
  int _mailboxLoad = 0;
  int _notificationsLoad = 0;
  int _dashboardLoad = 0;
  int _reportLoad = 0;
  int _reportStart = 0;
  static const _reportPageSize = 30;
  final HrRepository repository;
  final String company;
  Future<void> loadDashboard() async {
    final load = ++_dashboardLoad;
    emit(const HrState(status: HrStatus.loading));
    try {
      final dashboard = await repository.dashboard(company);
      if (isClosed || load != _dashboardLoad) return;
      emit(state.copyWith(
          status: HrStatus.success,
          dashboard: dashboard));
    } catch (error) {
      if (isClosed || load != _dashboardLoad) return;
      emit(state.copyWith(
          status: HrStatus.failure, message: _dashboardErrorMessage(error)));
    }
  }

  String _dashboardErrorMessage(Object error) {
    if (error is ApiException &&
        error.message.contains('No active Employee is linked')) {
      return 'دریافت خدمات منابع انسانی ممکن نشد. دلیل: حساب کاربری شما به پرسنل فعال متصل نیست.';
    }
    if (error is ApiException) {
      final reason = switch (error.kind) {
        ApiFailureKind.invalidCredentials => 'اطلاعات ورود معتبر نیست.',
        ApiFailureKind.unauthenticated => 'نشست کاربری معتبر نیست.',
        ApiFailureKind.validation => 'اطلاعات یا دسترسی لازم کامل نیست.',
        ApiFailureKind.forbidden => 'دسترسی لازم برای این بخش وجود ندارد.',
        ApiFailureKind.conflict => 'اطلاعات سرور با درخواست تداخل دارد.',
        ApiFailureKind.rateLimited => 'تعداد درخواست‌ها بیش از حد مجاز است.',
        ApiFailureKind.timeout => 'پاسخ سرور بیش از حد طول کشید.',
        ApiFailureKind.network => 'ارتباط با سرور برقرار نشد.',
        ApiFailureKind.server => 'سرور هنگام پردازش با خطا روبه‌رو شد.',
        ApiFailureKind.protocol => 'پاسخ سرور قابل پردازش نیست.',
        ApiFailureKind.responseTooLarge => 'پاسخ سرور بیش از حد بزرگ است.',
        ApiFailureKind.cancelled => 'دریافت اطلاعات لغو شد.',
      };
      return 'دریافت خدمات منابع انسانی ممکن نشد. دلیل: $reason';
    }
    return 'دریافت خدمات منابع انسانی ممکن نشد. دلیل: خطای پیش‌بینی‌نشده رخ داد.';
  }

  Future<void> loadTeam() async {
    emit(state.copyWith(status: HrStatus.loading));
    try {
      emit(state.copyWith(
          status: HrStatus.success, team: await repository.team()));
    } catch (_) {
      emit(state.copyWith(
          status: HrStatus.failure, message: 'دریافت فهرست پرسنل ممکن نشد.'));
    }
  }

  Future<WorkReportBatch> _reports(int start) async {
    final source = repository;
    if (source is ScopedWorkReportRepository) {
      return source.reportsForOffice(company, start: start, length: _reportPageSize);
    }
    final values = await source.reports();
    return WorkReportBatch(values.skip(start).take(_reportPageSize).toList(),
      hasMore: values.length > start + _reportPageSize);
  }

  bool _reportAccessLost(Object error) => error is ApiException &&
      (error.kind == ApiFailureKind.forbidden ||
       error.kind == ApiFailureKind.unauthenticated ||
       error.code == 'QUEUE_CONTEXT_CHANGED');

  Future<void> loadReports() async {
    final request = ++_reportLoad;
    _reportStart = 0;
    emit(state.copyWith(status: HrStatus.loading, reportsLoadingMore: false, reportsHasMore: false));
    try {
      final page = await _reports(0);
      if (isClosed || request != _reportLoad) return;
      _reportStart = _reportPageSize;
      emit(state.copyWith(status: HrStatus.success, reports: page.items,
        reportsHasMore: page.hasMore, reportsCached: page.cached));
    } catch (error) {
      if (isClosed || request != _reportLoad) return;
      final accessLost = _reportAccessLost(error);
      emit(state.copyWith(status: HrStatus.failure,
        reports: accessLost ? const [] : state.reports,
        reportsCached: !accessLost && state.reportsCached,
        message: failureMessage(error)));
    }
  }

  Future<void> loadMoreReports() async {
    if (!state.reportsHasMore || state.reportsLoadingMore || state.status == HrStatus.loading) return;
    final request = _reportLoad;
    emit(state.copyWith(reportsLoadingMore: true));
    try {
      final page = await _reports(_reportStart);
      if (isClosed || request != _reportLoad) return;
      if (page.cached != state.reportsCached) {
        await loadReports(); // Never splice two different data sources into one history.
        return;
      }
      _reportStart += _reportPageSize;
      final seen = state.reports.map((report) => report.id).toSet();
      emit(state.copyWith(status: HrStatus.success,
        reports: [...state.reports, ...page.items.where((report) => seen.add(report.id))],
        reportsHasMore: page.hasMore, reportsLoadingMore: false));
    } catch (error) {
      if (isClosed || request != _reportLoad) return;
      final accessLost = _reportAccessLost(error);
      emit(state.copyWith(status: HrStatus.failure, reportsLoadingMore: false,
        reports: accessLost ? const [] : state.reports,
        reportsHasMore: !accessLost && state.reportsHasMore,
        reportsCached: !accessLost && state.reportsCached,
        message: failureMessage(error)));
    }
  }

  Future<void> saveReport(WorkReport value) async {
    final source = repository;
    if (source is ScopedWorkReportRepository) {
      await source.saveReportForOffice(company, value);
    } else {
      await source.saveReport(value);
    }
    if (!isClosed) await loadReports();
  }

  Future<void> loadCommunications() async {
    final request = ++_mailboxLoad;
    emit(state.copyWith(status: HrStatus.loading, communications: const []));
    try {
      final items = await repository.communications();
      if (!isClosed && request == _mailboxLoad) {
        emit(state.copyWith(status: HrStatus.success, communications: items));
      }
    } catch (_) {
      if (!isClosed && request == _mailboxLoad) {
        emit(state.copyWith(
            status: HrStatus.failure, message: 'دریافت مکاتبات ممکن نشد.'));
      }
    }
  }

  Future<void> sendCommunication(HrCommunication value) async {
    await repository.sendCommunication(value);
    await loadCommunications();
  }

  Future<void> loadNotifications() async {
    final request = ++_notificationsLoad;
    emit(state.copyWith(status: HrStatus.loading, notifications: const []));
    try {
      final items = await repository.notifications();
      if (!isClosed && request == _notificationsLoad) {
        emit(state.copyWith(status: HrStatus.success, notifications: items));
      }
    } catch (_) {
      if (!isClosed && request == _notificationsLoad) {
        emit(state.copyWith(
            status: HrStatus.failure, message: 'دریافت اعلان‌ها ممکن نشد.'));
      }
    }
  }
}
