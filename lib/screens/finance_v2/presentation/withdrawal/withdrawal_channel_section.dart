import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:crm_app/screens/finance_v2/presentation/widgets/finance_v2_options_step.dart';

import 'withdrawal_amount_controller.dart';

/// Step 2 of the withdrawal page: the payout options of the last Next.
class WithdrawalChannelSection extends StatelessWidget {
  final WithdrawalAmountController controller;
  final VoidCallback onUseNearest;
  final VoidCallback onVerify;

  const WithdrawalChannelSection({
    super.key,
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
