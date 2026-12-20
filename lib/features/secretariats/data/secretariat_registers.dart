enum RegisterStatus {
  all('کل دفاتر'),
  active('فعال'),
  inactive('غیرفعال');

  const RegisterStatus(this.label);
  final String label;
}

enum RegisterType {
  all('all', 'همه انواع', 'همه انواع'),
  incoming('Incoming', 'دفاتر وارده', 'نامه‌های وارده'),
  outgoing('Outgoing', 'دفاتر صادره', 'نامه‌های صادره');

  const RegisterType(this.wire, this.filterLabel, this.label);
  final String wire, filterLabel, label;
}

class RegisterSecretariat {
  RegisterSecretariat.fromMap(Map value)
      : id = value['id'] as String,
        company = value['company'] as String,
        office = value['company_name'] as String,
        title = value['title'] as String,
        code = value['code'] as String,
        active = value['active'] as bool;

  final String id, company, office, title, code;
  final bool active;
}

class SecretariatRegister {
  SecretariatRegister.fromMap(Map value)
      : id = value['id'] as String,
        title = value['title'] as String,
        code = value['code'] as String,
        type = RegisterType.values
            .skip(1)
            .firstWhere((type) => type.wire == value['type']),
        active = value['active'] as bool;

  final String id, title, code;
  final RegisterType type;
  final bool active;
}

class SecretariatRegisterPageData {
  SecretariatRegisterPageData.fromMap(Map value)
      : secretariat = RegisterSecretariat.fromMap(value['secretariat'] as Map),
        canManage = value['can_manage'] as bool,
        total = value['total'] as int,
        next = value['next_start'] as int?,
        items = (value['items'] as List)
            .map((item) => SecretariatRegister.fromMap(item as Map))
            .toList(),
        counts = {
          for (final status in RegisterStatus.values)
            status: value['counts'][status.name] as int
        };

  final RegisterSecretariat secretariat;
  final bool canManage;
  final int total;
  final int? next;
  final List<SecretariatRegister> items;
  final Map<RegisterStatus, int> counts;
}

class RegisterDetails {
  RegisterDetails.fromMap(Map value)
      : secretariat = RegisterSecretariat.fromMap(value['secretariat'] as Map),
        register = SecretariatRegister.fromMap(value['register'] as Map),
        revision = value['revision'] as String,
        canEdit = value['can_edit'] == true,
        canViewHistory = value['can_view_history'] == true,
        canViewNumbering = value['can_view_numbering'] == true,
        numberingYear = value['numbering_saved_year'] as int?;

  final RegisterSecretariat secretariat;
  final SecretariatRegister register;
  final String revision;
  final bool canEdit, canViewHistory, canViewNumbering;
  final int? numberingYear;
}

typedef RegisterValues = ({
  String title,
  String code,
  RegisterType type,
  bool active,
});

class RegisterHistory {
  RegisterHistory.fromMap(Map value)
      : details = RegisterDetails.fromMap(value),
        events = List<Map>.from(value['events'] as List),
        partial = value['partial'] as bool,
        next = value['next_start'] as int?;
  final RegisterDetails details;
  final List<Map> events;
  final bool partial;
  final int? next;
}

typedef NumberingValues = ({
  String shared,
  String mark,
  String separator,
  int width,
  int start,
});

class RegisterNumbering {
  RegisterNumbering.fromMap(Map value)
      : details = RegisterDetails.fromMap(value),
        year = value['year'] as int?,
        timezone = value['timezone'] as String?,
        saved = value['saved'] == true,
        canPrepare = value['can_prepare'] == true || value['can_edit'] == true,
        sharedLocked = value['shared_locked'] == true,
        values = (
          shared: value['shared_abbreviation'] as String,
          mark: value['register_abbreviation'] as String,
          separator: value['separator'] as String,
          width: value['digit_width'] as int,
          start: value['start_number'] as int,
        );
  final RegisterDetails details;
  final int? year;
  final String? timezone;
  final bool saved, sharedLocked, canPrepare;
  final NumberingValues values;
}

abstract interface class SecretariatNumberingRepository {
  Future<RegisterNumbering> numbering(String company, String parent, String id);
  Future<RegisterNumbering> saveNumbering(String company, String parent,
      String id, int year, String revision, NumberingValues values);
  Future<RegisterHistory> numberingHistory(
      String company, String parent, String id,
      {int start = 0});
}

typedef NumberingDeviceDraft = ({String mark, String separator, int width, String start});

/// Local preparation only, never queued or submitted as a numbering change.
abstract interface class SecretariatNumberingDraftRepository {
  Future<NumberingDeviceDraft?> readNumberingDraft(String company, String parent, String register);
  Future<void> storeNumberingDraft(String company, String parent, String register, NumberingDeviceDraft values);
}

abstract interface class SecretariatRegistersRepository {
  Future<SecretariatRegisterPageData> registers(
      String company, String secretariatId,
      {String search = '',
      RegisterStatus status = RegisterStatus.all,
      RegisterType type = RegisterType.all,
      int start = 0});

  Future<RegisterDetails> register(
      String company, String secretariatId, String registerId);
}

abstract interface class SecretariatRegisterEditRepository
    implements SecretariatRegistersRepository {
  Future<RegisterDetails> updateRegister(String company, String parent,
      String id, String revision, RegisterValues changes);
  Future<RegisterHistory> registerHistory(
      String company, String parent, String id,
      {int start = 0});
}

typedef RegisterDraft = ({
  String title,
  String code,
  RegisterType type,
  bool active,
  String requestKey,
});

abstract interface class SecretariatRegisterCreateRepository {
  Future<RegisterSecretariat> registerCreateContext(String company, String id);
  Future<String> suggestRegisterCode(
      String company, String id, RegisterType type);
  Future<SecretariatRegister> createRegister(
      String company, String id, RegisterDraft draft);
}
