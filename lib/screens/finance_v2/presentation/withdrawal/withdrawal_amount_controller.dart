import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:crm_app/services/language_service.dart';

import '../../data/finance_v2_grouping.dart';
import '../../data/finance_v2_listing.dart';
import '../../data/finance_v2_repository.dart';
import '../../data/finance_v2_result.dart';
import '../../data/models/finance_channel.dart';
import '../../data/models/finance_v2_failure.dart';
import '../../data/models/payment_type_option.dart';
import '../../data/models/user_withdrawal_method.dart';
import '../../data/models/withdrawal_otp_sent.dart';
import '../../data/models/withdrawal_sources.dart';
import '../shared/finance_v2_accounts.dart';
import '../shared/finance_v2_format.dart';
import '../widgets/finance_account_option.dart';

/// Result of a step of the withdrawal submit; the screen navigates and shows
/// toasts from it, the controller only updates its state.
enum WithdrawalOutcome {
  success,

  /// The form or the code is not complete; the message is on the field.
  invalid,

  /// The quote was too old (or changed twice): the options were loaded again
  /// and nothing was sent.
  quoteRefreshed,
  kycRequired,

  /// The server sent a new quote, kept in
  /// [WithdrawalAmountController.changedQuote], to confirm once.
  quoteChanged,
  financeDisabled,

  /// The message is under the amount.
  amountError,

  /// The message is under the crypto address.
  addressError,

  /// Wrong code: the OTP sheet stays open with the message.
  otpInvalid,

  /// The picked option was refused; it stays in the list, marked.
  channelRejected,

  /// The code could not be resent; the message is in
  /// [WithdrawalAmountController.otpSendError].
  otpSendFailed,

  /// The submit got no business answer (no network, timeout, server error):
  /// nothing changed, the message is in
  /// [WithdrawalAmountController.submitError].
  submitFailed,
}

/// State of the single withdrawal page (TSK-0257): where the money comes
/// from and how much, the options of one POST /finance/channels call with
/// payment_type "all", where the money goes, then the code and the submit.
///
/// The "Withdraw from" sources and the saved payout accounts come from
/// GET /withdrawal/withdrawal-method/{slug}: on open for the first open
/// method, again for the method of the picked option. The options are asked
/// for only on Next; changing the account, amount or currency hides them.
/// The controller never navigates: every submit step answers with a
/// [WithdrawalOutcome].
class WithdrawalAmountController extends GetxController {
  static const String localType = 'local';
  static const String cryptoType = 'crypto';
  static const String defaultCurrency = 'USD';
  static const int otpLength = 6;
  static const int resendDelaySeconds = 60;
  static const int _minAddressLength = 20;
  static const String _amountField = 'amount';

  /// Type the page was opened for (crypto, bank ...); its chip is preset.
  final String initialPaymentType;

  /// Account to preselect, as passed by the screen that opened the flow.
  final String? initialAccountNumber;

  final FinanceV2Repository _repository;
  final Future<List<FinanceAccountOption>> Function() _loadAccounts;
  final List<FinanceAccountOption> Function(WithdrawalSources sources)
  _sourceOptions;
  final String Function(String key) _tr;
  final DateTime Function() _now;

  WithdrawalAmountController({
    this.initialPaymentType = '',
    this.initialAccountNumber,
    FinanceV2Repository? repository,
    Future<List<FinanceAccountOption>> Function()? accountsLoader,
    List<FinanceAccountOption> Function(WithdrawalSources sources)?
    sourceOptions,
    String Function(String key)? translate,
    DateTime Function()? now,
  }) : _repository = repository ?? Get.find<FinanceV2Repository>(),
       _loadAccounts = accountsLoader ?? _loadWithdrawalAccounts,
       _sourceOptions = sourceOptions ?? financeV2SourceOptions,
       _tr = translate ?? TranslationUtils.tr,
       _now = now ?? DateTime.now;

  static Future<List<FinanceAccountOption>> _loadWithdrawalAccounts() {
    return loadFinanceV2Accounts(forWithdrawal: true);
  }

  final TextEditingController amountController = TextEditingController();
  final TextEditingController addressController = TextEditingController();

  final isLoadingPage = true.obs;

  /// Set when the page cannot be used (no methods, KYC, finance disabled).
  final pageError = RxnString();
  final isFinanceDisabled = false.obs;
  final needsKyc = false.obs;
  final hasNoMethods = false.obs;

  /// GET /withdrawal rows: the slug rules and the crypto address rules.
  final rows = <PaymentTypeOption>[].obs;

  /// GET /finance/payment-types: type labels and amount currencies.
  final paymentTypes = <PaymentTypeOption>[].obs;

