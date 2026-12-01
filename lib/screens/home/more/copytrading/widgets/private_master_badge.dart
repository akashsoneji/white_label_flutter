import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// Small lock "Private" chip for master cards, plan cards and the master
/// profile when `is_private` is true (TSK-0207).
class PrivateMasterBadge extends StatelessWidget {
  const PrivateMasterBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final label = TranslationUtils.tr('copy_trading_visibility_private');
    return Tooltip(
      message: TranslationUtils.tr('copy_trading_private_badge_tooltip'),
      triggerMode: TooltipTriggerMode.longPress,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
        decoration: BoxDecoration(
          color: AppColors.surfacePrimary,
          borderRadius: BorderRadius.circular(6.r),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, size: 11.r, color: AppColors.textPrimary),
            SizedBox(width: 3.w),
            Text(
              label,
              style: AppTextStyles.caption.copyWith(
                fontSize: 10.sp,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
