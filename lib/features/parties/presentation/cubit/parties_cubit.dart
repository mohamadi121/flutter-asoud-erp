import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/offline/offline_failure.dart';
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
  });
  final PartiesStatus status;
  final List<PartyProfile> items;
  final String? message;
  @override
  List<Object?> get props => [status, items, message];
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

  Future<void> load({PartyRole? role, String? search}) async {
    if (isClosed) return;
    final version = ++_loadVersion;
    emit(PartiesState(status: PartiesStatus.loading, items: state.items));
    try {
      final items =
          await repository.list(company: company, role: role, search: search);
      if (isClosed || version != _loadVersion) return;
      emit(PartiesState(
        status: items.isEmpty ? PartiesStatus.empty : PartiesStatus.success,
        items: items,
      ));
    } catch (error) {
      if (isClosed || version != _loadVersion) return;
      emit(PartiesState(
        status: PartiesStatus.failure,
        items: state.items,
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
      if (isRetryableOfflineFailure(error)) {
        final items = await repository.list(company: company);
        emit(PartiesState(
          status: PartiesStatus.offlineSaved,
          items: items,
          message: 'اطلاعات شخص روی گوشی ذخیره شد و در انتظار همگام‌سازی است.',
        ));
        return profile;
      }
      emit(PartiesState(
        status: PartiesStatus.failure,
        items: state.items,
        message: 'ذخیره اطلاعات در ASOUD ERP انجام نشد.',
      ));
      return null;
    }
  }
}
