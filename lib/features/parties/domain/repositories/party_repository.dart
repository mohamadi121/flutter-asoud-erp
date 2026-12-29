import '../entities/party_profile.dart';

typedef PartyPage = ({List<PartyProfile> items, int total, int? nextStart,
    Map<String, bool> allowedActions});

abstract interface class PartyDirectoryRepository {
  Future<PartyPage> page({String? company, PartyRole? role, String? search,
      int start = 0, String status = 'all', PartyKind? kind, String? review});
  Future<PartyProfile> getParty(String company, String id);
  Future<List<FloatingDetail>> availableDetails({String? group, String? search, int start = 0});
  Future<Map<String, dynamic>> related(String company, String id, String section, {int start = 0});
  Future<void> saveRelated(String company, String id, String section, Map<String, dynamic> values,
      {String? record, String? revision, String? requestId});
  Future<void> setStatus(PartyProfile profile, bool disabled, String reason);
  Future<Map<String, dynamic>> importRows(String company, List<Map<String, dynamic>> rows, {required bool preview});
  Future<Map<String, dynamic>> exportPage(String company, Map<String, dynamic> filters);
}

abstract interface class LocalPersonnelSuggestions {
  bool get supportsLocalSuggestions;
  Future<void> suggestLocalPersonnel(String company);
}

typedef IdentityReviewSource = ({String id, String name, String office});
typedef IdentityReviewOptions = ({
  bool canConfirm,
  List<IdentityReviewSource> sources,
});

abstract interface class PartyIdentityReviewRepository {
  bool get supportsOnlineIdentityReview;
  Future<IdentityReviewOptions> identityReviewOptions(String company, String profile);
  Future<void> reviewIdentity(String profile, {String? source});
}

abstract interface class PartyRepository {
  Future<List<PartyProfile>> list(
      {String? company, PartyRole? role, String? search});
  Future<PartyProfile> save(PartyProfile profile,
      {PartyRole? primaryRole, Set<String> detailGroups = const {}});
  Future<String> previewNextCode(String detailGroup);
  Future<List<FloatingDetail>> listDetails(
      {String? detailGroup, String? search});
  Future<void> disableParty(String id);
  Future<FloatingDetail> createDetail({
    required String title,
    required String type,
    required String detailGroup,
    required String profileId,
  });
  Future<void> linkDetail(
      {required String detailId, required String profileId});
}
