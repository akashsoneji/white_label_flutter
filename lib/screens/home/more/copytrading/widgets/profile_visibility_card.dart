import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/controllers/copy_trading/copy_trading_private_profile_controller.dart';
import 'package:crm_app/services/api_service.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/widgets/custom_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shimmer/shimmer.dart';

/// Master dashboard "Profile visibility" card (TSK-0207).
///
/// Hidden while the broker switch is off (`enabled=false`) and for a user who
/// is not an approved master (404). Owns its controller so the dashboard does
/// not have to know about the visibility API.
class ProfileVisibilityCard extends StatefulWidget {
  const ProfileVisibilityCard({super.key});

  @override
  State<ProfileVisibilityCard> createState() => _ProfileVisibilityCardState();
}

class _ProfileVisibilityCardState extends State<ProfileVisibilityCard> {
  late final CopyTradingMasterVisibilityController _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(CopyTradingMasterVisibilityController());
  }

  @override
  void dispose() {
    Get.delete<CopyTradingMasterVisibilityController>();
    super.dispose();
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(TranslationUtils.tr('general_cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  void _showResult(ApiResponse res, String successMessage) {
    if (res.success) {
      CustomToastService.showSuccess(
        title: TranslationUtils.tr('general_success'),
        message: successMessage,
        duration: const Duration(milliseconds: 2500),
      );
      return;
    }
    CustomToastService.showError(
      title: TranslationUtils.tr('transaction_history_failed'),
      message: res.message ??
          TranslationUtils.tr('copy_trading_visibility_action_failed'),
      duration: const Duration(milliseconds: 2500),
    );
  }

  Future<void> _changeVisibility(String target) async {
    final current = _controller.visibility.value;
    if (current == null || current.visibility == target) return;
    final toPrivate = target == 'private';
    final ok = await _confirm(
      title: TranslationUtils.tr(toPrivate
          ? 'copy_trading_visibility_make_private_title'
          : 'copy_trading_visibility_make_public_title'),
      message: TranslationUtils.tr(toPrivate
          ? 'copy_trading_visibility_make_private_msg'
          : 'copy_trading_visibility_make_public_msg'),
      confirmLabel: TranslationUtils.tr('general_confirm'),
    );
    if (!ok) return;
    final res = await _controller.setVisibility(target);
    _showResult(res, TranslationUtils.tr('copy_trading_visibility_saved'));
  }

  Future<void> _regenerate() async {
    final ok = await _confirm(
      title: TranslationUtils.tr('copy_trading_invite_new_code_title'),
      message: TranslationUtils.tr('copy_trading_invite_new_code_msg'),
      confirmLabel: TranslationUtils.tr('copy_trading_invite_new_code'),
    );
    if (!ok) return;
    final res = await _controller.regenerateCode();
    _showResult(res, TranslationUtils.tr('copy_trading_invite_updated'));
  }

  Future<void> _disable() async {
    final ok = await _confirm(
      title: TranslationUtils.tr('copy_trading_invite_turn_off_row'),
      message: TranslationUtils.tr('copy_trading_invite_turn_off_desc'),
      confirmLabel: TranslationUtils.tr('copy_trading_invite_turn_off'),
    );
    if (!ok) return;
    final res = await _controller.disableCode();
    _showResult(res, TranslationUtils.tr('copy_trading_invite_updated'));
  }

  Future<void> _enable() async {
    final res = await _controller.enableCode();
    _showResult(res, TranslationUtils.tr('copy_trading_invite_updated'));
  }

  void _copy(String code) {
    Clipboard.setData(ClipboardData(text: code));
    CustomToastService.showSuccess(
      title: TranslationUtils.tr('general_success'),
      message: TranslationUtils.tr('copy_trading_invite_copied'),
      duration: const Duration(milliseconds: 1800),
    );
  }

  Future<void> _share(String code) async {
    final text = TranslationUtils.trArgs(
      'copy_trading_invite_share_text',
      {'code': code},
    );
    await SharePlus.instance.share(ShareParams(text: text));
  }

  void _showInfo(bool isPrivate) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(TranslationUtils.tr('copy_trading_visibility_title')),
        content: Text(
          isPrivate
              ? '${TranslationUtils.tr('copy_trading_visibility_private_desc')}'
                  '\n\n${TranslationUtils.tr('copy_trading_invite_help')}'
              : TranslationUtils.tr('copy_trading_visibility_public_desc'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(TranslationUtils.tr('general_ok')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final data = _controller.visibility.value;
      if (data == null) {
        // First load still running → skeleton; otherwise (404 / failure on
        // first load) the card simply stays hidden like on the web.
        return _controller.isLoading.value
            ? const _VisibilityCardSkeleton()
            : const SizedBox.shrink();
      }
      if (!data.enabled) return const SizedBox.shrink();

      final busy = _controller.isActionRunning.value;
      final error = _controller.errorMessage.value;

      return Padding(
        padding: EdgeInsets.only(bottom: 16.h),
        child: Container(
          padding: EdgeInsets.all(12.r),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.primary,
                Color.lerp(AppColors.primary, Colors.black, 0.25)!,
              ],
            ),
            borderRadius: BorderRadius.circular(14.r),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.25),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 30.r,
                    height: 30.r,
                    decoration: BoxDecoration(
                      color: _glass,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      data.isPrivate ? Icons.lock_rounded : Icons.public,
                      size: 15.r,
                      color: _onCard,
                    ),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          TranslationUtils.tr('copy_trading_visibility_title'),
                          style: AppTextStyles.bodyText.copyWith(
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w600,
                            color: _onCard,
                          ),
                        ),
                        Text(
                          TranslationUtils.tr(data.isPrivate
                              ? 'copy_trading_visibility_private_short'
                              : 'copy_trading_visibility_public_short'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 11.sp,
                            color: _onCardMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (busy)
                    Padding(
                      padding: EdgeInsets.all(8.r),
                      child: SizedBox(
                        width: 14.r,
                        height: 14.r,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _onCard,
                        ),
                      ),
                    )
                  else
                    IconButton(
                      onPressed: () => _showInfo(data.isPrivate),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.info_outline_rounded,
                        size: 18.r,
                        color: _onCardMuted,
                      ),
                    ),
                ],
              ),
              SizedBox(height: 10.h),
              _VisibilitySegment(
                isPrivate: data.isPrivate,
                enabled: !busy,
                onSelect: _changeVisibility,
              ),
              if (error.isNotEmpty) ...[
                SizedBox(height: 10.h),
                _ErrorRow(message: error, onRetry: _controller.load),
              ],
              if (data.isPrivate) ...[
                SizedBox(height: 10.h),
                _InviteSection(
                  visibility: data,
                  busy: busy,
                  onCopy: _copy,
                  onShare: _share,
                  onRegenerate: _regenerate,
                  onDisable: _disable,
                  onEnable: _enable,
                ),
              ],
            ],
          ),
        ),
      );
    });
  }
}

