import 'package:get/get.dart';

import 'package:crm_app/core/network/api_client.dart';
import 'package:crm_app/core/network/api_response.dart';
import 'package:crm_app/models/mt5_account.dart';
import 'package:crm_app/screens/finance/data/repositories/finance_repository.dart';
import 'package:crm_app/screens/wallet/data/repositories/wallet_repository.dart';
import 'package:crm_app/screens/wallet/data/repositories/wallet_repository_impl.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/services/secure_storage_service.dart';

import '../../data/models/finance_v2_json.dart';
import '../../data/models/withdrawal_sources.dart';
import '../widgets/finance_account_option.dart';

const String _walletCurrency = 'USD';

/// The accounts a finance_v2 deposit or withdrawal can use: the wallet first,
/// then the live MT5 accounts (demo and scratch card accounts are left out).
///
/// Reuses the calls the app already makes (wallet details and
/// mt5accounts/get). A source that fails is skipped, so the list is empty
/// only when neither answered. With [forWithdrawal] an MT5 account shows its
/// free margin, the part that can be taken out, instead of its balance.
Future<List<FinanceAccountOption>> loadFinanceV2Accounts({
  bool forWithdrawal = false,
}) async {
  final token = await SecureStorageService.getAuthToken() ?? '';
  final results = await Future.wait(<Future<List<FinanceAccountOption>>>[
    _loadWallet(token),
    _loadLiveAccounts(token, forWithdrawal: forWithdrawal),
  ]);
  return <FinanceAccountOption>[...results[0], ...results[1]];
}

/// Maps the `data` object of the wallet details answer. Empty when the client
/// has no wallet.
List<FinanceAccountOption> financeV2WalletOptions(dynamic walletData) {
  if (walletData is! Map) return const <FinanceAccountOption>[];
  final walletId = (walletData['wallet_id'] ?? '').toString().trim();
  if (walletId.isEmpty) return const <FinanceAccountOption>[];
  final balance =
      (walletData['balance'] ?? walletData['wallet_balance'] ?? '').toString();

  return <FinanceAccountOption>[
    FinanceAccountOption(
      id: walletId,
      title: TranslationUtils.tr('wallet'),
      subtitle: walletId,
      balanceText: _balanceText(balance, _walletCurrency),
      isWallet: true,
    ),
  ];
}

/// Maps the rows of mt5accounts/get, keeping only live accounts that are not
/// scratch card accounts.
List<FinanceAccountOption> financeV2Mt5Options(
  dynamic rows, {
  bool forWithdrawal = false,
}) {
  if (rows is! List) return const <FinanceAccountOption>[];
  return rows
      .whereType<Map>()
      .map((row) => Map<String, dynamic>.from(row))
      .where((row) => !jsonBool(row['is_scratchcard_account']))
      .map(MT5Account.fromJson)
      .where(
        (account) =>
            account.isRealAccount &&
            !account.isScratchCardAccount &&
            account.metaAccountNumber.isNotEmpty,
      )
      .map(
        (account) => FinanceAccountOption(
          id: account.metaAccountNumber,
          title: _accountTitle(account.mt5NickName, account.metaAccountNumber),
          subtitle: account.metaAccountNumber,
          balanceText:
              forWithdrawal
                  ? _freeMarginText(
                    account.freeMargin,
                    account.isCentAccount ? 'USC' : account.currency,
                  )
                  : _balanceText(account.balance, account.currency),
        ),
      )
      .toList(growable: false);
}

/// The "Withdraw from" rows of a withdrawal-method answer, in its order.
List<FinanceAccountOption> financeV2SourceOptions(WithdrawalSources sources) {
  return sources.sources
      .map((source) {
        return switch (source.kind) {
          WithdrawalSourceKind.wallet => FinanceAccountOption(
            id: source.id,
            title: TranslationUtils.tr('wallet'),
            subtitle: source.id,
            balanceText: _balanceText(source.amount, source.currency),
            isWallet: true,
          ),
          WithdrawalSourceKind.account => FinanceAccountOption(
            id: source.id,
            title: _accountTitle(source.nickName, source.id),
            subtitle: source.id,
            balanceText: _freeMarginText(source.amount, source.currency),
          ),
          WithdrawalSourceKind.ib => FinanceAccountOption(
            id: source.id,
            title: TranslationUtils.tr('fv2_ib_account'),
            subtitle: source.id,
            balanceText: _balanceText(source.amount, source.currency),
            isWallet: true,
          ),
          WithdrawalSourceKind.ibmWallet => FinanceAccountOption(
            id: source.id,
            title: TranslationUtils.tr('fv2_ib_wallet'),
            subtitle: source.id,
            balanceText: _balanceText(source.amount, source.currency),
            isWallet: true,
          ),
        };
      })
      .toList(growable: false);
}

Future<List<FinanceAccountOption>> _loadWallet(String token) async {
  try {
    final repo =
        Get.isRegistered<WalletRepository>()
            ? Get.find<WalletRepository>()
            : WalletRepositoryImpl(Get.find<ApiClient>());
    final response = await repo.getWalletDetailsNew(token: token);
    return financeV2WalletOptions(_envelopeData(response));
  } catch (_) {
    // A wallet that cannot be read must not hide the MT5 accounts.
    return const <FinanceAccountOption>[];
  }
}

Future<List<FinanceAccountOption>> _loadLiveAccounts(
  String token, {
  required bool forWithdrawal,
}) async {
  try {
    final response = await Get.find<FinanceRepository>().getMt5Accounts(
      token: token,
    );
    return financeV2Mt5Options(
      _envelopeData(response),
      forWithdrawal: forWithdrawal,
    );
  } catch (_) {
    // Same as the wallet: the other source is still offered.
    return const <FinanceAccountOption>[];
  }
}

dynamic _envelopeData(ApiResponse response) {
  final body = response.data;
  if (!response.success || body is! Map) return null;
  return body['data'];
}

String? _balanceText(String amount, String currency) {
  final value = amount.trim();
  if (value.isEmpty) return null;
  return currency.isEmpty ? value : '$value $currency';
}

/// "Free Margin: 669.25 USD", as the web shows a withdrawal account.
String? _freeMarginText(String amount, String currency) {
  final balance = _balanceText(amount, currency);
  if (balance == null) return null;
  return TranslationUtils.trArgs('fv2_free_margin_value', {'amount': balance});
}

/// The nick name, else "Account 2000024".
String _accountTitle(String nickName, String number) {
  final nick = nickName.trim();
  if (nick.isNotEmpty) return nick;
  return TranslationUtils.trArgs('fv2_account_number', {'number': number});
}
