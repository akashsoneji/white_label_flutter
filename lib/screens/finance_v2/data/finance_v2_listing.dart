import 'finance_v2_grouping.dart';
import 'models/finance_channel.dart';
import 'models/finance_v2_json.dart';
import 'models/payment_type_option.dart';

/// Pure rules of the single-page deposit and withdrawal (TSK-0257): what the
/// options list shows for one POST /finance/channels answer.

const String reasonCurrencyNotSupported = 'CURRENCY_NOT_SUPPORTED';
const String reasonAmountBelowMin = 'AMOUNT_BELOW_MIN';
const String reasonAmountAboveMax = 'AMOUNT_ABOVE_MAX';
const String _usd = 'USD';

/// Type chips are shown from this many listed options on.
const int financeV2ChipThreshold = 4;

/// The cards of one channels answer, as the page lists them.
class ChannelListing {
  /// Eligible cards, cards in another currency (shown with the reason) and
  /// cards a submit failed on.
  final List<FinanceChannel> open;

  /// Cards whose own verification_req is set. They go to the "Verification
  /// required" section and are never counted, filtered or auto-selected.
  final List<FinanceChannel> locked;

  const ChannelListing({
    this.open = const <FinanceChannel>[],
    this.locked = const <FinanceChannel>[],
  });

  factory ChannelListing.of(
    List<FinanceChannel> channels, {
    Set<String> failedSlugs = const <String>{},
  }) {
    final open = <FinanceChannel>[];
    final locked = <FinanceChannel>[];
    for (final channel in channels) {
      if (channel.verificationReq) {
        locked.add(channel);
      } else if (channel.eligible ||
          _reasonIs(channel, reasonCurrencyNotSupported) ||
          failedSlugs.contains(channel.slug)) {
        open.add(channel);
      }
    }
    return ChannelListing(
      open: List<FinanceChannel>.unmodifiable(open),
      locked: List<FinanceChannel>.unmodifiable(locked),
    );
  }
}

/// One payment type chip with the number of listed options of that type.
class ChannelChip {
  final String type;
  final int count;

  const ChannelChip({required this.type, required this.count});
}

/// The type chips for [open], in tile order. Empty below
/// [financeV2ChipThreshold] options.
List<ChannelChip> channelChips(List<FinanceChannel> open) {
  if (open.length < financeV2ChipThreshold) return const <ChannelChip>[];
  final counts = <String, int>{};
  for (final channel in open) {
    counts.update(
      financeV2TypeOf(channel.paymentType),
      (count) => count + 1,
      ifAbsent: () => 1,
    );
  }
  return <ChannelChip>[
    for (final type in financeV2TypeOrder)
      if (counts[type] != null) ChannelChip(type: type, count: counts[type]!),
  ];
}

/// The amount closest to the typed one that some option takes.
class NearestAmount {
  final double amount;
  final String currency;

  const NearestAmount({required this.amount, required this.currency});
}

/// When no option takes the amount: the smallest minimum of the cards that
/// found it too small, else the largest maximum of the cards that found it
/// too large. [local] reads the local limits (the amount was typed in the
/// local currency). Null when no card sent a usable limit.
NearestAmount? nearestAmount(
  List<FinanceChannel> channels, {
  required bool local,
}) {
  NearestAmount? best;
  for (final channel in channels) {
    final limits = channel.limits;
    if (channel.verificationReq || limits == null) continue;
    if (!_reasonIs(channel, reasonAmountBelowMin)) continue;
    final min = limits.minIn(local: local);
    if (min <= 0 || (best != null && min >= best.amount)) continue;
    best = NearestAmount(
      amount: min,
      currency: limits.currencyIn(local: local),
    );
  }
  if (best != null) return best;

  for (final channel in channels) {
    final limits = channel.limits;
    if (channel.verificationReq || limits == null) continue;
    if (!_reasonIs(channel, reasonAmountAboveMax)) continue;
    final max = limits.maxIn(local: local);
    if (max <= 0 || (best != null && max <= best.amount)) continue;
    best = NearestAmount(
      amount: max,
      currency: limits.currencyIn(local: local),
    );
  }
  return best;
}

