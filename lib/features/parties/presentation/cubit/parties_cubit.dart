import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/utils/failure_message.dart';
import '../../domain/entities/party_profile.dart';
import '../../domain/repositories/party_repository.dart';

enum PartiesStatus {
  initial,
  loading,
  success,
  empty,
  failure,
  saving,
  offlineSaved
}

class PartiesState extends Equatable {
  const PartiesState({
    this.status = PartiesStatus.initial,
    this.items = const [],
    this.message,
    this.total = 0,
    this.nextStart,
    this.allowedActions = const {},
  });
  final PartiesStatus status;
  final List<PartyProfile> items;
  final String? message;
  final int total;
  final int? nextStart;
  final Map<String, bool> allowedActions;
  @override
  List<Object?> get props => [status, items, message, total, nextStart, allowedActions];
}

class PartiesCubit extends Cubit<PartiesState> {
  PartiesCubit(this.repository, {this.company}) : super(const PartiesState());
  final PartyRepository repository;
  final String? company;

  int _loadVersion = 0;

  Future<void> suggestPersonnel({PartyRole? role}) async {
    if (isClosed ||
        state.status == PartiesStatus.saving ||
        state.status == PartiesStatus.loading) {
      return;
    }
    if (company == null || company!.trim().isEmpty) {
      emit(PartiesState(
          status: PartiesStatus.failure,
          items: state.items,
          message:
              'ابتدا دفتر را انتخاب کنید تا پرسنل نمونه به همان دفتر متصل شوند.'));
      return;
    }
    ++_loadVersion;
    emit(PartiesState(status: PartiesStatus.saving, items: state.items));
    try {
      final Object suggestions = repository;
      if (suggestions is LocalPersonnelSuggestions &&
          suggestions.supportsLocalSuggestions) {
        await suggestions.suggestLocalPersonnel(company!);
        final items = await repository.list(company: company, role: role);
        if (!isClosed) {
          emit(PartiesState(
              status: PartiesStatus.offlineSaved,
              items: items,
              message:
                  'سه پرسنل نمونه روی دستگاه ذخیره شدند؛ اجرای دوباره، آن‌ها را تکرار نمی‌کند.'));
        }
        return;
      }
      throw StateError('پرسنل نمونه فقط در محیط نمایشی دستگاه ایجاد می‌شوند.');
    } catch (error) {
      if (!isClosed) {
        emit(PartiesState(
            status: PartiesStatus.failure,
            items: state.items,
            message:
                'ایجاد پیشنهادها کامل نشد؛ موارد ذخیره‌شده حفظ شده‌اند. بازخوانی و دوباره تلاش کنید.'));
      }
    }
  }

  Future<void> load({PartyRole? role, String? search, int start = 0,
      String status = 'all', PartyKind? kind, String? review}) async {
    if (isClosed) return;
    final version = ++_loadVersion;
    emit(const PartiesState(status: PartiesStatus.loading));
    try {
      final Object directory = repository;
      final PartyPage page;
      if (directory is PartyDirectoryRepository) {
        page = await directory.page(company: company, role: role, search: search,
            start: start, status: status, kind: kind, review: review);
      } else {
        final items = await repository.list(company: company, role: role, search: search);
        page = (items: items, total: items.length, nextStart: null, allowedActions: const {});
      }
      final items = page.items;
      if (isClosed || version != _loadVersion) return;
      emit(PartiesState(
        status: items.isEmpty ? PartiesStatus.empty : PartiesStatus.success,
        items: items, total: page.total, nextStart: page.nextStart,
        allowedActions: page.allowedActions,
      ));
    } catch (error) {
      if (isClosed || version != _loadVersion) return;
      emit(PartiesState(
        status: PartiesStatus.failure,

        message: failureMessage(error),
      ));
    }
  }

  Future<PartyProfile?> save(PartyProfile profile) async {
    emit(PartiesState(status: PartiesStatus.saving, items: state.items));
    try {
      final saved = await repository.save(profile);
      await load();
      return saved;
    } catch (error) {
      emit(PartiesState(
        status: PartiesStatus.failure,
        items: state.items,
        message: 'ذخیره اطلاعات در ASOUD ERP انجام نشد.',
      ));
      return null;
    }
  }
}
