import 'package:get/get.dart';

import 'package:crm_app/services/language_service.dart';

import '../../data/finance_v2_grouping.dart';
import '../../data/finance_v2_listing.dart';
import '../../data/finance_v2_repository.dart';
import '../../data/finance_v2_result.dart';
import '../../data/models/deposit_submit_result.dart';
import '../../data/models/finance_channel.dart';
import '../../data/models/finance_v2_failure.dart';
import '../../data/models/payment_type_option.dart';
import '../shared/finance_v2_accounts.dart';
import '../shared/finance_v2_format.dart';
import '../widgets/finance_account_option.dart';
import 'deposit_flow_action.dart';

const String _usd = 'USD';
const String _amountField = 'amount';

/// The amount as it is sent: trimmed, `.5` becomes `0.5` and `100.` becomes
/// `100`.
String normalizeDepositAmount(String raw) {
  var amount = raw.trim();
  if (amount.startsWith('.')) amount = '0$amount';
  while (amount.endsWith('.')) {
    amount = amount.substring(0, amount.length - 1);
  }
  return amount;
}

/// The account, amount and currency a deposit was started with.
class DepositSubmitSnapshot {
  final String accountId;
  final String amount;
  final String currency;

  const DepositSubmitSnapshot({
    required this.accountId,
    required this.amount,
    required this.currency,
  });
}

/// State of the single deposit page (TSK-0257): the account and amount, the
/// options of one POST /finance/channels call with payment_type "all", and
/// the submit of online (redirect) options.
///
/// The options are asked for only when the client presses Next; changing the
/// account, amount or currency hides them again. The controller never
/// navigates: [next], [continueDeposit] and [confirmNewQuote] return a
/// [DepositFlowAction] the screen acts on.
class DepositAmountController extends GetxController {
  DepositAmountController({
    required FinanceV2Repository repository,
    this.initialPaymentType = '',
    this.preselectedAccountId = '',
    Future<List<FinanceAccountOption>> Function()? accountsLoader,
    String Function(String key)? translate,
  }) : _repository = repository,
       _loadAccounts = accountsLoader ?? loadFinanceV2Accounts,
       _translate = translate ?? TranslationUtils.tr;

  final FinanceV2Repository _repository;
  final Future<List<FinanceAccountOption>> Function() _loadAccounts;
  final String Function(String key) _translate;

  /// Type the page was opened for (crypto, bank ...); its chip is preset.
  /// Empty shows every option.
  final String initialPaymentType;
  final String preselectedAccountId;

  final isLoadingPage = true.obs;

  /// Set when the page cannot be used (no methods, KYC, finance disabled).
  final pageError = RxnString();
  final isFinanceDisabled = false.obs;
  final needsKyc = false.obs;
  final hasNoMethods = false.obs;

  /// GET /finance/payment-types: type labels and amount currencies.
  final paymentTypes = <PaymentTypeOption>[].obs;

  /// The client's own currencies first, USD last.
  final currencies = <String>[_usd].obs;

  final accounts = <FinanceAccountOption>[].obs;
  final isLoadingAccounts = true.obs;
  final selectedAccount = Rxn<FinanceAccountOption>();

  final currency = _usd.obs;
  final amountText = ''.obs;
  final amountError = RxnString();

  /// The last channels answer, locked cards included.
  final channels = <FinanceChannel>[].obs;

  /// True while the options of the current account and amount are shown.
  final hasChannelsAnswer = false.obs;
  final isFetchingChannels = false.obs;
  final channelsError = RxnString();

  /// False when Retry cannot help (FINANCE_DISABLED, too many requests).
  final canRetryChannels = true.obs;
  final selectedChip = RxnString();
  final selectedSlug = RxnString();

  /// Options a submit failed on, with the server's message. They stay in the
  /// list, marked, until the account, amount or currency changes.
  final cardErrors = <String, String>{}.obs;
  final isSubmitting = false.obs;

