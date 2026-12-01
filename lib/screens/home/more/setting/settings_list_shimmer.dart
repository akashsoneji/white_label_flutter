import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shimmer/shimmer.dart';

import 'package:crm_app/constants/color.dart';

/// Card-list loading placeholder for the Settings sub-screens.
/// Colours come from [AppColors], so it follows light and dark mode.
class SettingsListShimmer extends StatelessWidget {
  final int itemCount;
  final bool circularLeading;

  const SettingsListShimmer({
    super.key,
    this.itemCount = 6,
    this.circularLeading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: AppColors.neutralTrackMuted,
      highlightColor: AppColors.neutralTrackSoft,
      child: ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
        itemCount: itemCount,
        separatorBuilder: (_, __) => SizedBox(height: 8.h),
        itemBuilder: (_, __) => _ShimmerCard(circularLeading: circularLeading),
      ),
    );
  }
}

class _ShimmerCard extends StatelessWidget {
  final bool circularLeading;

  const _ShimmerCard({required this.circularLeading});

  @override
  Widget build(BuildContext context) {
    final fill = AppColors.card;
    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: fill),
      ),
      child: Row(
        children: [
          Container(
            width: 40.w,
            height: 40.w,
            decoration: BoxDecoration(
              color: fill,
              shape: circularLeading ? BoxShape.circle : BoxShape.rectangle,
              borderRadius:
                  circularLeading ? null : BorderRadius.circular(12.r),
            ),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FractionallySizedBox(
                  widthFactor: 0.6,
                  child: _Bar(height: 12.h, color: fill),
                ),
                SizedBox(height: 8.h),
                FractionallySizedBox(
                  widthFactor: 0.85,
                  child: _Bar(height: 10.h, color: fill),
                ),
              ],
            ),
          ),
          SizedBox(width: 12.w),
          _Bar(height: 18.w, width: 18.w, color: fill),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  final double height;
  final double? width;
  final Color color;

  const _Bar({required this.height, required this.color, this.width});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6.r),
      ),
    );
  }
}
