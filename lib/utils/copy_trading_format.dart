import 'package:intl/intl.dart';

/// Number formats shared by the copy trading screens.
class CopyTradingFormat {
  const CopyTradingFormat._();

  /// Up to 2 decimals, trailing zeros dropped: 12.5 → `12.5`, 15 → `15`.
  static String number(num value) {
    final fixed = value.toStringAsFixed(2);
    return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  /// 12.5 → `12.5%`.
  static String pct(num value) => '${number(value)}%';

  static bool isCentCurrency(String currency) =>
      currency.trim().toUpperCase() == 'USC';

  static String symbol(String currency) =>
      isCentCurrency(currency) ? '¢' : r'$';

  /// `$1,234.50` on USD accounts, `¢1,234.50` on cent (USC) accounts.
  static String money(num value, {String currency = 'USD', int decimals = 2}) {
    final formatted = NumberFormat.currency(
      symbol: symbol(currency),
      decimalDigits: decimals,
    ).format(value.abs());
    return value < 0 ? '-$formatted' : formatted;
  }

  /// Signed P&L: `+$5.00` / `-¢5.00`.
  static String signedMoney(num value, {String currency = 'USD'}) =>
      '${value >= 0 ? '+' : ''}${money(value, currency: currency)}';
}
