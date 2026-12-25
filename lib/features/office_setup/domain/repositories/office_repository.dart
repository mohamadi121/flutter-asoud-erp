import '../entities/office.dart';

abstract interface class LocalPreviewOfficeRepository {
  bool get isLocalPreview;
}

typedef OfficeOrganization = ({String id, String label});

abstract interface class OfficeOrganizationOptions {
  Future<List<OfficeOrganization>> officeOrganizations();
}

/// Implemented by repositories that can call
/// `onboarding.create_first_office` (idempotent, administrator only).
abstract interface class FirstOfficeRepository {
  Future<Office> createFirstOffice(Office office);
}

abstract interface class PersonPolicyRepository {
  Future<Map<String, dynamic>> savePolicy(String company, Map<String, dynamic> values);
}

abstract interface class BranchRepository {
  Future<String> createBranch(String company, String branch);
}

abstract interface class OfficeRepository {
  Future<Office> createOffice(Office office);
  Future<Office> updateOffice(String id, Office office);
  Future<List<Office>> listOffices();
  Future<Office?> getDefaultOffice();
  Future<Office> setDefaultOffice(Office office);
}
