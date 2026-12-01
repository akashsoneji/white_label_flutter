import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/controllers/copy_trading/copy_trading_private_profile_controller.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// "Have an invite code from a master?" box (TSK-0207). Redeems the code and
/// hands the result to [onRedeemed], which opens the master profile.
class InviteCodeRedeemBox extends StatefulWidget {
  const InviteCodeRedeemBox({super.key, required this.onRedeemed});

  final ValueChanged<CopyTradingInviteRedeemResult> onRedeemed;

  @override
  State<InviteCodeRedeemBox> createState() => _InviteCodeRedeemBoxState();
}

class _InviteCodeRedeemBoxState extends State<InviteCodeRedeemBox> {
  final _codeCtrl = TextEditingController();
  bool _submitting = false;
  String _error = '';

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty || _submitting) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = '';
    });
    try {
      final result = await CopyTradingInviteApi.redeem(code);
      if (!mounted) return;
      _codeCtrl.clear();
      widget.onRedeemed(result);
    } on CopyTradingInviteException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final buttonFg = AppColors.onColoredBackground;
    return Container(
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.vpn_key_outlined, size: 18.r, color: AppColors.textPrimary),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  TranslationUtils.tr('copy_trading_invite_have_code'),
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
            TranslationUtils.tr('copy_trading_invite_have_code_desc'),
            style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
          ),
          SizedBox(height: 10.h),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _codeCtrl,
                  maxLength: 32,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) => _submit(),
                  onChanged: (_) {
                    if (_error.isNotEmpty) setState(() => _error = '');
                  },
                  style: AppTextStyles.bodyText.copyWith(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    isDense: true,
                    counterText: '',
                    hintText: TranslationUtils.tr('copy_trading_invite_code_hint'),
                    hintStyle: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10.r),
                      borderSide: BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10.r),
                      borderSide: BorderSide(
                        color: _error.isEmpty ? AppColors.border : AppColors.error,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10.r),
                      borderSide: BorderSide(color: AppColors.primary, width: 1.5),
                    ),
                  ),
                ),
              ),
              SizedBox(width: 8.w),
              SizedBox(
                height: 44.h,
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _codeCtrl,
                  builder: (context, text, _) => ElevatedButton(
                    onPressed:
                        text.text.trim().isEmpty || _submitting ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandPrimary,
                      foregroundColor: buttonFg,
                      disabledBackgroundColor:
                          AppColors.textGrey.withValues(alpha: 0.35),
                      // The app theme sets an infinite minimum width, which
                      // cannot lay out inside this Row.
                      minimumSize: Size(64.w, 44.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                    ),
                    child: _submitting
                        ? SizedBox(
                            width: 18.r,
                            height: 18.r,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: buttonFg,
                            ),
                          )
                        : Text(
                            TranslationUtils.tr('copy_trading_invite_use_code'),
                            style: AppTextStyles.button.copyWith(color: buttonFg),
                          ),
                  ),
                ),
              ),
            ],
          ),
          if (_error.isNotEmpty) ...[
            SizedBox(height: 6.h),
            Text(
              _error,
              style: AppTextStyles.caption.copyWith(color: AppColors.error),
            ),
          ],
        ],
      ),
    );
  }
}