  /// The client's own currencies first, USD last.
  final currencies = <String>[defaultCurrency].obs;

  final accounts = <FinanceAccountOption>[].obs;
  final selectedAccount = Rxn<FinanceAccountOption>();

  final currency = defaultCurrency.obs;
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

  /// Options a submit was refused on: slug → message. They stay in the list,
  /// marked, until the account, amount or currency changes.
  final rejectedChannels = <String, String>{}.obs;

  /// Set when the channels call answered KYC_REQUIRED.
  final kycRequired = false.obs;

  /// Approved saved payout accounts of the last withdrawal-method answer.
  final savedMethods = <UserWithdrawalMethod>[].obs;

  /// True while withdrawal-method is asked again for the picked option.
  final isLoadingMethods = false.obs;
  final methodsError = RxnString();
  final selectedMethod = Rxn<UserWithdrawalMethod>();

  /// Where a pasted address is allowed: true sends a saved one instead.
  final useSavedAddress = false.obs;
  final payToError = RxnString();
  final selectedNetwork = Rxn<CryptoNetworkOption>();
  final networkError = RxnString();
  final addressText = ''.obs;
  final addressError = RxnString();

  final isSubmitting = false.obs;

  /// True from a successful [prepareSubmit] until [endSubmission]: the OTP
  /// sheet or the new-quote sheet is open.
  final isConfirming = false.obs;

  /// Message of a submit that got no business answer.
  final submitError = RxnString();

  final isSendingOtp = false.obs;
  final otpSendError = RxnString();

  /// Shown when the server refused a new code because one was sent less than
  /// a minute ago; that code still works.
  final otpResendNotice = RxnString();

  /// data.channel of the sendOTP answer: mobile | email.
  final otpChannel = ''.obs;

  /// data.alternate_channel: where the code can be sent instead; empty when
  /// there is no other way.
  final otpAlternateChannel = ''.obs;
  final otpError = RxnString();

  /// Bumped when the typed code must be cleared (wrong OTP).
  final otpClearSignal = 0.obs;
  final resendSeconds = 0.obs;

  /// The quote of a QUOTE_CHANGED answer waiting for the client's yes.
  ChannelQuote? changedQuote;

  /// Message of the successful submit, when the server sent one.
  String successMessage = '';

  Timer? _resendTimer;
  int _channelsRequest = 0;
  int _sourcesRequest = 0;

  /// The method slug the shown sources and saved accounts belong to.
  String? _sourcesSlug;
  WithdrawalSubmission? _submission;

  /// [WithdrawalSubmission.otpKey] the running resend countdown belongs to.
  String? _otpSentKey;

  /// The frozen values of the submit in progress, if any.
  WithdrawalSubmission? get submission => _submission;

  /// True while the form must not change: a code is being asked for or the
  /// withdrawal is being sent.
  bool get isLocked => isConfirming.value || isSubmitting.value;

  /// The typed amount as it is sent: see [normalizeAmount].
  String get amount => normalizeAmount(amountText.value);

  /// Trims [raw], drops a trailing '.', and leading zeros, and gives a bare
  /// fraction its zero: ' 007.50 ' → '7.50', '5.' → '5', '.5' → '0.5'.
  static String normalizeAmount(String raw) {
    var value = raw.trim();
    if (value.endsWith('.')) value = value.substring(0, value.length - 1);
    if (value.isEmpty) return '';
    value = value.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    return value.startsWith('.') ? '0$value' : value;
  }

  bool get hasAmount => _isPositive(amount);

  bool get isLocalCurrency => currency.value.toUpperCase() != defaultCurrency;

  /// The typed amount as the header and messages print it.
  String get amountLabel =>
      financeV2Money(double.tryParse(amount) ?? 0, currency.value);