/// The local amount against its USD value, from the server figures of the
/// cards that convert.
class ConversionLine {
  final String localCurrency;
  final double localMin;
  final double localMax;
  final double usdMin;
  final double usdMax;

  /// The server rate text; set only for one exact pair.
  final String rateLine;

  const ConversionLine({
    required this.localCurrency,
    required this.localMin,
    required this.localMax,
    required this.usdMin,
    required this.usdMax,
    this.rateLine = '',
  });

  bool get isRange => localMin != localMax || usdMin != usdMax;
}

/// The conversion of [picked], or the range over the selectable [cards]
/// when nothing is picked. A deposit converts net_local against pay_usd, a
/// withdrawal gross_local against amount_usd. Null when no card converts.
ConversionLine? conversionLineOf(
  List<FinanceChannel> cards, {
  FinanceChannel? picked,
  required bool isDeposit,
}) {
  final quotes =
      (picked != null
              ? <FinanceChannel>[picked]
              : cards.where((card) => card.isSelectable))
          .map(_convertingQuote)
          .whereType<ChannelQuote>()
          .toList();
  if (quotes.isEmpty) return null;

  final currency = quotes.first.currency;
  final same = quotes.where((quote) => quote.currency == currency).toList();
  final locals =
      same
          .map(
            (quote) =>
                jsonDouble(isDeposit ? quote.netLocal : quote.grossLocal),
          )
          .toList();
  final usds =
      same
          .map(
            (quote) => jsonDouble(isDeposit ? quote.payUsd : quote.amountUsd),
          )
          .toList();
  locals.sort();
  usds.sort();
  return ConversionLine(
    localCurrency: currency,
    localMin: locals.first,
    localMax: locals.last,
    usdMin: usds.first,
    usdMax: usds.last,
    rateLine: same.length == 1 ? same.first.rateLine : '',
  );
}

ChannelQuote? _convertingQuote(FinanceChannel channel) {
  final quote = channel.quote;
  return quote != null && quote.converts && quote.currency.isNotEmpty
      ? quote
      : null;
}

/// All amount currencies of the payment types: the client's own currencies
/// first, USD last. Only USD means there is no choice to offer.
List<String> amountCurrencyOrder(Iterable<PaymentTypeOption> types) {
  final own = <String>[];
  for (final type in types) {
    for (final raw in type.amountCurrencies) {
      final code = raw.trim().toUpperCase();
      if (code.isEmpty || code == _usd || own.contains(code)) continue;
      own.add(code);
    }
  }
  return List<String>.unmodifiable(<String>[...own, _usd]);
}

/// The method slug withdrawal-method/{slug} is asked with when the page
/// opens: the first row that is not locked and not local, a local row only
/// when nothing else is open. Null when every row is locked.
String? withdrawalSourcesSlug(List<PaymentTypeOption> rows) {
  PaymentTypeOption? local;
  for (final row in rows) {
    if (row.methodSlug.isEmpty || row.locked) continue;
    if (resolveWithdrawalType(row.methodName) != 'local') return row.methodSlug;
    local ??= row;
  }
  return local?.methodSlug;
}

/// The method slug withdrawal-method/{slug} is asked with once [channel] is
/// picked: the card's own slug, unless the row of that slug is of another
/// type; then the row named after the card's payment type, else the first
/// row of that type.
String withdrawalSlugForChannel(
  List<PaymentTypeOption> rows,
  FinanceChannel channel,
) {
  final type = financeV2TypeOf(channel.paymentType);
  final rawType = channel.paymentType.trim().toLowerCase();
  PaymentTypeOption? named;
  PaymentTypeOption? ofType;
  for (final row in rows) {
    if (row.methodSlug.isEmpty) continue;
    if (row.methodSlug == channel.slug) {
      if (resolveWithdrawalType(row.methodName) == type) return channel.slug;
    }
    final rowType = resolveWithdrawalType(row.methodName);
    if (named == null && row.methodName.trim().toLowerCase() == rawType) {
      named = row;
    }
    if (ofType == null && rowType == type) ofType = row;
  }
  return (named ?? ofType)?.methodSlug ?? channel.slug;
}

bool _reasonIs(FinanceChannel channel, String code) =>
    channel.reasonCode.trim().toUpperCase() == code;
