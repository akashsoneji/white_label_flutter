import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';

import 'package:crm_app/routes/app_pages.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/widgets/custom_toast.dart';

import '../shared/finance_v2_format.dart';
import '../widgets/account_picker_field.dart';
import '../widgets/amount_currency_field.dart';
import '../widgets/finance_v2_empty_state.dart';
import '../widgets/finance_v2_error_retry.dart';
import '../widgets/finance_v2_option_parts.dart';
import '../widgets/finance_v2_primary_button.dart';
import '../widgets/finance_v2_scaffold.dart';
import '../widgets/finance_v2_shimmer.dart';
import '../widgets/finance_v2_summary_card.dart';
import '../widgets/quote_changed_sheet.dart';
import 'withdrawal_amount_controller.dart';
import 'withdrawal_channel_section.dart';
import 'withdrawal_option_sheet.dart';
import 'withdrawal_otp_sheet.dart';
import 'withdrawal_pay_to_section.dart';

/// The single withdrawal page (TSK-0257): 1. account and amount, then Next;
/// 2. the options that take the amount; 3. a confirm card with where the
/// money goes, while the button at the bottom turns into "Withdraw X". The
/// code is asked in a sheet before the withdrawal is sent.
class WithdrawalAmountScreen extends StatefulWidget {
  /// Type the page opens filtered on (crypto, bank ...); empty for all.
  final String initialPaymentType;

  /// Account to preselect.
  final String? accountNumber;

  const WithdrawalAmountScreen({
    super.key,
    this.initialPaymentType = '',
    this.accountNumber,
  });

  @override
  State<WithdrawalAmountScreen> createState() => _WithdrawalAmountScreenState();
}

class _WithdrawalAmountScreenState extends State<WithdrawalAmountScreen> {
  /// account_type the add-method screen preselects, by withdrawal type. Only
  /// the values of KycBankController.accountTypes are accepted there; any
  /// other type opens the screen without a preselection.
  static const Map<String, String> _addMethodAccountTypes = <String, String>{
    'crypto': 'Crypto',
    'bank': 'Bank',
    'upi': 'UPI',
  };