  /// Set when the channels call answered KYC_REQUIRED.
  final kycRequired = false.obs;

  int _channelsRequest = 0;
  FinanceChannel? _channelAwaitingQuote;
  DepositSubmitSnapshot? _snapshot;

  /// What the last [continueDeposit] froze; null before the first one.
  DepositSubmitSnapshot? get submitSnapshot => _snapshot;

  @override
  void onInit() {
    super.onInit();
    final initial = initialPaymentType.trim();
    if (initial.isNotEmpty) selectedChip.value = financeV2TypeOf(initial);
    load();
  }

  @override
  void onClose() {
    // Drops the answer of a call that is still in flight.
    _channelsRequest++;
    super.onClose();
  }

  bool get hasAmount => (double.tryParse(amountText.value) ?? 0) > 0;

  bool get isLocalCurrency => currency.value.toUpperCase() != _usd;

  /// The typed amount as the header and messages print it.
  String get amountLabel => financeV2Money(
    double.tryParse(normalizeDepositAmount(amountText.value)) ?? 0,
    currency.value,
  );

  ChannelListing get listing =>
      ChannelListing.of(channels, failedSlugs: cardErrors.keys.toSet());

  List<ChannelChip> get chips => channelChips(listing.open);

  /// The open options under the chosen chip.
  List<FinanceChannel> get visibleChannels {
    final open = listing.open;
    final chip = selectedChip.value;
    if (chip == null || !chips.any((item) => item.type == chip)) return open;
    return open
        .where((channel) => financeV2TypeOf(channel.paymentType) == chip)
        .toList(growable: false);
  }

  /// How many options can be picked for this amount.
  int get selectableCount => listing.open.where(isSelectable).length;

  FinanceChannel? get selectedChannel {
    final slug = selectedSlug.value;
    if (slug == null) return null;
    return channels.firstWhereOrNull(
      (channel) => channel.slug == slug && isSelectable(channel),
    );
  }

  /// The amount some option takes, when none takes the typed one.
  NearestAmount? get nearest {
    if (!hasChannelsAnswer.value || selectableCount > 0) return null;
    return nearestAmount(channels, local: isLocalCurrency);
  }

  /// The local amount against USD, for the picked option or the range over
  /// all of them.
  ConversionLine? get conversion {
    if (!hasChannelsAnswer.value) return null;
    return conversionLineOf(
      listing.open.where(isSelectable).toList(growable: false),
      picked: selectedChannel,
      isDeposit: true,
    );
  }

  bool get canFetch =>
      selectedAccount.value != null &&
      hasAmount &&
      !isFetchingChannels.value &&
      !isSubmitting.value;

  bool get canContinue =>
      hasChannelsAnswer.value &&
      selectedAccount.value != null &&
      hasAmount &&
      selectedChannel != null &&
      !isFetchingChannels.value &&
      !isSubmitting.value;

  /// A card that needs verification is never picked here: it has its own
  /// section with a Verify button.
  bool isSelectable(FinanceChannel channel) =>
      channel.isSelectable &&
      !channel.verificationReq &&
      !cardErrors.containsKey(channel.slug);

  bool hasFailed(FinanceChannel channel) =>
      cardErrors.containsKey(channel.slug);

  /// The text on a card that cannot be picked.
  String reasonFor(FinanceChannel channel) =>
      cardErrors[channel.slug] ?? channel.reason;

  String typeLabel(String type) =>
      financeV2TypeLabel(type, paymentTypes, translate: _translate);

