import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// "Who can see your master profile?" Public / Private choice on the
/// Become-a-master form (TSK-0207). Only shown while the broker switch is on.
class ProfileVisibilityChoice extends StatelessWidget {
  const ProfileVisibilityChoice({
    super.key,
    required this.value,
    required this.onChanged,
  });

  /// `public` or `private`.
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          TranslationUtils.tr('copy_trading_visibility_who_can_see'),
          style: AppTextStyles.bodyText.copyWith(
            fontSize: 14.sp,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        SizedBox(height: 8.h),
        _VisibilityOption(
          icon: Icons.public,
          title: TranslationUtils.tr('copy_trading_visibility_public'),
          description:
              TranslationUtils.tr('copy_trading_visibility_public_desc'),
          selected: value == 'public',
          onTap: () => onChanged('public'),
        ),
        SizedBox(height: 8.h),
        _VisibilityOption(
          icon: Icons.lock_outline,
          title: TranslationUtils.tr('copy_trading_visibility_private'),
          description:
              TranslationUtils.tr('copy_trading_visibility_private_apply_desc'),
          selected: value == 'private',
          onTap: () => onChanged('private'),
        ),
        SizedBox(height: 6.h),
        Text(
          TranslationUtils.tr('copy_trading_visibility_change_later'),
          style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

class _VisibilityOption extends StatelessWidget {
  const _VisibilityOption({
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = selected ? AppColors.primary : AppColors.border;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12.r),
        child: Container(
          padding: EdgeInsets.all(12.r),
          decoration: BoxDecoration(
            color: selected ? AppColors.surfacePrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(color: borderColor, width: selected ? 1.5 : 1),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                size: 20.r,
                color: selected ? AppColors.primary : AppColors.textSecondary,
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icon, size: 16.r, color: AppColors.textPrimary),
                        SizedBox(width: 6.w),
                        Flexible(
                          child: Text(
                            title,
                            style: AppTextStyles.bodyText.copyWith(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      description,
                      style: AppTextStyles.caption
                          .copyWith(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