  late final String _tag = 'withdrawal_amount_${identityHashCode(this)}';
  late final WithdrawalAmountController _controller;
  final GlobalKey _confirmKey = GlobalKey();
  final List<Worker> _workers = <Worker>[];
  final RxBool _isPreparing = false.obs;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      WithdrawalAmountController(
        initialPaymentType: widget.initialPaymentType,
        initialAccountNumber: widget.accountNumber,
      ),
      tag: _tag,
    );
    _workers
      ..add(
        ever<bool>(_controller.kycRequired, (required) {
          if (!required) return;
          _controller.kycRequired.value = false;
          _openKyc();
        }),
      )
      ..add(ever<String?>(_controller.selectedSlug, _revealConfirm));
  }

  @override
  void dispose() {
    for (final worker in _workers) {
      worker.dispose();
    }
    Get.delete<WithdrawalAmountController>(tag: _tag);
    super.dispose();
  }

  /// Scrolls the confirm card into view once an option is picked.
  void _revealConfirm(String? slug) {
    if (slug == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _confirmKey.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  Future<void> _openKyc() async {
    await Get.toNamed<void>(AppPages.COMPLIANCE_WIZARD);
  }

  Future<void> _openVerify() async {
    await _openKyc();
    if (mounted && _controller.hasChannelsAnswer.value) {
      await _controller.fetchChannels();
    }
  }

  /// Opens the app's add-withdrawal-method screen; this page stays below it,
  /// so the form is still there when the client comes back.
  Future<void> _openAddMethod() async {
    await Get.toNamed<void>(
      AppPages.KYC_BANK,
      arguments: <String, dynamic>{
        'screen_name': 'Withdrawal Method',
        'account_type': _addMethodAccountTypes[_controller.pickedType],
        'isFromKYC': false,
      },
    );
    if (!mounted) return;
    await _controller.reloadSources();
  }

  Future<void> _pickAccount() async {
    final picked = await showAccountPickerSheet(
      context,
      accounts: _controller.accounts.toList(growable: false),
      selectedId: _controller.selectedAccount.value?.id,
    );
    if (picked != null) _controller.selectAccount(picked);
  }

  Future<void> _pickCurrency() async {
    final picked = await showWithdrawalOptionSheet<String>(
      context,
      title: TranslationUtils.tr('fv2_amount'),
      options: _controller.currencies.toList(growable: false),
      labelOf: (currency) {
        final sign = financeV2CurrencySign(currency);
        return sign == null ? currency : '$currency  $sign';
      },
      selected: _controller.currency.value,
    );
    if (picked != null) _controller.selectCurrency(picked);
  }

  Future<void> _onCta() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_controller.hasChannelsAnswer.value) {
      await _controller.next();
      return;
    }
    await _onSubmit();
  }

  Future<void> _onAmountSubmitted(String _) async {
    if (_controller.hasChannelsAnswer.value || !_controller.canFetch) return;
    await _onCta();
  }

  Future<void> _onSubmit() async {
    if (_isPreparing.value) return;
    _isPreparing.value = true;
    final prepared = await _controller.prepareSubmit();
    // The code is requested before the sheet opens: the server refuses it
    // for a withdrawal it will not accept (not enough balance), and then
    // there is nothing to type a code for. The sheet reuses this code.
    final sent =
        prepared == WithdrawalOutcome.success
            ? await _controller.requestOtpOnOpen()
            : prepared;
    if (!mounted) return;
    _isPreparing.value = false;

    switch (sent) {
      case WithdrawalOutcome.success:
        await _askCode();
      case WithdrawalOutcome.quoteRefreshed:
        _showRatesUpdated();
      case WithdrawalOutcome.kycRequired:
        await _openKyc();
      case WithdrawalOutcome.otpSendFailed:
        final message = _controller.otpSendError.value ?? '';
        _controller.endSubmission();
        _showError(
          message.isEmpty
              ? TranslationUtils.tr('general_something_went_wrong')
              : message,
        );
      case WithdrawalOutcome.invalid:
      case WithdrawalOutcome.quoteChanged:
      case WithdrawalOutcome.financeDisabled:
      case WithdrawalOutcome.amountError:
      case WithdrawalOutcome.addressError:
      case WithdrawalOutcome.otpInvalid:
      case WithdrawalOutcome.channelRejected:
      case WithdrawalOutcome.submitFailed:
        // Nothing was sent, or the message is already on the form.
        if (prepared == WithdrawalOutcome.success) _controller.endSubmission();
    }
  }

  /// Opens the OTP sheet for the frozen submission and acts on its result.
  /// The form is unlocked again when the client just closes the sheet.
  Future<void> _askCode() async {
    final result = await showWithdrawalOtpSheet(
      context,
      controller: _controller,
    );
    if (!mounted) return;
    if (result == null) {
      _controller.endSubmission();
      return;
    }
    await _handleOutcome(result.outcome, result.code);
  }

  Future<void> _handleOutcome(WithdrawalOutcome outcome, String code) async {
    switch (outcome) {
      case WithdrawalOutcome.success:
        final message = _controller.successMessage;
        CustomToastService.showSuccess(
          message:
              message.isEmpty
                  ? TranslationUtils.tr('fv2_withdrawal_submitted')
                  : message,
        );
        Get.offNamedUntil(Routes.TRANSACTION_HISTORY, (route) => route.isFirst);
      case WithdrawalOutcome.kycRequired:
        await _openKyc();
      case WithdrawalOutcome.quoteChanged:
        await _confirmChangedQuote(code);
      case WithdrawalOutcome.quoteRefreshed:
        _showRatesUpdated();
      case WithdrawalOutcome.channelRejected:
        _showError(_controller.rejectedChannels.values.lastOrNull);
      case WithdrawalOutcome.submitFailed:
        final message = _controller.submitError.value ?? '';
        _showError(
          message.isEmpty
              ? TranslationUtils.tr('general_something_went_wrong')
              : message,
        );
      case WithdrawalOutcome.otpInvalid:
      case WithdrawalOutcome.invalid:
        // Only after a confirmed new quote, when the sheet is already
        // closed: it opens again with the message under the boxes.
        await _askCode();
      case WithdrawalOutcome.financeDisabled:
      case WithdrawalOutcome.amountError:
      case WithdrawalOutcome.addressError:
      case WithdrawalOutcome.otpSendFailed:
        // Already shown on the form.
        _controller.endSubmission();
    }
  }

  /// Shows the new quote and, when the client accepts it, sends the
  /// withdrawal once more with it. The controller refuses a new quote that
  /// ran out while the sheet was open and reloads the options instead.
  Future<void> _confirmChangedQuote(String code) async {
    final newQuote = _controller.changedQuote;
    if (newQuote == null) {
      _controller.endSubmission();
      return;
    }

    final accepted = await showQuoteChangedSheet(
      context,
      newQuote: newQuote,
      oldYouGet: _controller.submission?.quote.youGet,
    );
    if (!mounted) return;
    if (!accepted) {
      await _controller.declineChangedQuote();
      return;
    }

    final outcome = await _controller.submit(code, withChangedQuote: true);
    if (!mounted) return;
    await _handleOutcome(outcome, code);
  }

  void _showRatesUpdated() {
    CustomToastService.showInfo(
      message: TranslationUtils.tr('fv2_rates_updated'),
    );
  }

  void _showError(String? message) {
    if (message == null || message.isEmpty) return;
    CustomToastService.showError(message: message);
  }

  @override
  Widget build(BuildContext context) {
    final title = TranslationUtils.tr('withdrawal');
    return Obx(() {
      if (_controller.isLoadingPage.value) {
        return FinanceV2Scaffold(
          title: title,
          body: SingleChildScrollView(
            padding: EdgeInsets.symmetric(vertical: 12.h),
            child: const FinanceV2Shimmer.form(),
          ),
        );
      }
      final error = _controller.pageError.value;
      if (error != null) {
        return FinanceV2Scaffold(title: title, body: _pageError(error));
      }
      return FinanceV2Scaffold(
        title: title,
        bottomCta: _WithdrawalCta(
          controller: _controller,
          isPreparing: _isPreparing,
          onPressed: _onCta,
        ),
        body: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.symmetric(vertical: 12.h),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AmountStep(
                controller: _controller,
                onPickAccount: _pickAccount,
                onPickCurrency: _pickCurrency,
                onAmountSubmitted: _onAmountSubmitted,
              ),
              SizedBox(height: 16.h),
              WithdrawalChannelSection(
                controller: _controller,
                onUseNearest: _controller.useNearestAmount,
                onVerify: _openVerify,
              ),
              _ConfirmStep(
                key: _confirmKey,
                controller: _controller,
                onAddMethod: _openAddMethod,
              ),
            ],
          ),
        ),
      );
    });
  }

  Widget _pageError(String error) {
    if (_controller.hasNoMethods.value) {
      return FinanceV2EmptyState(
        icon: Icons.account_balance_wallet_outlined,
        title: error,
      );
    }
    if (_controller.isFinanceDisabled.value) {
      return Center(child: FinanceV2Hint(text: error));
    }
    if (_controller.needsKyc.value) {
      return FinanceV2EmptyState(
        icon: Icons.verified_user_outlined,
        title: TranslationUtils.tr('fv2_verification_required'),
        message: error,
        actionLabel: TranslationUtils.tr('fv2_verify'),
        onAction: () async {
          await _openKyc();
          if (mounted) await _controller.load();
        },
      );
    }
    return Center(
      child: FinanceV2ErrorRetry(message: error, onRetry: _controller.load),
    );
  }
}

