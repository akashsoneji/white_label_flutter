import 'finance_v2_json.dart';

/// A saved payout method from
/// GET /withdrawal/withdrawal-method/{slug} (data.userWithdrawalMethods).
class UserWithdrawalMethod {
  /// Sent as withdrawal_method_id / to_account. The numeric [id] is not.
  final String withdrawalSlug;
  final String id;

  /// bank | upi | crypto | card | local.
  final String withdrawalMethod;
  final String holderName;
  final String upiAddress;
  final String bankAccountNo;
  final String bankName;
  final String cryptoAddress;
  final String cardBrand;
  final String cardLast4;
  final String status;

  const UserWithdrawalMethod({
    required this.withdrawalSlug,
    this.id = '',
    this.withdrawalMethod = '',
    this.holderName = '',
    this.upiAddress = '',
    this.bankAccountNo = '',
    this.bankName = '',
    this.cryptoAddress = '',
    this.cardBrand = '',
    this.cardLast4 = '',
    this.status = '',
  });

  factory UserWithdrawalMethod.fromJson(Map<String, dynamic> json) {
    return UserWithdrawalMethod(
      withdrawalSlug: jsonString(json['withdrawal_slug']),
      id: jsonString(json['id']),
      withdrawalMethod: jsonString(json['withdrawal_method']),
      holderName: jsonString(json['holder_name']),
      upiAddress: jsonString(json['upi_address']),
      bankAccountNo: jsonString(json['bank_account_no']),
      bankName: jsonString(json['bank_name']),
      cryptoAddress: jsonString(json['crypto_address']),
      cardBrand: jsonString(json['card_brand']),
      cardLast4: jsonString(json['card_last4']),
      status: jsonString(json['status']),
    );
  }

  /// The endpoint sends approved methods only, so a row without a status
  /// counts as approved.
  bool get isApproved {
    final normalized = status.toLowerCase();
    return normalized.isEmpty || normalized == 'approved' || normalized == '1';
  }

  /// Bank name and account number, UPI address, crypto address, or card
  /// brand and last 4; else the holder name. Empty when there is nothing to
  /// show, so the caller can fall back to the type label.
  String get displayLabel {
    if (bankAccountNo.isNotEmpty) {
      return bankName.isEmpty ? bankAccountNo : '$bankName ($bankAccountNo)';
    }
    if (upiAddress.isNotEmpty) return upiAddress;
    if (cryptoAddress.isNotEmpty) return cryptoAddress;
    if (cardLast4.isNotEmpty) return '$cardBrand •••• $cardLast4'.trim();
    return holderName;
  }
}
