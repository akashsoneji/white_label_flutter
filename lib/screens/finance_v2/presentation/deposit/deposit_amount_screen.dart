import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';

import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/widgets/custom_toast.dart';

import '../../data/finance_v2_repository.dart';
import '../../data/models/finance_channel.dart';
import '../shared/finance_v2_format.dart';
import '../widgets/account_picker_field.dart';
import '../widgets/amount_currency_field.dart';
import '../widgets/finance_v2_empty_state.dart';
import '../widgets/finance_v2_error_retry.dart';
import '../widgets/finance_v2_option_parts.dart';
import '../widgets/finance_v2_options_step.dart';
import '../widgets/finance_v2_primary_button.dart';
import '../widgets/finance_v2_scaffold.dart';
import '../widgets/finance_v2_shimmer.dart';
import '../widgets/finance_v2_summary_card.dart';
import '../widgets/quote_changed_sheet.dart';
import 'deposit_amount_controller.dart';
import 'deposit_details_controller.dart';
import 'deposit_details_screen.dart';
import 'deposit_flow_action.dart';
import 'deposit_navigation.dart';
import 'payment_wait_screen.dart';

/// The single deposit page (TSK-0257): 1. account and amount, then Next;
/// 2. the options that take the amount; 3. a confirm card, while the button
/// at the bottom turns from Next into "Pay X" (online) or Continue (offline).
class DepositAmountScreen extends StatefulWidget {
  /// Type the page opens filtered on (crypto, bank ...); empty for all.
  final String initialPaymentType;

  /// Preselected account id, empty when the caller had none.
  final String accountNumber;

  const DepositAmountScreen({
    super.key,
    this.initialPaymentType = '',
    this.accountNumber = '',
  });

  @override
  State<DepositAmountScreen> createState() => _DepositAmountScreenState();
}