/// Step 1: where the money comes from and how much.
class _AmountStep extends StatelessWidget {
  final WithdrawalAmountController controller;
  final VoidCallback onPickAccount;
  final VoidCallback onPickCurrency;
  final ValueChanged<String> onAmountSubmitted;

  const _AmountStep({
    required this.controller,
    required this.onPickAccount,
    required this.onPickCurrency,
    required this.onAmountSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return FinanceV2StepCard(
      child: Obx(() {
        final conversion = controller.conversion;
        // The account, amount and currency are frozen once a submit started.
        final isLocked = controller.isLocked;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            FinanceV2StepHeader(
              number: 1,
              title: TranslationUtils.tr('fv2_step_amount'),
              isDone: controller.hasChannelsAnswer.value,
            ),
            SizedBox(height: 10.h),
            AbsorbPointer(
              absorbing: isLocked,
              child: AccountPickerField(
                label: TranslationUtils.tr('fv2_withdraw_from'),
                selected: controller.selectedAccount.value,
                isLoading: false,
                onTap: onPickAccount,
              ),
            ),
            SizedBox(height: 12.h),
            AbsorbPointer(
              absorbing: isLocked,
              child: AmountCurrencyField(
                controller: controller.amountController,
                currency: controller.currency.value,
                currencies: controller.currencies,
                onCurrencyTap:
                    controller.currencies.length > 1 ? onPickCurrency : null,
                helperText:
                    conversion == null
                        ? null
                        : financeV2ConversionText(conversion),
                errorText: controller.amountError.value,
                onChanged: controller.onAmountChanged,
                textInputAction: TextInputAction.done,
                onSubmitted: onAmountSubmitted,
              ),
            ),
          ],
        );
      }),
    );
  }
}

