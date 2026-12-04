import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:crm_app/services/language_service.dart';

import '../../data/finance_v2_listing.dart';
import '../../data/models/finance_channel.dart';
import '../shared/finance_v2_format.dart';
import 'channel_quote_card.dart';
import 'finance_v2_error_retry.dart';
import 'finance_v2_option_parts.dart';
import 'finance_v2_shimmer.dart';

/// Step 2 of the deposit and withdrawal pages: the options of the last Next,
/// with the type chips, the "no option takes this amount" panel, the cards
/// and the "Verification required" section. Plain values in, callbacks out;
/// the page wraps it in its own Obx.
class FinanceV2OptionsStep extends StatelessWidget {
  final bool hasAnswer;
  final bool isFetching;
  final String? error;

  /// False when Retry cannot help (finance disabled, too many requests).
  final bool canRetry;
  final VoidCallback onRetry;

  final ChannelListing listing;
  final List<ChannelChip> chips;
  final String? selectedChip;
  final ValueChanged<String?> onChipSelected;

  /// The open options under the chosen chip.
  final List<FinanceChannel> visible;
  final String? selectedSlug;
  final bool hasSelection;
  final int selectableCount;
  final String amountLabel;
  final NearestAmount? nearest;
  final VoidCallback onUseNearest;

  final bool Function(FinanceChannel channel) isSelectable;
  final bool Function(FinanceChannel channel) hasFailed;
  final String Function(FinanceChannel channel) reasonFor;
  final String Function(String type) typeLabelOf;

  /// The amount was typed in the local currency: limits are shown in it.
  final bool isLocal;
  final ValueChanged<String> onSelect;
  final VoidCallback onVerify;

  const FinanceV2OptionsStep({
    super.key,
    required this.hasAnswer,
    required this.isFetching,
    required this.error,
    required this.canRetry,
    required this.onRetry,
    required this.listing,
    required this.chips,
    required this.selectedChip,
    required this.onChipSelected,
    required this.visible,
    required this.selectedSlug,
    required this.hasSelection,
    required this.selectableCount,
    required this.amountLabel,
    required this.nearest,
    required this.onUseNearest,
    required this.isSelectable,
    required this.hasFailed,
    required this.reasonFor,
    required this.typeLabelOf,
    required this.isLocal,
    required this.onSelect,
    required this.onVerify,
  });

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    final List<Widget> body;
    if (isFetching) {
      body = const <Widget>[FinanceV2Shimmer.cards()];
    } else if (error != null && error.isNotEmpty) {
      body = <Widget>[
        if (canRetry)
          FinanceV2ErrorRetry(message: error, onRetry: onRetry, compact: true)
        else
          FinanceV2Hint(text: error, icon: Icons.schedule_rounded),
      ];
    } else if (!hasAnswer) {
      body = <Widget>[
        FinanceV2Hint(
          text: TranslationUtils.tr('fv2_press_next_hint'),
          icon: Icons.touch_app_outlined,
        ),
      ];
    } else {
      body = _options();
    }

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: hasAnswer || isFetching ? 1 : 0.7,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          FinanceV2StepHeader(
            number: 2,
            title: TranslationUtils.tr('fv2_step_options'),
            isDone: hasSelection,
            trailing:
                hasAnswer && !isFetching
                    ? FinanceV2OptionsCount(
                      count: selectableCount,
                      amountLabel: amountLabel,
                    )
                    : null,
          ),
          SizedBox(height: 10.h),
          ...body,
        ],
      ),
    );
  }

  List<Widget> _options() {
    return <Widget>[
      if (chips.isNotEmpty) ...[
        FinanceV2TypeChips(
          chips: chips,
          selected: selectedChip,
          labelOf: typeLabelOf,
          onSelected: onChipSelected,
        ),
        SizedBox(height: 10.h),
      ],
      if (selectableCount == 0) ...[
        FinanceV2NoOptionPanel(
          amountLabel: amountLabel,
          nearest: nearest,
          onUseNearest: onUseNearest,
        ),
        SizedBox(height: 10.h),
      ],
      for (final channel in visible)
        Padding(
          padding: EdgeInsets.only(bottom: 8.h),
          child: _OptionCard(
            channel: channel,
            typeLabel: typeLabelOf(channel.paymentType),
            isSelected: channel.slug == selectedSlug,
            isSelectable: isSelectable(channel),
            isFailed: hasFailed(channel),
            reason: reasonFor(channel),
            isLocal: isLocal,
            onTap: () => onSelect(channel.slug),
          ),
        ),
      if (listing.locked.isNotEmpty) ...[
        SizedBox(height: 8.h),
        FinanceV2LockedOptions(
          channels: listing.locked,
          typeLabelOf: typeLabelOf,
          onVerify: onVerify,
        ),
      ],
    ];
  }
}

class _OptionCard extends StatelessWidget {
  final FinanceChannel channel;
  final String typeLabel;
  final bool isSelected;
  final bool isSelectable;
  final bool isFailed;
  final String reason;
  final bool isLocal;
  final VoidCallback onTap;

  const _OptionCard({
    required this.channel,
    required this.typeLabel,
    required this.isSelected,
    required this.isSelectable,
    required this.isFailed,
    required this.reason,
    required this.isLocal,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final quote = channel.quote;
    final state =
        !isSelectable
            ? QuoteState.ineligible
            : (isSelected ? QuoteState.selected : QuoteState.eligible);

    return ChannelQuoteCard(
      name: channel.name,
      logoUrl: channel.logo.isEmpty ? null : channel.logo,
      fallbackIcon: financeV2TypeIcon(channel.paymentType),
      typeLabel: typeLabel,
      youPay: quote?.youPay ?? '',
      youGet: quote?.youGet ?? '',
      rateLine: quote?.rateLine,
      feeLine: quote?.feeLine,
      processingText: financeV2ProcessingText(channel),
      limitsText: financeV2LimitsText(channel.limits, local: isLocal),
      state: state,
      ineligibleReason: reason.isEmpty ? null : reason,
      isFailed: isFailed,
      onTap: isSelectable ? onTap : null,
    );
  }
}
