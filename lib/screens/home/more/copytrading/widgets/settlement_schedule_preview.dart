import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/controllers/copy_trading/copy_trading_master_dashboard_controller.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';

/// "Settles every …" plus the first settlement time in UTC and local time,
/// shown under the settlement cycle picker like the web plan form.
class SettlementSchedulePreview extends StatelessWidget {
  final String cycle;
  final SettlementSchedule? schedule;

  const SettlementSchedulePreview({
    super.key,
    required this.cycle,
    required this.schedule,
  });

  String get _summary {
    switch (cycle) {
      case 'daily':
        return TranslationUtils.tr('ct_settles_every_day');
      case 'weekly':
        return TranslationUtils.tr('ct_settles_every_week');
      case 'biweekly':
        return TranslationUtils.tr('ct_settles_every_two_weeks');
      case 'monthly':
        final day = schedule?.day;
        if (schedule?.mode == 'fixed_date' && day != null) {
          return TranslationUtils.trArgs('ct_settles_monthly_on_day', {
            'day': '$day',
          });
        }
        return TranslationUtils.tr('ct_settles_every_month');
      default:
        return cycle;
    }
  }

  static String _offset(Duration d) {
    final sign = d.isNegative ? '-' : '+';
    final m = d.inMinutes.abs();
    final mm = (m % 60).toString().padLeft(2, '0');
    return 'GMT$sign${m ~/ 60}${mm == '00' ? '' : ':$mm'}';
  }

  @override
  Widget build(BuildContext context) {
    final at = schedule?.nextSettlementAt;
    if (at == null) return const SizedBox.shrink();
    final fmt = DateFormat('EEE, MMM d, yyyy, hh:mm a');
    final local = at.toLocal();
    final when =
        '${fmt.format(at.toUtc())} UTC (${fmt.format(local)} ${_offset(local.timeZoneOffset)})';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(10.r),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.calendar_today_outlined,
            size: 14.r,
            color: AppColors.primary,
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _summary,
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  TranslationUtils.trArgs('ct_first_settlement_at', {
                    'date': when,
                  }),
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 11.sp,
                    color: AppColors.textPrimary,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