/// Step 3: what will happen and where the money goes, for the picked option.
class _ConfirmStep extends StatelessWidget {
  final WithdrawalAmountController controller;
  final VoidCallback onAddMethod;

  const _ConfirmStep({
    super.key,
    required this.controller,
    required this.onAddMethod,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final channel = controller.selectedChannel;
      final quote = channel?.quote;
      final accountLabel = controller.selectedAccount.value?.label ?? '';
      final Widget child;
      if (channel == null || quote == null) {
        child = const SizedBox(width: double.infinity);
      } else {
        child = Padding(
          padding: EdgeInsets.only(top: 8.h),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              FinanceV2StepHeader(
                number: 3,
                title: TranslationUtils.tr('fv2_step_confirm'),
              ),
              SizedBox(height: 10.h),
              AbsorbPointer(
                absorbing: controller.isLocked,
                child: FinanceV2SummaryCard(
                  rows: <FinanceV2SummaryRow>[
                    FinanceV2SummaryRow(
                      TranslationUtils.tr('fv2_you_receive'),
                      quote.youGet,
                      emphasize: true,
                    ),
                    FinanceV2SummaryRow(
                      TranslationUtils.tr('fv2_with'),
                      channel.name,
                    ),
                    FinanceV2SummaryRow(
                      TranslationUtils.tr('fee'),
                      quote.feeLine.isNotEmpty ? quote.feeLine : quote.feeLabel,
                    ),
                    FinanceV2SummaryRow(
                      TranslationUtils.tr('fv2_rate'),
                      quote.rateLine,
                    ),
                    FinanceV2SummaryRow(
                      TranslationUtils.tr('fv2_withdraw_from'),
                      accountLabel,
                    ),
                    FinanceV2SummaryRow(
                      TranslationUtils.tr('fv2_processing_time'),
                      financeV2ProcessingText(channel) ?? '',
                    ),
                  ],
                  footnote: TranslationUtils.tr('fv2_confirm_withdrawal_note'),
                  child:
                      controller.isLocal
                          ? null
                          : WithdrawalPayToSection(
                            controller: controller,
                            onAddMethod: onAddMethod,
                          ),
                ),
              ),
            ],
          ),
        );
      }
      return AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: child,
      );
    });
  }
}

/// The bottom button: Next until the options are shown, then
/// "Withdraw X" once an option is picked.
class _WithdrawalCta extends StatelessWidget {
  final WithdrawalAmountController controller;
  final RxBool isPreparing;
  final VoidCallback onPressed;

  const _WithdrawalCta({
    required this.controller,
    required this.isPreparing,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final String label;
      final bool enabled;
      if (!controller.hasChannelsAnswer.value) {
        label = TranslationUtils.tr('fv2_next');
        enabled = controller.canFetch;
      } else if (controller.selectedChannel == null) {
        label = TranslationUtils.tr('fv2_choose_option');
        enabled = false;
      } else {
        label = TranslationUtils.trArgs('fv2_withdraw_amount', <String, String>{
          'amount': controller.amountLabel,
        });
        enabled = controller.canWithdraw;
      }
      return FinanceV2PrimaryButton(
        label: label,
        onPressed: onPressed,
        isLoading:
            isPreparing.value ||
            controller.isSubmitting.value ||
            controller.isFetchingChannels.value,
        enabled: enabled,
      );
    });
  }
}
