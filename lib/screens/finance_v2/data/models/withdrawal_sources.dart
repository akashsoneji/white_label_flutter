import 'finance_v2_json.dart';
import 'user_withdrawal_method.dart';

enum WithdrawalSourceKind { wallet, account, ib, ibmWallet }

/// One "Withdraw from" row of GET /withdrawal/withdrawal-method/{slug}.
class WithdrawalSource {
  final WithdrawalSourceKind kind;

  /// Sent as mt5_account_id: wallet id, account number, `IB_…` or `IBMW-…`.
  final String id;

  /// Wallet balance, free margin, available rebate or IB wallet balance, as
  /// sent.
  final String amount;
  final String currency;
  final String nickName;

  const WithdrawalSource({
    required this.kind,
    required this.id,
    this.amount = '',
    this.currency = 'USD',
    this.nickName = '',
  });
}

/// The withdrawal-method answer: where the money can come from and the
/// approved saved payout accounts of that method.
class WithdrawalSources {
  final List<WithdrawalSource> sources;
  final List<UserWithdrawalMethod> savedMethods;
  final bool clientNoteEnabled;

  const WithdrawalSources({
    this.sources = const <WithdrawalSource>[],
    this.savedMethods = const <UserWithdrawalMethod>[],
    this.clientNoteEnabled = false,
  });

  /// A part the client does not have comes as "" or null; both mean none.
  factory WithdrawalSources.fromJson(Map<String, dynamic> json) {
    final wallet = jsonMap(json['wallet']);
    final walletId = jsonString(wallet['wallet_id']);
    final ib = jsonMap(json['ibaccount']);
    final ibId = jsonString(ib['reference_link_id']);
    final ibApproved = jsonString(ib['status']).toLowerCase() == 'approved';

    var ibmWallets = jsonMapList(json['ibmWallets']);
    if (json['ibmWallets'] is! List) {
      final single = jsonMap(json['ibmWallet']);
      ibmWallets =
          single.isEmpty
              ? const <Map<String, dynamic>>[]
              : <Map<String, dynamic>>[single];
    }

    return WithdrawalSources(
      sources: <WithdrawalSource>[
        if (walletId.isNotEmpty)
          WithdrawalSource(
            kind: WithdrawalSourceKind.wallet,
            id: walletId,
            amount: jsonString(wallet['wallet_balance']),
          ),
        for (final row in jsonMapList(json['userMT5Accounts']))
          if (jsonString(row['meta_account_number']).isNotEmpty)
            WithdrawalSource(
              kind: WithdrawalSourceKind.account,
              id: jsonString(row['meta_account_number']),
              amount: jsonString(row['free_margin']),
              currency:
                  jsonBool(row['is_cent_account'])
                      ? 'USC'
                      : (jsonStringOrNull(row['currency']) ?? 'USD'),
              nickName: jsonString(row['mt5_nick_name']),
            ),
        if (ibApproved && ibId.isNotEmpty)
          WithdrawalSource(
            kind: WithdrawalSourceKind.ib,
            id: ibId,
            amount: jsonString(ib['available_rebate']),
          ),
        for (final row in ibmWallets)
          if (jsonString(row['reference_link_id']).isNotEmpty &&
              (jsonStringOrNull(row['currency']) ?? 'USD').toUpperCase() ==
                  'USD')
            WithdrawalSource(
              kind: WithdrawalSourceKind.ibmWallet,
              id: jsonString(row['reference_link_id']),
              amount: jsonString(row['balance']),
            ),
      ],
      savedMethods: jsonMapList(json['userWithdrawalMethods'])
          .map(UserWithdrawalMethod.fromJson)
          .where((method) => method.isApproved)
          .toList(growable: false),
      clientNoteEnabled: jsonBool(json['client_note_enabled']),
    );
  }
}