  Future<void> load() async {
    isLoadingPage.value = true;
    pageError.value = null;
    isFinanceDisabled.value = false;
    needsKyc.value = false;
    hasNoMethods.value = false;

    final accountsFuture = loadAccounts();
    final rowsFuture = _repository.getDepositRows();
    final typesFuture = _repository.getPaymentTypes(
      FinanceV2Repository.typeDeposit,
    );
    final rows = await rowsFuture;
    final types = await typesFuture;
    await accountsFuture;
    if (isClosed) return;

    final failure = rows.failureOrNull ?? _blockingFailure(types);
    if (failure != null) {
      pageError.value = failure.message;
      isFinanceDisabled.value =
          failure.kind == FinanceV2FailureKind.financeDisabled;
      needsKyc.value = failure.kind == FinanceV2FailureKind.kycRequired;
      isLoadingPage.value = false;
      return;
    }
    if ((rows.valueOrNull ?? const <PaymentTypeOption>[]).isEmpty) {
      pageError.value = _translate('fv2_no_deposit_methods');
      hasNoMethods.value = true;
      isLoadingPage.value = false;
      return;
    }

    // Payment types only add labels and currencies: without them the amount
    // is typed in USD.
    final typeList = types.valueOrNull ?? const <PaymentTypeOption>[];
    paymentTypes.assignAll(typeList);
    currencies.assignAll(amountCurrencyOrder(typeList));
    currency.value = currencies.first;
    isLoadingPage.value = false;
  }

  Future<void> loadAccounts() async {
    isLoadingAccounts.value = true;
    List<FinanceAccountOption> loaded;
    try {
      loaded = await _loadAccounts();
    } catch (_) {
      // The picker then shows its empty state.
      loaded = const <FinanceAccountOption>[];
    }
    if (isClosed) return;

    accounts.assignAll(loaded);
    final current = selectedAccount.value;
    selectedAccount.value =
        loaded.firstWhereOrNull(
          (account) => account.id == (current?.id ?? preselectedAccountId),
        ) ??
        loaded.firstOrNull;
    isLoadingAccounts.value = false;
  }

  void selectAccount(FinanceAccountOption account) {
    if (isSubmitting.value || account.id == selectedAccount.value?.id) return;
    selectedAccount.value = account;
    _hideOptions();
  }

  void onAmountChanged(String value) {
    final text = value.trim();
    if (text == amountText.value) return;
    amountText.value = text;
    amountError.value = null;
    _hideOptions();
  }

  void selectCurrency(String value) {
    if (isSubmitting.value || value == currency.value) return;
    currency.value = value;
    amountError.value = null;
    _hideOptions();
  }

  /// Null shows every type.
  void selectChip(String? type) {
    if (isSubmitting.value) return;
    selectedChip.value = type;
    final picked = selectedChannel;
    if (picked != null && !visibleChannels.contains(picked)) {
      selectedSlug.value = null;
    }
  }

  void selectChannel(String slug) {
    if (isSubmitting.value) return;
    final channel = channels.firstWhereOrNull((item) => item.slug == slug);
    if (channel == null || !isSelectable(channel)) return;
    selectedSlug.value = slug;
  }

  /// Puts the [nearest] amount into the field and hides the options; the
  /// screen writes the returned text into the field, then calls
  /// [fetchChannels]. Null when there is no such amount.
  String? applyNearestAmount() {
    final best = nearest;
    if (best == null) return null;
    final code = best.currency.toUpperCase();
    if (currencies.contains(code)) currency.value = code;
    final text = financeV2AmountInput(best.amount);
    amountText.value = text;
    amountError.value = null;
    _hideOptions();
    return text;
  }

  /// The call-to-action. Asks for the options until they are shown, then
  /// continues with the picked one.
  Future<DepositFlowAction> next() async {
    if (selectedAccount.value == null || isSubmitting.value) {
      return const DepositFlowNone();
    }
    if (!hasAmount) {
      amountError.value = _translate('deposit_validation_amount');
      return const DepositFlowNone();
    }
    if (!hasChannelsAnswer.value) {
      await fetchChannels();
      return const DepositFlowNone();
    }
    return continueDeposit();
  }

