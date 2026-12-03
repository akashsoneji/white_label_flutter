import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/services/language_service.dart';

import 'method_icon_stack.dart';

/// How a [ChannelQuoteCard] is drawn and whether it can be tapped.
enum QuoteState { eligible, selected, ineligible }

/// One payment option with its quote for the entered amount.
///
/// [youPay], [youGet], [rateLine] and [feeLine] are server strings and are
/// shown verbatim; the rate line only on the selected card. [typeLabel],
/// [processingText] and [limitsText] fill the meta line. An ineligible card
/// is dimmed, ignores taps and shows [ineligibleReason] in a pill; with
/// [isFailed] the pill says a submit on it failed.
class ChannelQuoteCard extends StatelessWidget {
  final String name;
  final String? logoUrl;
  final IconData fallbackIcon;
  final String? typeLabel;
  final String youPay;
  final String youGet;
  final String? rateLine;
  final String? feeLine;
  final String? processingText;
  final String? limitsText;
  final QuoteState state;
  final String? ineligibleReason;
  final bool isFailed;
  final VoidCallback? onTap;

  const ChannelQuoteCard({
    super.key,
    required this.name,
    this.logoUrl,
    this.fallbackIcon = Icons.account_balance_outlined,
    this.typeLabel,
    required this.youPay,
    required this.youGet,
    this.rateLine,
    this.feeLine,
    this.processingText,
    this.limitsText,
    this.state = QuoteState.eligible,
    this.ineligibleReason,
    this.isFailed = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = state == QuoteState.selected;
    final isIneligible = state == QuoteState.ineligible;
    final rateLine = this.rateLine;
    final feeLine = this.feeLine;
    final reason = ineligibleReason;
    final hasQuote = youPay.isNotEmpty || youGet.isNotEmpty;
    final radius = BorderRadius.circular(14.r);
    final metaStyle = AppTextStyles.bodyText.copyWith(
      color: AppColors.textSecondary,
      fontSize: 11.sp,
    );
    final meta = <String>[
      for (final text in <String?>[processingText, limitsText])
        if (text != null && text.isNotEmpty) text,
    ];

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.14),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ]
            : const <BoxShadow>[],
      ),
      child: Material(
        color: isSelected ? AppColors.surfacePrimary : AppColors.cardBackground,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: isSelected
                ? AppColors.primary
                : (isFailed ? AppColors.error : AppColors.border),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: isIneligible ? null : onTap,
          child: Padding(
            padding: EdgeInsets.all(10.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Opacity(
                  opacity: isIneligible ? 0.55 : 1,
                  child: Row(
                    children: [
                      MethodIconStack(
                        iconUrls: logoUrl == null
                            ? const <String>[]
                            : <String>[logoUrl!],
                        fallbackIcon: fallbackIcon,
                        size: 30,
                      ),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.bodyText.copyWith(
                                color: AppColors.textPrimary,
                                fontSize: 13.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (typeLabel != null || meta.isNotEmpty) ...[
                              SizedBox(height: 3.h),
                              _MetaLine(
                                typeLabel: typeLabel,
                                meta: meta,
                                style: metaStyle,
                              ),
                            ],
                          ],
                        ),
                      ),
                      SizedBox(width: 6.w),
                      _SelectMark(
                        isSelected: isSelected,
                        isIneligible: isIneligible,
                      ),
                    ],
                  ),
                ),
                if (hasQuote) ...[
                  SizedBox(height: 8.h),
                  Opacity(
                    opacity: isIneligible ? 0.55 : 1,
                    child: _QuoteRow(youPay: youPay, youGet: youGet),
                  ),
                ],
                if (feeLine != null && feeLine.isNotEmpty) ...[
                  SizedBox(height: 6.h),
                  Text(
                    feeLine,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    style: metaStyle,
                  ),
                ],
                if (isSelected && rateLine != null && rateLine.isNotEmpty) ...[
                  SizedBox(height: 2.h),
                  Text(
                    rateLine,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    style: metaStyle,
                  ),
                ],
                if (isIneligible && reason != null && reason.isNotEmpty) ...[
                  SizedBox(height: 8.h),
                  _ReasonPill(text: reason, isFailed: isFailed),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  final String? typeLabel;
  final List<String> meta;
  final TextStyle style;

  const _MetaLine({
    required this.typeLabel,
    required this.meta,
    required this.style,
  });

  @override
  Widget build(BuildContext context) {
    final typeLabel = this.typeLabel;
    return Row(
      children: [
        if (typeLabel != null && typeLabel.isNotEmpty) ...[
          Container(
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: 6.w,
              vertical: 1.h,
            ),
            decoration: BoxDecoration(
              color: AppColors.iconBgPrimary,
              borderRadius: BorderRadius.circular(6.r),
            ),
            child: Text(
              typeLabel,
              maxLines: 1,
              style: style.copyWith(
                color: AppColors.primary,
                fontSize: 10.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (meta.isNotEmpty) SizedBox(width: 6.w),
        ],
        if (meta.isNotEmpty)
          Expanded(
            child: Text(
              meta.join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
      ],
    );
  }
}

class _SelectMark extends StatelessWidget {
  final bool isSelected;
  final bool isIneligible;

  const _SelectMark({required this.isSelected, required this.isIneligible});

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (child, animation) =>
          ScaleTransition(scale: animation, child: child),
      child: Icon(
        isSelected
            ? Icons.check_circle_rounded
            : Icons.radio_button_unchecked_rounded,
        key: ValueKey<bool>(isSelected),
        color: isSelected
            ? AppColors.primary
            : AppColors.border.withValues(alpha: isIneligible ? 0.4 : 1),
        size: 20.sp,
      ),
    );
  }
}

class _QuoteRow extends StatelessWidget {
  final String youPay;
  final String youGet;

  const _QuoteRow({required this.youPay, required this.youGet});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsetsDirectional.symmetric(horizontal: 8.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: AppColors.textFieldBg,
        borderRadius: BorderRadius.circular(10.r),
      ),
      child: Row(
        children: [
          Expanded(
            child: _QuoteAmount(
              label: TranslationUtils.tr('fv2_you_pay'),
              value: youPay,
            ),
          ),
          Padding(
            padding: EdgeInsetsDirectional.symmetric(horizontal: 6.w),
            // arrow_forward mirrors itself in RTL.
            child: Icon(
              Icons.arrow_forward,
              color: AppColors.textGrey,
              size: 14.sp,
            ),
          ),
          Expanded(
            child: _QuoteAmount(
              label: TranslationUtils.tr('fv2_you_get'),
              value: youGet,
              alignEnd: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuoteAmount extends StatelessWidget {
  final String label;
  final String value;
  final bool alignEnd;

  const _QuoteAmount({
    required this.label,
    required this.value,
    this.alignEnd = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.bodyText.copyWith(
            color: AppColors.textGrey,
            fontSize: 10.sp,
          ),
        ),
        SizedBox(height: 2.h),
        Text(
          value.isEmpty ? '—' : value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textDirection: TextDirection.ltr,
          style: AppTextStyles.bodyText.copyWith(
            color: AppColors.textPrimary,
            fontSize: 13.sp,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _ReasonPill extends StatelessWidget {
  final String text;
  final bool isFailed;

  const _ReasonPill({required this.text, required this.isFailed});

  @override
  Widget build(BuildContext context) {
    final color = isFailed ? AppColors.errorText : AppColors.textSecondary;
    return Container(
      padding: EdgeInsetsDirectional.symmetric(horizontal: 8.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: (isFailed ? AppColors.error : AppColors.textGrey)
            .withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isFailed ? Icons.error_outline_rounded : Icons.info_outline_rounded,
            color: color,
            size: 13.sp,
          ),
          SizedBox(width: 4.w),
          Flexible(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyText.copyWith(
                color: color,
                fontSize: 11.sp,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
