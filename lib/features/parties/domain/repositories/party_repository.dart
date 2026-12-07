import '../entities/party_profile.dart';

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