  /// Asks for the options of the typed amount. Called by Next, by Retry and
  /// whenever a quote must be refreshed.
  Future<void> fetchChannels() async {
    if (!hasAmount) return;
    final request = ++_channelsRequest;
    isFetchingChannels.value = true;
    channelsError.value = null;
    canRetryChannels.value = true;
    amountError.value = null;

    final result = await _repository.getChannels(
      type: FinanceV2Repository.typeDeposit,
      amount: normalizeDepositAmount(amountText.value),
      amountCurrency: currency.value,
    );
    if (request != _channelsRequest || isClosed) return;

    isFetchingChannels.value = false;
    switch (result) {
      case FinanceV2Ok<List<FinanceChannel>>(:final value):
        channels.assignAll(value);
        hasChannelsAnswer.value = true;
        _selectEligible();
      case FinanceV2Err<List<FinanceChannel>>(:final failure):
        channels.clear();
        selectedSlug.value = null;
        hasChannelsAnswer.value = false;
        _onChannelsFailure(failure);
    }
  }

  /// Continues with the picked option. Sends nothing when the quote is stale.
  ///
  /// The account, amount and currency are frozen into [submitSnapshot] here,
  /// so a resend or the details screen cannot pick up a later edit.
  Future<DepositFlowAction> continueDeposit() async {
    final channel = selectedChannel;
    final quote = channel?.quote;
    final account = selectedAccount.value;
    if (!canContinue || channel == null || quote == null || account == null) {
      return const DepositFlowNone();
    }
    _snapshot = DepositSubmitSnapshot(
      accountId: account.id,
      amount: normalizeDepositAmount(amountText.value),
      currency: currency.value,
    );

    if (quote.isExpired) {
      await fetchChannels();
      return const DepositFlowRatesUpdated();
    }
    if (!channel.submitsDirectly) {
      return DepositFlowOpenDetails(channel: channel, quote: quote);
    }
    return _submit(channel, quote, isFirstAttempt: true);
  }

  /// Sends the deposit again with the quote the client accepted in the
  /// quote-changed sheet. A second QUOTE_CHANGED only reloads the options,
  /// and so does a quote that ran out while the sheet was open.
  Future<DepositFlowAction> confirmNewQuote(ChannelQuote quote) async {
    final channel = _channelAwaitingQuote;
    _channelAwaitingQuote = null;
    if (channel == null) return const DepositFlowNone();
    if (quote.isExpired) {
      await fetchChannels();
      return const DepositFlowRatesUpdated();
    }
    return _submit(channel, quote, isFirstAttempt: false);
  }

  /// The quote-changed sheet was cancelled: show fresh options.
  Future<void> dismissQuoteChange() async {
    _channelAwaitingQuote = null;
    await fetchChannels();
  }

  void _hideOptions() {
    // A running call answers for values that are gone.
    _channelsRequest++;
    isFetchingChannels.value = false;
    hasChannelsAnswer.value = false;
    channelsError.value = null;
    canRetryChannels.value = true;
    channels.clear();
    cardErrors.clear();
    selectedSlug.value = null;
  }

  /// Keeps the current option when it can still be picked; otherwise picks
  /// the only one there is, and nothing when there are several.
  void _selectEligible() {
    if (selectedChannel != null) return;
    final selectable = listing.open.where(isSelectable).toList();
    selectedSlug.value = selectable.length == 1 ? selectable.single.slug : null;
  }

  FinanceV2Failure? _blockingFailure(
    FinanceV2Result<List<PaymentTypeOption>> types,
  ) {
    final failure = types.failureOrNull;
    if (failure == null) return null;
    final blocks =
        failure.kind == FinanceV2FailureKind.financeDisabled ||
        failure.kind == FinanceV2FailureKind.kycRequired;
    return blocks ? failure : null;
  }

