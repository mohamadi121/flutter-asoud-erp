import 'package:asoud_erp/features/accounting/domain/entities/account_node.dart';
import 'package:asoud_erp/features/accounting/presentation/cubit/account_form_cubit.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:asoud_erp/features/accounting/domain/repositories/chart_of_accounts_repository.dart';

class _CreateOnlyChart extends Fake implements ChartOfAccountsRepository {
  bool created = false;
  int reads = 0;
  @override
  Future<List<AccountNode>> getAccounts(String company) async {
    reads++;
    throw StateError('General chart reads are forbidden');
  }
  @override
  Future<AccountNode> createAccount(String company, AccountNode account, {required bool autoCode}) async {
    created = true;
    return account;
  }
}

void main() {
  test('blank group creation does not fetch prior accounts', () async {
    final repository = _CreateOnlyChart();
    final cubit = AccountFormCubit(company: 'office', repository: repository,
        initialLevel: AccountLevel.group, lockHierarchy: true, canReadAccounts: false);
    cubit.setTitle('گروه جدید');
    await cubit.submit();
    expect(repository.created, isTrue);
    expect(repository.reads, 0);
    expect(cubit.state.status, AccountFormStatus.success);
    await cubit.close();
  });
  blocTest<AccountFormCubit, AccountFormState>(
    'حساب معین بدون والد نامعتبر است',
    build: AccountFormCubit.new,
    act: (cubit) => cubit
      ..setLevel(AccountLevel.ledger)
      ..setTitle('بانک‌ها')
      ..submit(),
    verify: (cubit) {
      assert(cubit.state.status == AccountFormStatus.invalid);
    },
  );

  blocTest<AccountFormCubit, AccountFormState>(
    'فرم معتبر بدون repository موفقیت ساختگی صادر نمی‌کند',
    build: AccountFormCubit.new,
    act: (cubit) => cubit
      ..setLevel(AccountLevel.detail)
      ..setParent('1101')
      ..setTitle('بانک ملت')
      ..submit(),
    verify: (cubit) {
      assert(cubit.state.status == AccountFormStatus.failure);
      assert(cubit.state.toEntity().level == AccountLevel.detail);
    },
  );
}