class _VisibilitySegment extends StatelessWidget {
  const _VisibilitySegment({
    required this.isPrivate,
    required this.enabled,
    required this.onSelect,
  });

  final bool isPrivate;
  final bool enabled;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(4.r),
      decoration: BoxDecoration(
        color: _glass,
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentOption(
              icon: Icons.public,
              label: TranslationUtils.tr('copy_trading_visibility_public'),
              selected: !isPrivate,
              onTap: enabled ? () => onSelect('public') : null,
            ),
          ),
          Expanded(
            child: _SegmentOption(
              icon: Icons.lock_rounded,
              label: TranslationUtils.tr('copy_trading_visibility_private'),
              selected: isPrivate,
              onTap: enabled ? () => onSelect('private') : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentOption extends StatelessWidget {
  const _SegmentOption({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : _onCardMuted;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: selected ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: EdgeInsets.symmetric(vertical: 9.h, horizontal: 8.w),
        decoration: BoxDecoration(
          color: selected ? _onCard : Colors.transparent,
          borderRadius: BorderRadius.circular(9.r),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 13.r, color: color),
            SizedBox(width: 5.w),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 12.sp,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InviteSection extends StatelessWidget {
  const _InviteSection({
    required this.visibility,
    required this.busy,
    required this.onCopy,
    required this.onShare,
    required this.onRegenerate,
    required this.onDisable,
    required this.onEnable,
  });

  final CopyTradingMasterVisibility visibility;
  final bool busy;
  final ValueChanged<String> onCopy;
  final ValueChanged<String> onShare;
  final VoidCallback onRegenerate;
  final VoidCallback onDisable;
  final VoidCallback onEnable;

  static String _formatDate(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    return DateFormat('dd MMM yyyy, HH:mm').format(parsed.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final invite = visibility.invite;
    if (invite == null) {
      return Text(
        TranslationUtils.tr('copy_trading_invite_not_created'),
        style: AppTextStyles.caption.copyWith(color: _onCardMuted),
      );
    }

    final active = invite.isActive;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (invite.disabledByStaff) ...[
          _StaffNotice(
            date: invite.disabledAt.isEmpty
                ? ''
                : _formatDate(invite.disabledAt),
          ),
          SizedBox(height: 10.h),
        ],
        Container(
          padding: EdgeInsets.fromLTRB(12.w, 8.h, 8.w, 8.h),
          decoration: BoxDecoration(
            color: _glass,
            borderRadius: BorderRadius.circular(10.r),
            border: Border.all(
              color: AppColors.onColoredBackground.withValues(alpha: 0.18),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      TranslationUtils.tr('copy_trading_invite_your_code')
                          .toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 9.sp,
                        letterSpacing: 0.6,
                        color: _onCardMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _StatusChip(invite: invite),
                ],
              ),
              SizedBox(height: 4.h),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      invite.code,
                      maxLines: 1,
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.5,
                        color: active ? _onCard : _onCardMuted,
                        decoration:
                            active ? null : TextDecoration.lineThrough,
                        decorationColor: _onCardMuted,
                      ),
                    ),
                  ),
                  if (active) ...[
                    _SquareIconButton(
                      icon: Icons.copy_rounded,
                      tooltip: TranslationUtils.tr('copy_trading_invite_copy'),
                      onPressed: () => onCopy(invite.code),
                    ),
                    SizedBox(width: 6.w),
                    _SquareIconButton(
                      icon: Icons.share_rounded,
                      tooltip: TranslationUtils.tr('copy_trading_invite_share'),
                      onPressed: () => onShare(invite.code),
                    ),
                  ],
                ],
              ),
              if (!active) ...[
                SizedBox(height: 6.h),
                Text(
                  TranslationUtils.tr(invite.disabledByStaff
                      ? 'copy_trading_invite_off_hint_staff'
                      : 'copy_trading_invite_off_hint_master'),
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 11.sp,
                    color: _onCardMuted,
                  ),
                ),
              ],
              Divider(
                height: 14.h,
                color: AppColors.onColoredBackground.withValues(alpha: 0.18),
              ),
              Row(
                children: [
                  Expanded(
                    child: _MiniStat(
                      icon: Icons.how_to_reg_outlined,
                      label:
                          TranslationUtils.tr('copy_trading_invite_times_used'),
                      value: '${invite.redeemedCount}',
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Expanded(
                    child: _MiniStat(
                      icon: Icons.group_outlined,
                      label: TranslationUtils.tr(
                          'copy_trading_invite_clients_with_access'),
                      value: '${visibility.accessCount}',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: 10.h),
        Row(
          children: [
            Expanded(
              child: _ActionButton(
                icon: Icons.refresh_rounded,
                label: TranslationUtils.tr('copy_trading_invite_new_code'),
                filled: true,
                onPressed: busy ? null : onRegenerate,
              ),
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: _ActionButton(
                icon: active
                    ? Icons.block_rounded
                    : Icons.play_circle_outline_rounded,
                label: TranslationUtils.tr(active
                    ? 'copy_trading_invite_turn_off'
                    : 'copy_trading_invite_turn_on'),
                filled: false,
                onPressed: busy ? null : (active ? onDisable : onEnable),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: _glass,
        borderRadius: BorderRadius.circular(8.r),
        child: InkWell(
          borderRadius: BorderRadius.circular(8.r),
          onTap: onPressed,
          child: SizedBox(
            width: 30.r,
            height: 30.r,
            child: Icon(icon, size: 15.r, color: _onCard),
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.filled,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool filled;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 14.r),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      style: OutlinedButton.styleFrom(
        // The app theme sets an infinite minimum width, which cannot lay
        // out inside this Row.
        minimumSize: Size(0, 34.h),
        padding: EdgeInsets.symmetric(horizontal: 10.w),
        foregroundColor: filled ? AppColors.primary : _onCard,
        backgroundColor: filled ? _onCard : Colors.transparent,
        disabledForegroundColor: _onCardMuted,
        side: BorderSide(
          color: AppColors.onColoredBackground.withValues(alpha: 0.5),
        ),
        textStyle: AppTextStyles.bodyText.copyWith(
          fontSize: 12.sp,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8.r),
        ),
      ),
    );
  }
}

class _StaffNotice extends StatelessWidget {
  const _StaffNotice({required this.date});

  final String date;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(10.r),
      decoration: BoxDecoration(
        color: AppColors.warningBg,
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(color: AppColors.warningBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 16.r,
            color: AppColors.warningTextDark,
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  TranslationUtils.tr('copy_trading_invite_staff_off_title'),
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w700,
                    color: AppColors.warningTextDark,
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  TranslationUtils.tr('copy_trading_invite_staff_off_msg'),
                  style: AppTextStyles.caption
                      .copyWith(color: AppColors.warningTextDark),
                ),
                if (date.isNotEmpty) ...[
                  SizedBox(height: 2.h),
                  Text(
                    '${TranslationUtils.tr('copy_trading_invite_staff_off_on')} $date',
                    style: AppTextStyles.caption
                        .copyWith(color: AppColors.warningTextDark),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.invite});

  final CopyTradingMasterInvite invite;

  @override
  Widget build(BuildContext context) {
    final active = invite.isActive;
    final color = active ? AppColors.statusGreenDark : AppColors.statusGrey;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.h),
      decoration: BoxDecoration(
        color: _onCard,
        borderRadius: BorderRadius.circular(20.r),
      ),
      child: Text(
        TranslationUtils.tr(active
            ? 'copy_trading_invite_status_active'
            : invite.disabledByStaff
                ? 'copy_trading_invite_status_off_staff'
                : 'copy_trading_invite_status_off'),
        style: AppTextStyles.caption.copyWith(
          fontSize: 10.sp,
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15.r, color: _onCardMuted),
        SizedBox(width: 6.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w700,
                  color: _onCard,
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  fontSize: 10.sp,
                  color: _onCardMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ErrorRow extends StatelessWidget {
  const _ErrorRow({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.error_outline_rounded, size: 14.r, color: _onCard),
        SizedBox(width: 6.w),
        Expanded(
          child: Text(
            message,
            style: AppTextStyles.caption.copyWith(
              fontSize: 11.sp,
              color: _onCard,
            ),
          ),
        ),
        TextButton(
          onPressed: onRetry,
          style: TextButton.styleFrom(foregroundColor: _onCard),
          child: Text(TranslationUtils.tr('navigation_retry')),
        ),
      ],
    );
  }
}

// Foreground colours for content drawn on the primary gradient card.
Color get _onCard => AppColors.onColoredBackground;
Color get _onCardMuted => AppColors.onColoredBackground.withValues(alpha: 0.72);
Color get _glass => AppColors.onColoredBackground.withValues(alpha: 0.14);

class _VisibilityCardSkeleton extends StatelessWidget {
  const _VisibilityCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: 16.h),
      child: Shimmer.fromColors(
        baseColor: AppColors.border,
        highlightColor: AppColors.card,
        child: Container(
          height: 120.h,
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(14.r),
          ),
        ),
      ),
    );
  }
}