  ChannelListing get listing =>
      ChannelListing.of(channels, failedSlugs: rejectedChannels.keys.toSet());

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
      isDeposit: false,
    );
  }

  /// A card that needs verification is never picked here: it has its own
  /// section with a Verify button.
  bool isSelectable(FinanceChannel channel) =>
      channel.isSelectable &&
      !channel.verificationReq &&
      !rejectedChannels.containsKey(channel.slug);

  bool hasFailed(FinanceChannel channel) =>
      rejectedChannels.containsKey(channel.slug);

  /// The text on a card that cannot be picked.
  String reasonFor(FinanceChannel channel) =>
      rejectedChannels[channel.slug] ?? channel.reason;

  String typeLabel(String type) =>
      financeV2TypeLabel(type, paymentTypes, translate: _tr);

  /// The type of the picked option (crypto, bank ...), empty when none.
  String get pickedType {
    final channel = selectedChannel;
    return channel == null ? '' : financeV2TypeOf(channel.paymentType);
  }

  /// A local option needs no payout account.
  bool get isLocal => pickedType == localType;

  bool get isCrypto => pickedType == cryptoType;

  /// True when the client may paste a new crypto address instead of picking
  /// a saved one (server flag crypto_skip_otp; the code is still asked).
  bool get canPasteAddress {
    if (!isCrypto) return false;
    return (_pickedRow?.cryptoSkipOtp ?? false) ||
        (_cryptoTypeInfo?.cryptoSkipOtp ?? false);
  }

  List<CryptoNetworkOption> get networks {
    final fromRow = _pickedRow?.allowedCryptoNetworks;
    if (fromRow != null && fromRow.isNotEmpty) return fromRow;
    return _cryptoTypeInfo?.allowedCryptoNetworks ??
        const <CryptoNetworkOption>[];
  }

  /// The saved payout accounts of the picked option's type.
  List<UserWithdrawalMethod> get methods {
    final type = pickedType;
    if (type.isEmpty || type == localType) {
      return const <UserWithdrawalMethod>[];
    }
    return savedMethods
        .where(
          (method) =>
              method.withdrawalSlug.trim().isNotEmpty &&
              method.withdrawalMethod.trim().isNotEmpty &&
              financeV2TypeOf(method.withdrawalMethod) == type,
        )
        .toList(growable: false);
  }

  /// True when the typed address, not a saved account, is what gets sent.
  bool get usesPastedAddress => canPasteAddress && !useSavedAddress.value;

  /// Where the money goes, as the summary and the code sheet show it.
  String get destinationLabel {
    if (selectedChannel == null || isLocal) return '';
    if (usesPastedAddress) return addressText.value.trim();
    final method = selectedMethod.value;
    if (method == null) return '';
    final label = method.displayLabel;
    return label.isNotEmpty ? label : typeLabel(pickedType);
  }

  bool get canFetch =>
      selectedAccount.value != null &&
      hasAmount &&
      !isFetchingChannels.value &&
      !isLocked;

  /// True when "Withdraw" may ask for the code.
  bool get canWithdraw {
    if (!hasChannelsAnswer.value || !canFetch) return false;
    if (isSendingOtp.value || selectedChannel == null) return false;
    if (isLocal) return true;
    if (usesPastedAddress) {
      final hasNetwork = networks.isEmpty || selectedNetwork.value != null;
      return hasNetwork && addressText.value.trim().isNotEmpty;
    }
    return selectedMethod.value != null && !isLoadingMethods.value;
  }

  @override
  void onInit() {
    super.onInit();
    final initial = initialPaymentType.trim();
    if (initial.isNotEmpty) selectedChip.value = financeV2TypeOf(initial);
    load();
  }

  @override
  void onClose() {
    _resendTimer?.cancel();
    // Drops the answers of calls that are still in flight.
    _channelsRequest++;
    _sourcesRequest++;
    amountController.dispose();
    addressController.dispose();
    super.onClose();
  }

  Future<void> load() async {
    isLoadingPage.value = true;
    pageError.value = null;
    isFinanceDisabled.value = false;
    needsKyc.value = false;
    hasNoMethods.value = false;

    final rowsFuture = _repository.getWithdrawalRows();
    final typesFuture = _repository.getPaymentTypes(
      FinanceV2Repository.typeWithdrawal,
    );
    final rowsResult = await rowsFuture;
    final typesResult = await typesFuture;
    if (isClosed) return;

    final failure = rowsResult.failureOrNull ?? _blockingFailure(typesResult);
    if (failure != null) {
      _showPageFailure(failure);
      return;
    }
    final loadedRows = rowsResult.valueOrNull ?? const <PaymentTypeOption>[];
    if (loadedRows.isEmpty) {
      pageError.value = _tr('fv2_no_withdrawal_methods');
      hasNoMethods.value = true;
      isLoadingPage.value = false;
      return;
    }

    // Payment types only add labels, currencies and networks: without them
    // the amount is typed in USD.
    final typeList = typesResult.valueOrNull ?? const <PaymentTypeOption>[];
    rows.assignAll(loadedRows);
    paymentTypes.assignAll(typeList);
    currencies.assignAll(amountCurrencyOrder(typeList));
    currency.value = currencies.first;

    final sourcesFailure = await _loadOpeningSources(
      withdrawalSourcesSlug(loadedRows),
    );
    if (isClosed) return;
    if (sourcesFailure != null) {
      _showPageFailure(sourcesFailure);
      return;
    }
    isLoadingPage.value = false;
  }

  /// Asks withdrawal-method again for the picked option, or for the opening
  /// method when nothing is picked. Called when the client comes back from
  /// adding a payout account; the form is kept.
  Future<void> reloadSources() async {
    final channel = selectedChannel;
    final slug =
        channel != null
            ? withdrawalSlugForChannel(rows, channel)
            : (_sourcesSlug ?? withdrawalSourcesSlug(rows));
    if (slug == null) return;
    await _loadSourcesFor(slug);
  }

  void selectAccount(FinanceAccountOption account) {
    if (isLocked || account.id == selectedAccount.value?.id) return;
    selectedAccount.value = account;
    _hideOptions();
  }

  void selectCurrency(String value) {
    if (isLocked || currency.value == value) return;
    currency.value = value;
    amountError.value = null;
    _hideOptions();
  }

  void onAmountChanged(String value) {
    if (isLocked || value == amountText.value) return;
    amountText.value = value;
    amountError.value = null;
    _hideOptions();
  }

  /// Null shows every type.
  void selectChip(String? type) {
    if (isLocked) return;
    selectedChip.value = type;
    final picked = selectedChannel;
    if (picked != null && !visibleChannels.contains(picked)) {
      selectedSlug.value = null;
    }
  }

  void selectChannel(String slug) {
    if (isLocked || slug == selectedSlug.value) return;
    final channel = channels.firstWhereOrNull((item) => item.slug == slug);
    if (channel == null || !isSelectable(channel)) return;
    selectedSlug.value = slug;
    _onChannelPicked();
  }

  /// Puts the nearest amount some option takes into the field and asks for
  /// the options again.
  Future<void> useNearestAmount() async {
    final best = nearest;
    if (best == null || isLocked) return;
    final code = best.currency.toUpperCase();
    if (currencies.contains(code)) currency.value = code;
    final text = financeV2AmountInput(best.amount);
    amountController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    amountText.value = text;
    amountError.value = null;
    _hideOptions();
    await fetchChannels();
  }

  /// The Next button: checks the account and amount, then asks for the
  /// options.
  Future<void> next() async {
    if (isLocked || selectedAccount.value == null) return;
    if (!_validateAmount()) return;
    await fetchChannels();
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
      type: FinanceV2Repository.typeWithdrawal,
      amount: amount,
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

  void selectMethod(UserWithdrawalMethod method) {
    if (isLocked) return;
    selectedMethod.value = method;
    payToError.value = null;
  }

  /// Switches between a pasted address and a saved one, where the server
  /// allows a pasted address.
  void setUseSavedAddress(bool value) {
    if (isLocked || !canPasteAddress) return;
    useSavedAddress.value = value;
    payToError.value = null;
    networkError.value = null;
    addressError.value = null;
    if (value) _selectDefaultMethod();
  }

  void selectNetwork(CryptoNetworkOption network) {
    if (isLocked) return;
    selectedNetwork.value = network;
    networkError.value = null;
  }

  void onAddressChanged(String value) {
    if (isLocked) return;
    addressText.value = value;
    addressError.value = null;
  }

  void pasteAddress(String value) {
    if (isLocked) return;
    final address = value.trim();
    addressController.text = address;
    onAddressChanged(address);
  }

  /// First step of a submit. Answers [WithdrawalOutcome.success] when the
  /// code may be requested; an expired quote reloads the options instead.
  ///
  /// On success the form is frozen into [submission] and stays locked until
  /// [endSubmission].
  Future<WithdrawalOutcome> prepareSubmit() async {
    if (isLocked || isFetchingChannels.value) return WithdrawalOutcome.invalid;
    if (!_validateForm()) return WithdrawalOutcome.invalid;
    final account = selectedAccount.value;
    final channel = selectedChannel;
    final quote = channel?.quote;
    if (account == null || channel == null || quote == null) {
      return WithdrawalOutcome.invalid;
    }
    if (_isExpired(quote)) {
      await fetchChannels();
      return WithdrawalOutcome.quoteRefreshed;
    }

    final sendsAddress = usesPastedAddress;
    final sendsSavedMethod = !isLocal && !sendsAddress;
    _submission = WithdrawalSubmission(
      accountId: account.id,
      accountLabel: account.label,
      amount: amount,
      currency: currency.value,
      channelSlug: channel.slug,
      channelName: channel.name,
      paymentType: channel.paymentType,
      quote: quote,
      destination: destinationLabel,
      withdrawalSlug:
          sendsSavedMethod ? selectedMethod.value?.withdrawalSlug : null,
      cryptoAddress: sendsAddress ? addressController.text.trim() : null,
      cryptoNetwork: sendsAddress ? selectedNetwork.value?.slug : null,
    );
    changedQuote = null;
    otpError.value = null;
    otpSendError.value = null;
    otpResendNotice.value = null;
    submitError.value = null;
    isConfirming.value = true;
    return WithdrawalOutcome.success;
  }

  /// Unlocks the form and forgets the frozen values. The resend countdown
  /// keeps running, so reopening the sheet for the same account and amount
  /// does not send a second code.
  void endSubmission() {
    _submission = null;
    changedQuote = null;
    if (!isClosed) isConfirming.value = false;
  }

  /// Called before the OTP sheet opens: requests a code unless the one sent
  /// for the same account and amount can still not be resent. A refusal
  /// without a field goes under the amount, a refused address under the
  /// address, and the sheet does not open.
  Future<WithdrawalOutcome> requestOtpOnOpen() {
    final submission = _submission;
    final hasFreshCode =
        submission != null &&
        resendSeconds.value > 0 &&
        _otpSentKey == submission.otpKey;
    if (hasFreshCode) {
      otpSendError.value = null;
      return Future<WithdrawalOutcome>.value(WithdrawalOutcome.success);
    }
    return sendOtp(keepOtpError: true, beforeSheet: true);
  }

  /// Requests the code (GET /withdrawal/sendOTP) for the frozen withdrawal
  /// and starts the resend countdown. [channel] asks for the other way
  /// (mobile | email); [keepOtpError] leaves the message of a wrong code on
  /// the sheet.
  Future<WithdrawalOutcome> sendOtp({
    bool keepOtpError = false,
    String? channel,
    bool beforeSheet = false,
  }) async {
    final submission = _submission;
    if (submission == null) {
      otpSendError.value = '';
      return WithdrawalOutcome.otpSendFailed;
    }
    if (isSendingOtp.value) return WithdrawalOutcome.invalid;

    isSendingOtp.value = true;
    otpSendError.value = null;
    otpResendNotice.value = null;
    if (!keepOtpError) otpError.value = null;

    final result = await _repository.sendWithdrawalOtp(
      mt5AccountId: submission.accountId,
      amount: submission.amount,
      cryptoAddress: submission.cryptoAddress,
      cryptoNetwork: submission.cryptoNetwork,
      channel: channel,
    );
    if (isClosed) return WithdrawalOutcome.invalid;
    isSendingOtp.value = false;

    switch (result) {
      case FinanceV2Ok<WithdrawalOtpSent>(:final value):
        if (value.channel.isNotEmpty) otpChannel.value = value.channel;
        otpAlternateChannel.value = value.alternateChannel;
        _otpSentKey = submission.otpKey;
        _startResendCountdown();
        return WithdrawalOutcome.success;
      case FinanceV2Err<WithdrawalOtpSent>(:final failure):
        if (failure.kind == FinanceV2FailureKind.tooManyRequests) {
          // A code went out less than a minute ago and still works.
          otpResendNotice.value =
              failure.message.isNotEmpty
                  ? failure.message
                  : _tr('fv2_code_already_sent');
          _otpSentKey = submission.otpKey;
          if (resendSeconds.value == 0) _startResendCountdown();
          return beforeSheet
              ? WithdrawalOutcome.success
              : WithdrawalOutcome.invalid;
        }
        return _onSendOtpFailure(failure, beforeSheet: beforeSheet);
    }
  }

  /// Sends the frozen withdrawal with [otp]. [withChangedQuote] resends it
  /// once with the quote of a QUOTE_CHANGED answer. A quote that ran out in
  /// the meantime reloads the options and sends nothing.
  Future<WithdrawalOutcome> submit(
    String otp, {
    bool withChangedQuote = false,
  }) async {
    final code = otp.trim();
    if (code.isEmpty) {
      otpError.value = _tr('kyc_bank_controller_please_enter_otp');
      return WithdrawalOutcome.invalid;
    }
    if (code.length != otpLength) {
      otpError.value = _tr('withdrawal_screen_otp_must_be_six_digits');
      return WithdrawalOutcome.invalid;
    }

    var submission = _submission;
    if (submission == null || isSubmitting.value) {
      return WithdrawalOutcome.invalid;
    }

    if (withChangedQuote) {
      final newQuote = changedQuote;
      if (newQuote == null) return WithdrawalOutcome.invalid;
      changedQuote = null;
      if (_isExpired(newQuote)) return _reloadQuotes();
      submission = submission.withChangedQuote(newQuote);
      _submission = submission;
    }
    if (_isExpired(submission.quote)) return _reloadQuotes();

    isSubmitting.value = true;
    otpError.value = null;
    submitError.value = null;

    final result = await _repository.submitWithdrawal(
      channelSlug: submission.channelSlug,
      paymentType: submission.paymentType,
      mt5AccountId: submission.accountId,
      amount: submission.amount,
      amountCurrency: submission.currency,
      quoteId: submission.quote.quoteId,
      otp: code,
      withdrawalSlug: submission.withdrawalSlug,
      cryptoAddress: submission.cryptoAddress,
      cryptoNetwork: submission.cryptoNetwork,
    );
    if (isClosed) return WithdrawalOutcome.invalid;
    isSubmitting.value = false;

    switch (result) {
      case FinanceV2Ok<String>(:final message):
        successMessage = message;
        endSubmission();
        return WithdrawalOutcome.success;
      case FinanceV2Err<String>(:final failure):
        return _onSubmitFailure(failure, submission);
    }
  }

  /// The client did not accept the new quote: forget it and reload the
  /// options.
  Future<void> declineChangedQuote() {
    endSubmission();
    return fetchChannels();
  }

  Future<WithdrawalOutcome> _reloadQuotes() async {
    endSubmission();
    await fetchChannels();
    return WithdrawalOutcome.quoteRefreshed;
  }

  Future<FinanceV2Failure?> _loadOpeningSources(String? slug) async {
    final request = ++_sourcesRequest;
    if (slug == null) {
      // Every method is locked: the options still list, with Verify, and the
      // client's accounts are read from the usual calls.
      List<FinanceAccountOption> loaded;
      try {
        loaded = await _loadAccounts();
      } catch (_) {
        loaded = const <FinanceAccountOption>[];
      }
      if (isClosed || request != _sourcesRequest) return null;
      _sourcesSlug = null;
      savedMethods.clear();
      _applySources(loaded);
      return null;
    }

    final result = await _repository.getWithdrawalSources(slug);
    if (isClosed || request != _sourcesRequest) return null;
    switch (result) {
      case FinanceV2Ok<WithdrawalSources>(:final value):
        _sourcesSlug = slug;
        savedMethods.assignAll(value.savedMethods);
        _applySources(_sourceOptions(value));
        return null;
      case FinanceV2Err<WithdrawalSources>(:final failure):
        return failure;
    }
  }

  Future<void> _loadSourcesFor(String slug) async {
    final request = ++_sourcesRequest;
    isLoadingMethods.value = true;
    methodsError.value = null;

    final result = await _repository.getWithdrawalSources(slug);
    if (isClosed || request != _sourcesRequest) return;
    isLoadingMethods.value = false;
    switch (result) {
      case FinanceV2Ok<WithdrawalSources>(:final value):
        _sourcesSlug = slug;
        savedMethods.assignAll(value.savedMethods);
        _applySources(_sourceOptions(value));
        _selectDefaultMethod();
      case FinanceV2Err<WithdrawalSources>(:final failure):
        // The sources already shown stay usable.
        methodsError.value = failure.message;
    }
  }

  /// Keeps the chosen source when it is still offered, else the account the
  /// page was opened for, else the first one.
  void _applySources(List<FinanceAccountOption> loaded) {
    accounts.assignAll(loaded);
    final wanted =
        selectedAccount.value?.id ?? initialAccountNumber?.trim() ?? '';
    selectedAccount.value =
        loaded.firstWhereOrNull(
          (account) => account.id == wanted || account.title == wanted,
        ) ??
        loaded.firstOrNull;
  }

  /// The payout part follows the picked option: its saved accounts, and its
  /// network when there is only one.
  void _onChannelPicked() {
    final channel = selectedChannel;
    if (channel == null) return;
    payToError.value = null;
    networkError.value = null;
    addressError.value = null;
    useSavedAddress.value = false;

    final available = networks;
    if (!available.contains(selectedNetwork.value)) {
      selectedNetwork.value = available.length == 1 ? available.single : null;
    }
    _selectDefaultMethod();

    if (isLocal) return;
    final slug = withdrawalSlugForChannel(rows, channel);
    if (slug != _sourcesSlug) unawaited(_loadSourcesFor(slug));
  }

  void _selectDefaultMethod() {
    final list = methods;
    final current = selectedMethod.value?.withdrawalSlug;
    selectedMethod.value =
        list.firstWhereOrNull((method) => method.withdrawalSlug == current) ??
        list.firstOrNull;
    if (selectedMethod.value != null) payToError.value = null;
  }

  void _hideOptions() {
    // A running call answers for values that are gone.
    _channelsRequest++;
    isFetchingChannels.value = false;
    hasChannelsAnswer.value = false;
    channelsError.value = null;
    canRetryChannels.value = true;
    channels.clear();
    rejectedChannels.clear();
    selectedSlug.value = null;
    payToError.value = null;
  }

  /// Keeps the current option when it can still be picked; otherwise picks
  /// the only one there is, and nothing when there are several.
  void _selectEligible() {
    if (selectedChannel != null) return;
    final selectable = listing.open.where(isSelectable).toList();
    selectedSlug.value = selectable.length == 1 ? selectable.single.slug : null;
    _onChannelPicked();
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

  void _showPageFailure(FinanceV2Failure failure) {
    pageError.value = failure.message;
    isFinanceDisabled.value =
        failure.kind == FinanceV2FailureKind.financeDisabled;
    needsKyc.value = failure.kind == FinanceV2FailureKind.kycRequired;
    isLoadingPage.value = false;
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

  WithdrawalOutcome _onSendOtpFailure(
    FinanceV2Failure failure, {
    required bool beforeSheet,
  }) {
    switch (failure.kind) {
      case FinanceV2FailureKind.kycRequired:
        endSubmission();
        return WithdrawalOutcome.kycRequired;
      case FinanceV2FailureKind.financeDisabled:
        endSubmission();
        _showPageFailure(failure);
        return WithdrawalOutcome.financeDisabled;
      case FinanceV2FailureKind.addressError:
        endSubmission();
        _showAddressError(failure);
        return WithdrawalOutcome.addressError;
      case FinanceV2FailureKind.tooManyRequests:
      case FinanceV2FailureKind.quoteChanged:
      case FinanceV2FailureKind.fieldError:
      case FinanceV2FailureKind.amountError:
      case FinanceV2FailureKind.otpInvalid:
      case FinanceV2FailureKind.other:
        if (beforeSheet) {
          // e.g. "Insufficient wallet balance": nothing to type a code for.
          endSubmission();
          amountError.value = _amountMessage(failure);
          return WithdrawalOutcome.amountError;
        }
        otpSendError.value = failure.message;
        return WithdrawalOutcome.otpSendFailed;
    }
  }

  WithdrawalOutcome _onSubmitFailure(
    FinanceV2Failure failure,
    WithdrawalSubmission submission,
  ) {
    switch (failure.kind) {
      case FinanceV2FailureKind.kycRequired:
        endSubmission();
        return WithdrawalOutcome.kycRequired;
      case FinanceV2FailureKind.quoteChanged:
        final newQuote = failure.newQuote;
        // Asked once only: a second change just reloads the options.
        if (submission.quoteWasChanged || newQuote == null) {
          endSubmission();
          unawaited(fetchChannels());
          return WithdrawalOutcome.quoteRefreshed;
        }
        changedQuote = newQuote;
        return WithdrawalOutcome.quoteChanged;
      case FinanceV2FailureKind.financeDisabled:
        endSubmission();
        _showPageFailure(failure);
        return WithdrawalOutcome.financeDisabled;
      case FinanceV2FailureKind.tooManyRequests:
        endSubmission();
        submitError.value = failure.message;
        return WithdrawalOutcome.submitFailed;
      case FinanceV2FailureKind.addressError:
        endSubmission();
        _showAddressError(failure);
        return WithdrawalOutcome.addressError;
      case FinanceV2FailureKind.fieldError:
      case FinanceV2FailureKind.amountError:
        endSubmission();
        unawaited(_refetchWithAmountError(failure));
        return WithdrawalOutcome.amountError;
      case FinanceV2FailureKind.otpInvalid:
        otpError.value = failure.message;
        otpClearSignal.value++;
        return WithdrawalOutcome.otpInvalid;
      case FinanceV2FailureKind.other:
        endSubmission();
        if (!_isBusinessFailure(failure)) {
          submitError.value = failure.message;
          return WithdrawalOutcome.submitFailed;
        }
        // The option goes back to the list, marked; the amount and account
        // stay as they are.
        rejectedChannels[submission.channelSlug] = failure.message;
        selectedSlug.value = null;
        _selectEligible();
        return WithdrawalOutcome.channelRejected;
    }
  }

  /// True when the server itself refused the option. A call that never got
  /// a business answer (no network, timeout, 5xx) carries no error_code, and
  /// must not mark a card.
  static bool _isBusinessFailure(FinanceV2Failure failure) {
    final httpCode = failure.httpCode;
    if (httpCode != null && httpCode >= 500) return false;
    final errorCode = failure.errorCode;
    if (errorCode != null && errorCode.isNotEmpty) return true;
    return httpCode != null && failure.message.isNotEmpty;
  }

  Future<void> _refetchWithAmountError(FinanceV2Failure failure) async {
    // fetchChannels bumps the counter once when it runs; any other value
    // means the amount or currency changed and the message is stale.
    final expectedRequest = hasAmount ? _channelsRequest + 1 : _channelsRequest;
    await fetchChannels();
    if (!isClosed && expectedRequest == _channelsRequest) {
      amountError.value = _amountMessage(failure);
    }
  }

  /// Under the address when one was pasted, else under the payout account.
  void _showAddressError(FinanceV2Failure failure) {
    final own = failure.messageFor(FinanceV2Failure.cryptoAddressField);
    final message = own != null && own.isNotEmpty ? own : failure.message;
    if (usesPastedAddress) {
      addressError.value = message;
    } else {
      payToError.value = message;
    }
  }

  String _amountMessage(FinanceV2Failure failure) {
    final own = failure.messageFor(_amountField);
    if (own != null && own.isNotEmpty) return own;
    if (failure.message.isNotEmpty) return failure.message;
    return failure.fieldErrors.values.firstOrNull ?? '';
  }

  bool _validateAmount() {
    if (amount.isEmpty) {
      amountError.value = _tr('deposit_validation_amount');
      return false;
    }
    if (!hasAmount) {
      amountError.value = _tr(
        'withdrawal_screen_amount_must_be_greater_than_zero',
      );
      return false;
    }
    return true;
  }

  bool _validateForm() {
    if (selectedAccount.value == null || selectedChannel == null) return false;
    if (!_validateAmount()) return false;
    if (isLocal) return true;

    if (!usesPastedAddress) {
      if (selectedMethod.value != null) return true;
      payToError.value = _tr(
        'withdrawal_screen_please_add_withdrawal_method_to_continue',
      );
      return false;
    }

    var isValid = true;
    if (networks.isNotEmpty && selectedNetwork.value == null) {
      networkError.value = _tr(
        'deposit_instruction_controller_please_select_network',
      );
      isValid = false;
    }
    if (!_isAddress(addressController.text.trim())) {
      addressError.value = _tr('fv2_enter_valid_address');
      isValid = false;
    }
    return isValid;
  }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    resendSeconds.value = resendDelaySeconds;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (resendSeconds.value <= 1) {
        resendSeconds.value = 0;
        timer.cancel();
        return;
      }
      resendSeconds.value--;
    });
  }

  /// The withdrawal-method row of the picked option.
  PaymentTypeOption? get _pickedRow {
    final channel = selectedChannel;
    if (channel == null) return null;
    final slug = withdrawalSlugForChannel(rows, channel);
    return rows.firstWhereOrNull((row) => row.methodSlug == slug);
  }

  /// The payment-types entry of crypto, when the server sent one.
  PaymentTypeOption? get _cryptoTypeInfo => paymentTypes.firstWhereOrNull(
    (type) => financeV2TypeOf(type.paymentType) == cryptoType,
  );

  bool _isExpired(ChannelQuote quote) => quote.isExpiredAt(_now());

  static bool _isPositive(String value) {
    final parsed = double.tryParse(value.trim());
    return parsed != null && parsed > 0;
  }

  static bool _isAddress(String value) {
    return value.length >= _minAddressLength && !value.contains(RegExp(r'\s'));
  }
}

