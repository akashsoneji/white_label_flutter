import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import 'package:crm_app/services/language_service.dart';

import '../../data/finance_v2_grouping.dart';
import '../../data/finance_v2_listing.dart';
import '../../data/models/finance_channel.dart';
import '../../data/models/payment_type_option.dart';

/// Number and label formatting shared by the single-page deposit and
/// withdrawal (TSK-0257). Figures come from the server; this only prints them.

final NumberFormat _money = NumberFormat('#,##0.00', 'en_US');
final NumberFormat _limit = NumberFormat('#,##0.##', 'en_US');

/// "9,700.00 INR".
String financeV2Money(double amount, String currency) =>
    '${_money.format(amount)} $currency'.trim();

/// A limit as the web prints it: "97", "95.1", "9,510.4".
String financeV2LimitNumber(double amount) => _limit.format(amount);

/// The amount as it goes into the amount field: no grouping, no trailing
/// zeros ("10", "97.5").
String financeV2AmountInput(double amount) {
  final fixed = amount.toStringAsFixed(2);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// The sign of [currency] ("₹", "$"), or null when it has none of its own.
String? financeV2CurrencySign(String currency) {
  final code = currency.trim().toUpperCase();
  if (code.isEmpty) return null;
  final sign =
      NumberFormat.simpleCurrency(locale: 'en_US', name: code).currencySymbol;
  return sign.isEmpty || sign.toUpperCase() == code ? null : sign;
}

/// "9,700.00 INR = 100.00 USD (1 USD = 97 INR)" for one option, or
/// "9,700.00 INR ≈ 100.00 – 102.00 USD, depending on the option" for the
/// range over all options.
String financeV2ConversionText(ConversionLine line) {
  String range(double min, double max, String currency) =>
      min == max
          ? financeV2Money(min, currency)
          : '${_money.format(min)} – ${financeV2Money(max, currency)}';

  final local = range(line.localMin, line.localMax, line.localCurrency);
  final usd = range(line.usdMin, line.usdMax, 'USD');
  if (line.isRange) {
    return TranslationUtils.trArgs('fv2_conversion_range', <String, String>{
      'local': local,
      'usd': usd,
    });
  }
  final exact = TranslationUtils.trArgs(
    'fv2_conversion_exact',
    <String, String>{'local': local, 'usd': usd},
  );
  return line.rateLine.isEmpty ? exact : '$exact (${line.rateLine})';
}

/// "From 97 INR" or "95.1 – 9,510.4 INR"; null without limits. [local] reads
/// the local limits when the card sent them.
String? financeV2LimitsText(ChannelLimits? limits, {required bool local}) {
  if (limits == null) return null;
  final useLocal = local && limits.minIn(local: true) > 0;
  final min = limits.minIn(local: useLocal);
  final max = limits.maxIn(local: useLocal);
  final currency = limits.currencyIn(local: useLocal);
  if (min <= 0 && max <= 0) return null;
  if (max <= 0) {
    return TranslationUtils.trArgs('fv2_limit_from', <String, String>{
      'amount': '${financeV2LimitNumber(min)} $currency',
    });
  }
  return '${financeV2LimitNumber(min)} – '
      '${financeV2LimitNumber(max)} $currency';
}

/// "5 min (up to 15 min)"; null when the card sent neither label.
String? financeV2ProcessingText(FinanceChannel channel) {
  final average = channel.averageLabel.trim();
  final upto = channel.uptoLabel.trim();
  if (average.isNotEmpty && upto.isNotEmpty && average != upto) {
    return TranslationUtils.trArgs(
      'fv2_processing_time_value',
      <String, String>{'average': average, 'upto': upto},
    );
  }
  if (average.isNotEmpty) return average;
  if (upto.isNotEmpty) {
    return TranslationUtils.trArgs('fv2_processing_up_to', <String, String>{
      'upto': upto,
    });
  }
  return null;
}

/// Name of a payment type: the server label from payment-types, else the
/// app's own.
String financeV2TypeLabel(
  String type,
  List<PaymentTypeOption> paymentTypes, {
  String Function(String key) translate = TranslationUtils.tr,
}) {
  final known = financeV2TypeOf(type);
  for (final option in paymentTypes) {
    if (financeV2TypeOf(option.paymentType) == known &&
        option.label.isNotEmpty) {
      return option.label;
    }
  }
  return translate('fv2_type_$known');
}

IconData financeV2TypeIcon(String type) {
  return switch (financeV2TypeOf(type)) {
    'crypto' => Icons.currency_bitcoin_rounded,
    'bank' => Icons.account_balance_outlined,
    'upi' => Icons.qr_code_2_rounded,
    'card' => Icons.credit_card_rounded,
    _ => Icons.storefront_outlined,
  };
}
