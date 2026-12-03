import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';

/// One line of a [FinanceV2SummaryCard].
class FinanceV2SummaryRow {
  final String label;
  final String value;

  /// Drawn larger and in the accent colour (the amount that is paid).
  final bool emphasize;

  const FinanceV2SummaryRow(this.label, this.value, {this.emphasize = false});
}

/// The Confirm step of the deposit and withdrawal pages, also the summary of
/// the withdrawal code sheet: label / value lines, an optional [child] (the
/// payout fields) and a [footnote]. Lines with an empty value are skipped.
class FinanceV2SummaryCard extends StatelessWidget {
  final String? title;
  final List<FinanceV2SummaryRow> rows;
  final Widget? child;
  final String? footnote;
  final bool flat;

  const FinanceV2SummaryCard({
    super.key,
    this.title,
    required this.rows,
    this.child,
    this.footnote,
    this.flat = false,
  });

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    final child = this.child;
    final footnote = this.footnote;
    final shown = rows.where((row) => row.value.trim().isNotEmpty).toList();

    return Container(
      padding: EdgeInsets.all(flat ? 10.w : 12.w),
      decoration: BoxDecoration(
        color: flat ? AppColors.textFieldBg : AppColors.cardBackground,
        borderRadius: BorderRadius.circular(14.r),
        border:
            flat
                ? null
                : Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null && title.isNotEmpty) ...[
            Row(
              children: [
                Icon(
                  Icons.fact_check_outlined,
                  color: AppColors.primary,
                  size: 16.sp,
                ),
                SizedBox(width: 6.w),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyText.copyWith(
                      color: AppColors.textPrimary,
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 8.h),
          ],
          for (var index = 0; index < shown.length; index++) ...[
            if (index > 0) SizedBox(height: 6.h),
            _SummaryLine(row: shown[index]),
          ],
          if (child != null) ...[SizedBox(height: 10.h), child],
          if (footnote != null && footnote.isNotEmpty) ...[
            SizedBox(height: 10.h),
            Text(
              footnote,
              style: AppTextStyles.bodyText.copyWith(
                color: AppColors.textGrey,
                fontSize: 10.sp,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  final FinanceV2SummaryRow row;

  const _SummaryLine({required this.row});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            row.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyText.copyWith(
              color: AppColors.textSecondary,
              fontSize: 12.sp,
            ),
          ),
        ),
        SizedBox(width: 8.w),
        Expanded(
          flex: 3,
          child: Text(
            row.value,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: AppTextStyles.bodyText.copyWith(
              color: row.emphasize ? AppColors.primary : AppColors.textPrimary,
              fontSize: row.emphasize ? 14.sp : 12.sp,
              fontWeight: row.emphasize ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