  void _onChannelsFailure(FinanceV2Failure failure) {
    switch (failure.kind) {
      case FinanceV2FailureKind.kycRequired:
        channelsError.value = failure.message;
        kycRequired.value = true;
      case FinanceV2FailureKind.financeDisabled:
      case FinanceV2FailureKind.tooManyRequests:
        // Next stays enabled, so the client can try again later.
        channelsError.value = failure.message;
        canRetryChannels.value = false;
      case FinanceV2FailureKind.amountError:
        amountError.value = _amountMessage(failure);
      case FinanceV2FailureKind.quoteChanged:
      case FinanceV2FailureKind.fieldError:
      case FinanceV2FailureKind.addressError:
      case FinanceV2FailureKind.otpInvalid:
      case FinanceV2FailureKind.other:
        channelsError.value = failure.message;
    }
  }

  String _amountMessage(FinanceV2Failure failure) {
    final own = failure.messageFor(_amountField);
    if (own != null && own.isNotEmpty) return own;
    if (failure.message.isNotEmpty) return failure.message;
    return failure.fieldErrors.values.firstOrNull ?? '';
  }

  Future<DepositFlowAction> _submit(
    FinanceChannel channel,
    ChannelQuote quote, {
    required bool isFirstAttempt,
  }) async {
    final snapshot = _snapshot;
    if (snapshot == null) return const DepositFlowNone();

    isSubmitting.value = true;
    final result = await _repository.submitDeposit(
      channel.depositApi,
      gatewayMethodId: channel.slug,
      mt5AccountId: snapshot.accountId,
      amount: snapshot.amount,
      amountCurrency: snapshot.currency,
      quoteId: quote.quoteId,
    );
    if (isClosed) return const DepositFlowNone();
    isSubmitting.value = false;

    switch (result) {
      case FinanceV2Ok<DepositSubmitResult>(:final value, :final message):
        return switch (value.nextStep) {
          DepositNextStep.redirect => DepositFlowRedirect(value),
          DepositNextStep.details => DepositFlowShowDetails(
            channel: channel,
            quote: quote,
            result: value,
          ),
          DepositNextStep.created => DepositFlowCreated(message),
        };
      case FinanceV2Err<DepositSubmitResult>(:final failure):
        return _onSubmitFailure(
          channel,
          quote,
          failure,
          isFirstAttempt: isFirstAttempt,
        );
    }
  }

  Future<DepositFlowAction> _onSubmitFailure(
    FinanceChannel channel,
    ChannelQuote quote,
    FinanceV2Failure failure, {
    required bool isFirstAttempt,
  }) async {
    switch (failure.kind) {
      case FinanceV2FailureKind.kycRequired:
        return const DepositFlowKyc();
      case FinanceV2FailureKind.quoteChanged:
        final newQuote = failure.newQuote;
        if (isFirstAttempt && newQuote != null) {
          _channelAwaitingQuote = channel;
          return DepositFlowQuoteChanged(
            newQuote: newQuote,
            oldYouGet: quote.youGet,
          );
        }
        await fetchChannels();
        return const DepositFlowRatesUpdated();
      case FinanceV2FailureKind.financeDisabled:
      case FinanceV2FailureKind.tooManyRequests:
        return DepositFlowMessage(failure.message);
      case FinanceV2FailureKind.amountError:
        // fetchChannels bumps the counter once when it runs; any other value
        // means the amount or currency changed and the message is stale.
        final expectedRequest =
            hasAmount ? _channelsRequest + 1 : _channelsRequest;
        await fetchChannels();
        if (!isClosed && expectedRequest == _channelsRequest) {
          amountError.value = _amountMessage(failure);
        }
        return const DepositFlowNone();
      case FinanceV2FailureKind.fieldError:
      case FinanceV2FailureKind.addressError:
      case FinanceV2FailureKind.otpInvalid:
      case FinanceV2FailureKind.other:
        // The option goes back to the list, marked; the amount and account
        // stay as they are.
        cardErrors[channel.slug] = failure.message;
        selectedSlug.value = null;
        _selectEligible();
        // The card note alone is easy to miss after tapping the button.
        return DepositFlowMessage(failure.message);
    }
  }
}
