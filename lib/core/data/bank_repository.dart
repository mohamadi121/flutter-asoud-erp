import '../network/api_exception.dart';
import '../network/frappe_client.dart';

/// Bank reference list and one person's bank details.
///
/// Nothing here is cached on disk or queued: every call needs a live answer.
class BankRepository {
  BankRepository(this.client);

  final FrappeApiClient client;
  static const _api = 'asoud_erp.api.v1.personnel_bank';
  static final _maskedNumber = RegExp(r'^(?:IR)?\*+[0-9]{0,4}$');
  List<BankOption>? _banks;

  Future<List<BankOption>> banks() async {
    final cached = _banks;
    if (cached != null) return cached;
    final result = await client.callAsoudMethod('$_api.list_banks');
    if (result is! List) throw const ApiException.protocol();
    return _banks = [
      for (final row in result)
        if (row is Map) BankOption.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  Future<BankDetails> details(String profile) =>
      _details('get_bank_details', {'name': profile});

  /// Full numbers; the server records who asked.
  Future<BankDetails> reveal(String profile) =>
      _details('get_full_bank_details', {'name': profile});

  /// [changes] holds only the fields to change; an empty value clears one.
  Future<BankDetails> save(
          String profile, Map<String, String> changes, String revision) =>
      _details('save_bank_details',
          {...changes, 'name': profile, 'revision': revision});

  Future<BankDetails> _details(String method, Map<String, dynamic> data) async {
    final transport = client;
    final scope = transport is FrappeClient ? transport.queueContext : null;
    final result = await client.callAsoudMethod('$_api.$method', data: data);
    if (transport is FrappeClient && transport.queueContext != scope) {
      throw FrappeClient.queueContextChanged;
    }
    // The body is never put in an error: it can hold account numbers.
    if (result is! Map) throw const ApiException.protocol();
    final values = Map<String, dynamic>.from(result);
    if (method == 'get_full_bank_details') {
      if (values['masked'] != false) throw const ApiException.protocol();
    } else {
      if (values['masked'] == false) throw const ApiException.protocol();
      for (final field in const ['iban', 'account_number', 'card_number']) {
        final value = values[field];
        if (value != null && value != '' &&
            (value is! String || !_maskedNumber.hasMatch(value))) {
          values[field] = '****';
        }
      }
    }
    return BankDetails.fromJson(values);
  }
}

String _text(Object? value) => value?.toString() ?? '';
List<String> _texts(Object? value) =>
    value is List ? [for (final item in value) '$item'] : const [];

class BankOption {
  const BankOption({
    required this.id,
    required this.label,
    this.nameEn = '',
    this.ibanCode = '',
    this.cardBins = const [],
    this.formerNames = const [],
    this.active = true,
    this.mergedInto,
    this.accountLengths = const [],
  });

  factory BankOption.fromJson(Map<String, dynamic> json) => BankOption(
        id: _text(json['id']),
        label: _text(json['label']),
        nameEn: _text(json['name_en']),
        ibanCode: _text(json['iban_code']),
        cardBins: _texts(json['card_bins']),
        formerNames: _texts(json['former_names']),
        active: json['active'] != false && json['active'] != 0,
        mergedInto: json['merged_into']?.toString(),
        accountLengths: [
          for (final item in _texts(json['account_lengths']))
            if (int.tryParse(item) case final length?) length,
        ],
      );

  /// The value stored as `bank_name`.
  final String id;
  final String label, nameEn, ibanCode;
  final List<String> cardBins, formerNames;
  final bool active;
  final String? mergedInto;
  final List<int> accountLengths;
}

class BankWarning {
  const BankWarning(
      {required this.field, required this.code, required this.message});

  final String field, code, message;
}

class BankDetails {
  const BankDetails({
    this.profileId = '',
    this.state = '',
    this.masked = true,
    this.canEdit = false,
    this.canReveal = false,
    this.source = '',
    this.bankName = '',
    this.accountHolder = '',
    this.iban = '',
    this.accountNumber = '',
    this.cardNumber = '',
    this.revision = '',
    this.partyMismatch = false,
    this.mismatchFields = const [],
    this.warnings = const [],
    this.verificationState = '',
    this.paymentAccountState = '',
    this.validationIssues = const [],
  });

  factory BankDetails.fromJson(Map<String, dynamic> json) => BankDetails(
        profileId: _text(json['profile_id']),
        state: _text(json['state']),
        masked: json['masked'] != false,
        canEdit: json['can_edit'] == true,
        canReveal: json['can_reveal'] == true,
        source: _text(json['source']),
        bankName: _text(json['bank_name']),
        accountHolder: _text(json['account_holder']),
        iban: _text(json['iban']),
        accountNumber: _text(json['account_number']),
        cardNumber: _text(json['card_number']),
        revision: _text(json['revision']),
        partyMismatch: json['party_mismatch'] == true,
        mismatchFields: _texts(json['mismatch_fields']),
        warnings: [
          if (json['warnings'] case final List rows)
            for (final row in rows)
              if (row is Map)
                BankWarning(
                    field: _text(row['field']),
                    code: _text(row['code']),
                    message: _text(row['message'])),
        ],
        verificationState: _text(json['verification_state']),
        paymentAccountState: _text(
            (json['payment_account'] is Map ? json['payment_account'] as Map : const {})['state']),
        validationIssues: [
          if (json['validation_issues'] case final List rows)
            for (final row in rows)
              if (row is Map)
                BankWarning(field: _text(row['field']),
                    code: _text(row['code']), message: _text(row['message'])),
        ],
      );

  /// `ok`, `not_recorded` or `not_permitted`; empty in a reveal answer.
  final String profileId, state, source, revision;
  final bool masked, canEdit, canReveal, partyMismatch;
  final String bankName, accountHolder, iban, accountNumber, cardNumber;
  final List<String> mismatchFields;
  final List<BankWarning> warnings;
  final List<BankWarning> validationIssues;
  final String verificationState, paymentAccountState;
}