class _DepositAmountScreenState extends State<DepositAmountScreen> {
  late final String _tag = 'deposit_amount_${identityHashCode(this)}';
  late final DepositAmountController _controller;
  final TextEditingController _amountController = TextEditingController();
  final GlobalKey _confirmKey = GlobalKey();
  final List<Worker> _workers = <Worker>[];

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      DepositAmountController(
        repository: Get.find<FinanceV2Repository>(),
        initialPaymentType: widget.initialPaymentType,
        preselectedAccountId: widget.accountNumber,
      ),
      tag: _tag,
    );
    _workers
      ..add(
        ever<bool>(_controller.kycRequired, (required) {
          if (!required) return;
          _controller.kycRequired.value = false;
          openDepositKyc();
        }),
      )
      ..add(ever<String?>(_controller.selectedSlug, _revealConfirm));
  }

  @override
  void dispose() {
    for (final worker in _workers) {
      worker.dispose();
    }
    Get.delete<DepositAmountController>(tag: _tag);
    _amountController.dispose();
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

  Future<void> _pickAccount() async {
    final picked = await showAccountPickerSheet(
      context,
      accounts: _controller.accounts.toList(growable: false),
      selectedId: _controller.selectedAccount.value?.id,
    );
    if (picked != null) _controller.selectAccount(picked);
  }

  Future<void> _pickCurrency() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16.r)),
      ),
      builder: (_) => _CurrencySheet(
        currencies: _controller.currencies.toList(growable: false),
        selected: _controller.currency.value,
      ),
    );
    if (picked != null) _controller.selectCurrency(picked);
  }

  Future<void> _onCta() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await _handle(await _controller.next());
  }

  Future<void> _onAmountSubmitted(String _) async {
    if (_controller.hasChannelsAnswer.value || !_controller.canFetch) return;
    await _onCta();
  }

  Future<void> _useNearest() async {
    final text = _controller.applyNearestAmount();
    if (text == null) return;
    _amountController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    await _controller.fetchChannels();
  }

  Future<void> _openVerify() async {
    await openDepositKyc();
    if (mounted && _controller.hasChannelsAnswer.value) {
      await _controller.fetchChannels();
    }
  }

  DepositDetailsArgs _detailsArgs(
    FinanceChannel channel,
    ChannelQuote quote, {
    DepositFlowShowDetails? submitted,
  }) {
    // What continueDeposit froze, not what the fields hold by now.
    final snapshot = _controller.submitSnapshot;
    return DepositDetailsArgs(
      channel: channel,
      quote: quote,
      accountId: snapshot?.accountId ?? '',
      accountLabel: _controller.selectedAccount.value?.label ?? '',
      amount: snapshot?.amount ?? '',
      amountCurrency: snapshot?.currency ?? _controller.currency.value,
      submitted: submitted?.result,
    );
  }

  Future<void> _reloadAfterRateChange() async {
    CustomToastService.showInfo(
      message: TranslationUtils.tr('fv2_rates_updated'),
    );
    await _controller.fetchChannels();
  }

  Future<void> _handle(DepositFlowAction action) async {
    if (!mounted) return;
    switch (action) {
      case DepositFlowNone():
      case DepositFlowFieldErrors():
        break;
      case DepositFlowRatesUpdated():
        CustomToastService.showInfo(
          message: TranslationUtils.tr('fv2_rates_updated'),
        );
      case DepositFlowReloadChannels():
        await _reloadAfterRateChange();
      case DepositFlowOpenDetails(:final channel, :final quote):
        final shouldReload = await Get.to<bool>(
          () => DepositDetailsScreen(args: _detailsArgs(channel, quote)),
        );
        if (shouldReload == true && mounted) await _reloadAfterRateChange();
      // The deposit exists from here on: this page is replaced so that back
      // cannot return to an option that would create a second deposit.
      case DepositFlowShowDetails(:final channel, :final quote):
        await Get.off<void>(
          () => DepositDetailsScreen(
            args: _detailsArgs(channel, quote, submitted: action),
          ),
        );
      case DepositFlowRedirect(:final result):
        await Get.off<void>(
          () => PaymentWaitScreen(
            reference: result.referenceNumber,
            paymentUrl: result.paymentUrl,
          ),
        );
      case DepositFlowCreated(:final message):
        CustomToastService.showSuccess(
          message: message.isNotEmpty
              ? message
              : TranslationUtils.tr('fv2_deposit_submitted'),
        );
        openDepositTransactionHistory();
      case DepositFlowKyc():
        await openDepositKyc();
      case DepositFlowQuoteChanged(:final newQuote, :final oldYouGet):
        final confirmed = await showQuoteChangedSheet(
          context,
          newQuote: newQuote,
          oldYouGet: oldYouGet,
        );
        if (confirmed) {
          await _handle(await _controller.confirmNewQuote(newQuote));
        } else {
          await _controller.dismissQuoteChange();
        }
      case DepositFlowMessage(:final message):
        if (message.isNotEmpty) CustomToastService.showError(message: message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = TranslationUtils.tr('deposit');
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
        bottomCta: _DepositCta(controller: _controller, onPressed: _onCta),
        body: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.symmetric(vertical: 12.h),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AmountStep(
                controller: _controller,
                amountController: _amountController,
                onPickAccount: _pickAccount,
                onPickCurrency: _pickCurrency,
                onAmountSubmitted: _onAmountSubmitted,
              ),
              SizedBox(height: 16.h),
              _OptionsStep(
                controller: _controller,
                onUseNearest: _useNearest,
                onVerify: _openVerify,
              ),
              _ConfirmStep(key: _confirmKey, controller: _controller),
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
          await openDepositKyc();
          if (mounted) await _controller.load();
        },
      );
    }
    return Center(
      child: FinanceV2ErrorRetry(message: error, onRetry: _controller.load),
    );
  }
}

/// Step 1: where the money goes and how much.
class _AmountStep extends StatelessWidget {
  final DepositAmountController controller;
  final TextEditingController amountController;
  final VoidCallback onPickAccount;
  final VoidCallback onPickCurrency;
  final ValueChanged<String> onAmountSubmitted;