/// The values of one withdrawal, frozen when the client pressed Withdraw:
/// the code is requested and the withdrawal is sent with these, whatever the
/// form shows by then.
class WithdrawalSubmission {
  final String accountId;
  final String accountLabel;
  final String amount;
  final String currency;
  final String channelSlug;
  final String channelName;

  /// The option's payment_type, sent as payment_method / withdrawal_method.
  final String paymentType;
  final ChannelQuote quote;

  /// Where the money goes, as the code sheet shows it.
  final String destination;

  /// True once [quote] is the one of a QUOTE_CHANGED answer.
  final bool quoteWasChanged;
  final String? withdrawalSlug;
  final String? cryptoAddress;
  final String? cryptoNetwork;

  const WithdrawalSubmission({
    required this.accountId,
    this.accountLabel = '',
    required this.amount,
    required this.currency,
    required this.channelSlug,
    this.channelName = '',
    required this.paymentType,
    required this.quote,
    this.destination = '',
    this.quoteWasChanged = false,
    this.withdrawalSlug,
    this.cryptoAddress,
    this.cryptoNetwork,
  });

  /// What a sent code belongs to.
  String get otpKey => '$accountId|$amount';

  /// The amount with its currency, as the code sheet shows it.
  String get amountLabel =>
      financeV2Money(double.tryParse(amount) ?? 0, currency);

  WithdrawalSubmission withChangedQuote(ChannelQuote newQuote) {
    return WithdrawalSubmission(
      accountId: accountId,
      accountLabel: accountLabel,
      amount: amount,
      currency: currency,
      channelSlug: channelSlug,
      channelName: channelName,
      paymentType: paymentType,
      quote: newQuote,
      destination: destination,
      quoteWasChanged: true,
      withdrawalSlug: withdrawalSlug,
      cryptoAddress: cryptoAddress,
      cryptoNetwork: cryptoNetwork,
    );
  }
}
