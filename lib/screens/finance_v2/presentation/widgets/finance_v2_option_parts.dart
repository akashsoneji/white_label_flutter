import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/services/language_service.dart';

import '../../data/finance_v2_listing.dart';
import '../../data/models/finance_channel.dart';
import '../shared/finance_v2_format.dart';
import 'payment_type_tile.dart';

/// Pieces of the options list shared by the single deposit and withdrawal
/// pages (TSK-0257).

/// A numbered step title: "1 Amount", "2 Options", "3 Confirm". A finished
/// step shows a check instead of its number.
class FinanceV2StepHeader extends StatelessWidget {
  final int number;
  final String title;
  final bool isDone;
  final Widget? trailing;

  const FinanceV2StepHeader({
    super.key,
    required this.number,
    required this.title,
    this.isDone = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    return LayoutBuilder(
      builder:
          (context, constraints) => Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 20.w,
                height: 20.w,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDone ? AppColors.primary : AppColors.iconBgPrimary,
                ),
                child:
                    isDone
                        ? Icon(
                          Icons.check_rounded,
                          color: AppColors.onPrimary,
                          size: 13.sp,
                        )
                        : Text(
                          '$number',
                          style: AppTextStyles.bodyText.copyWith(
                            color: AppColors.primary,
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyText.copyWith(
                    color: AppColors.textPrimary,
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (trailing != null) ...[
                SizedBox(width: 8.w),
                // A long amount must shrink (it ellipsizes), not push the row
                // past a narrow screen.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.6,
                  ),
                  child: trailing,
                ),
              ],
            ],
          ),
    );
  }
}

/// A card around one step of the page.
class FinanceV2StepCard extends StatelessWidget {
  final Widget child;

  const FinanceV2StepCard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// "3 for 100.00 INR": how many options take the amount.
class FinanceV2OptionsCount extends StatelessWidget {
  final int count;
  final String amountLabel;

  const FinanceV2OptionsCount({
    super.key,
    required this.count,
    required this.amountLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsetsDirectional.symmetric(horizontal: 8.w, vertical: 3.h),
      decoration: BoxDecoration(
        color: AppColors.iconBgPrimary,
        borderRadius: BorderRadius.circular(10.r),
      ),
      child: Text(
        TranslationUtils.trArgs('fv2_options_for', <String, String>{
          'count': '$count',
          'amount': amountLabel,
        }),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.bodyText.copyWith(
          color: AppColors.primary,
          fontSize: 11.sp,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// "All 9 · Crypto 1 · Bank Transfer 1 …": filters the options by type.
class FinanceV2TypeChips extends StatelessWidget {
  final List<ChannelChip> chips;

  /// The chosen type; null is All.
  final String? selected;
  final String Function(String type) labelOf;
  final ValueChanged<String?> onSelected;

  const FinanceV2TypeChips({
    super.key,
    required this.chips,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final total = chips.fold<int>(0, (sum, chip) => sum + chip.count);
    final active = chips.any((chip) => chip.type == selected) ? selected : null;
    final items = <({String? type, String label, int count})>[
      (type: null, label: TranslationUtils.tr('fv2_all'), count: total),
      for (final chip in chips)
        (type: chip.type, label: labelOf(chip.type), count: chip.count),
    ];

    return SizedBox(
      height: 30.h,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => SizedBox(width: 6.w),
        itemBuilder: (_, index) {
          final item = items[index];
          return _TypeChip(
            label: item.label,
            count: item.count,
            isSelected: item.type == active,
            onTap: () => onSelected(item.type),
          );
        },
      ),
    );
  }
}

class _TypeChip extends StatelessWidget {
  final String label;
  final int count;
  final bool isSelected;
  final VoidCallback onTap;

  const _TypeChip({
    required this.label,
    required this.count,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(15.r);
    final foreground = isSelected ? AppColors.onPrimary : AppColors.textPrimary;
    return Material(
      color: isSelected ? AppColors.primary : AppColors.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: isSelected ? AppColors.primary : AppColors.border,
        ),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(horizontal: 10.w),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                style: AppTextStyles.bodyText.copyWith(
                  color: foreground,
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(width: 4.w),
              Text(
                '$count',
                style: AppTextStyles.bodyText.copyWith(
                  color:
                      isSelected
                          ? AppColors.onPrimary.withValues(alpha: 0.8)
                          : AppColors.textGrey,
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cards whose verification_req is set, below the options, each with the
/// Locked tag and a Verify button like the old type screens.
class FinanceV2LockedOptions extends StatelessWidget {
  final List<FinanceChannel> channels;
  final String Function(String type) typeLabelOf;
  final VoidCallback onVerify;

  const FinanceV2LockedOptions({
    super.key,
    required this.channels,
    required this.typeLabelOf,
    required this.onVerify,
  });

  @override
  Widget build(BuildContext context) {
    final reason = TranslationUtils.tr('fv2_verification_required');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          reason,
          style: AppTextStyles.bodyText.copyWith(
            color: AppColors.textSecondary,
            fontSize: 12.sp,
            fontWeight: FontWeight.w700,
          ),
        ),
        for (final channel in channels) ...[
          SizedBox(height: 8.h),
          PaymentTypeTile(
            icon: financeV2TypeIcon(channel.paymentType),
            iconUrls: <String>[channel.logo],
            title: channel.name,
            subtitle: typeLabelOf(channel.paymentType),
            isLocked: true,
            lockReason: reason,
            lockTagLabel: TranslationUtils.tr('kyc_intro_screen_locked'),
            lockActionLabel: TranslationUtils.tr('fv2_verify'),
            onTap: onVerify,
          ),
        ],
      ],
    );
  }
}

/// "No option takes 5.00 USD." with a "Use 10 USD" button when some option
/// takes another amount.
class FinanceV2NoOptionPanel extends StatelessWidget {
  final String amountLabel;
  final NearestAmount? nearest;
  final VoidCallback onUseNearest;

  const FinanceV2NoOptionPanel({
    super.key,
    required this.amountLabel,
    required this.nearest,
    required this.onUseNearest,
  });

  @override
  Widget build(BuildContext context) {
    final nearest = this.nearest;
    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: AppColors.warning,
            size: 18.sp,
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              TranslationUtils.trArgs('fv2_no_option_takes', <String, String>{
                'amount': amountLabel,
              }),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyText.copyWith(
                color: AppColors.textPrimary,
                fontSize: 12.sp,
              ),
            ),
          ),
          if (nearest != null) ...[
            SizedBox(width: 8.w),
            TextButton(
              onPressed: onUseNearest,
              style: TextButton.styleFrom(
                minimumSize: Size.zero,
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: 10.w,
                  vertical: 6.h,
                ),
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10.r),
                ),
              ),
              child: Text(
                TranslationUtils.trArgs('fv2_use_amount', <String, String>{
                  'amount':
                      '${financeV2AmountInput(nearest.amount)} ${nearest.currency}',
                }),
                maxLines: 1,
                style: AppTextStyles.bodyText.copyWith(
                  color: AppColors.onPrimary,
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A plain centred note (hint, error without Retry).
class FinanceV2Hint extends StatelessWidget {
  final String text;
  final IconData? icon;

  const FinanceV2Hint({super.key, required this.text, this.icon});

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 14.h, horizontal: 8.w),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: AppColors.textGrey, size: 26.sp),
            SizedBox(height: 6.h),
          ],
          Text(
            text,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyText.copyWith(
              color: AppColors.textGrey,
              fontSize: 12.sp,
            ),
          ),
        ],
      ),
    );
  }
}