  const _AmountStep({
    required this.controller,
    required this.amountController,
    required this.onPickAccount,
    required this.onPickCurrency,
    required this.onAmountSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return FinanceV2StepCard(
      child: Obx(() {
        final conversion = controller.conversion;
        final isSubmitting = controller.isSubmitting.value;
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
            // The account, amount and currency are frozen once a submit
            // started.
            AbsorbPointer(
              absorbing: isSubmitting,
              child: AccountPickerField(
                label: TranslationUtils.tr('fv2_deposit_to'),
                selected: controller.selectedAccount.value,
                isLoading: controller.isLoadingAccounts.value,
                onTap: onPickAccount,
              ),
            ),
            SizedBox(height: 12.h),
            AbsorbPointer(
              absorbing: isSubmitting,
              child: AmountCurrencyField(
                controller: amountController,
                currency: controller.currency.value,
                currencies: controller.currencies,
                onCurrencyTap:
                    controller.currencies.length > 1 ? onPickCurrency : null,
                helperText: conversion == null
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

/// Step 2: the options of the last Next.
class _OptionsStep extends StatelessWidget {
  final DepositAmountController controller;
  final VoidCallback onUseNearest;
  final VoidCallback onVerify;

  const _OptionsStep({
    required this.controller,
    required this.onUseNearest,
    required this.onVerify,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => FinanceV2OptionsStep(
        hasAnswer: controller.hasChannelsAnswer.value,
        isFetching: controller.isFetchingChannels.value,
        error: controller.channelsError.value,
        canRetry: controller.canRetryChannels.value,
        onRetry: controller.fetchChannels,
        listing: controller.listing,
        chips: controller.chips,
        selectedChip: controller.selectedChip.value,
        onChipSelected: controller.selectChip,
        visible: controller.visibleChannels,
        selectedSlug: controller.selectedSlug.value,
        hasSelection: controller.selectedChannel != null,
        selectableCount: controller.selectableCount,
        amountLabel: controller.amountLabel,
        nearest: controller.nearest,
        onUseNearest: onUseNearest,
        isSelectable: controller.isSelectable,
        hasFailed: controller.hasFailed,
        reasonFor: controller.reasonFor,
        typeLabelOf: controller.typeLabel,
        isLocal: controller.isLocalCurrency,
        onSelect: controller.selectChannel,
        onVerify: onVerify,
      ),
    );
  }
}

/// Step 3: what will happen, for the picked option.
class _ConfirmStep extends StatelessWidget {
  final DepositAmountController controller;

  const _ConfirmStep({super.key, required this.controller});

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
              FinanceV2SummaryCard(
                rows: <FinanceV2SummaryRow>[
                  FinanceV2SummaryRow(
                    TranslationUtils.tr('fv2_you_pay'),
                    quote.youPay,
                    emphasize: true,
                  ),
                  FinanceV2SummaryRow(TranslationUtils.tr('fv2_with'), channel.name),
                  FinanceV2SummaryRow(
                    TranslationUtils.tr('fee'),
                    quote.feeLine.isNotEmpty ? quote.feeLine : quote.feeLabel,
                  ),
                  FinanceV2SummaryRow(
                    TranslationUtils.tr('fv2_credited'),
                    quote.youGet,
                  ),
                  FinanceV2SummaryRow(
                    TranslationUtils.tr('fv2_rate'),
                    quote.rateLine,
                  ),
                  FinanceV2SummaryRow(
                    TranslationUtils.tr('fv2_deposit_to'),
                    accountLabel,
                  ),
                  FinanceV2SummaryRow(
                    TranslationUtils.tr('fv2_processing_time'),
                    financeV2ProcessingText(channel) ?? '',
                  ),
                ],
                footnote: TranslationUtils.tr(
                  channel.submitsDirectly
                      ? 'fv2_confirm_redirect_note'
                      : 'fv2_confirm_offline_note',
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

/// The bottom button: Next until the options are shown, then "Pay X" for an
/// online option or Continue for an offline one.
class _DepositCta extends StatelessWidget {
  final DepositAmountController controller;
  final VoidCallback onPressed;

  const _DepositCta({required this.controller, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final channel = controller.selectedChannel;
      final quote = channel?.quote;
      final String label;
      final bool enabled;
      if (!controller.hasChannelsAnswer.value) {
        label = TranslationUtils.tr('fv2_next');
        enabled = controller.canFetch;
      } else if (channel == null || quote == null) {
        label = TranslationUtils.tr('fv2_choose_option');
        enabled = false;
      } else if (channel.submitsDirectly && quote.youPay.isNotEmpty) {
        label = TranslationUtils.trArgs(
          'fv2_pay_amount',
          <String, String>{'amount': quote.youPay},
        );
        enabled = controller.canContinue;
      } else {
        label = TranslationUtils.tr('fv2_continue');
        enabled = controller.canContinue;
      }
      return FinanceV2PrimaryButton(
        label: label,
        onPressed: onPressed,
        isLoading: controller.isSubmitting.value ||
            controller.isFetchingChannels.value,
        enabled: enabled,
      );
    });
  }
}

class _CurrencySheet extends StatelessWidget {
  final List<String> currencies;
  final String selected;

  const _CurrencySheet({required this.currencies, required this.selected});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ListView.builder(
        shrinkWrap: true,
        padding: EdgeInsets.symmetric(vertical: 8.h),
        itemCount: currencies.length,
        itemBuilder: (context, index) {
          final currency = currencies[index];
          final sign = financeV2CurrencySign(currency);
          return ListTile(
            dense: true,
            title: Text(
              sign == null ? currency : '$currency  $sign',
              textDirection: TextDirection.ltr,
              style: AppTextStyles.bodyText.copyWith(
                color: AppColors.textPrimary,
                fontSize: 14.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
            trailing: currency == selected
                ? Icon(
                    Icons.check_rounded,
                    color: AppColors.primary,
                    size: 18.sp,
                  )
                : null,
            onTap: () => Navigator.of(context).pop(currency),
          );
        },
      ),
    );
  }
}
