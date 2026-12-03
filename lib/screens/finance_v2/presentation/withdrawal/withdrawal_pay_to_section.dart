import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';

import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/screens/finance_v2/data/models/payment_type_option.dart';
import 'package:crm_app/screens/finance_v2/data/models/user_withdrawal_method.dart';
import 'package:crm_app/screens/finance_v2/presentation/widgets/finance_v2_error_retry.dart';
import 'package:crm_app/screens/finance_v2/presentation/widgets/finance_v2_shimmer.dart';
import 'package:crm_app/services/language_service.dart';

import 'withdrawal_amount_controller.dart';
import 'withdrawal_option_sheet.dart';

/// "Receive in" of the withdrawal page: a saved payout account of the picked
/// option's type, or a pasted crypto address where the server allows one.
class WithdrawalPayToSection extends StatelessWidget {
  final WithdrawalAmountController controller;

  /// Opens the screen that adds a payout account.
  final VoidCallback onAddMethod;

  const WithdrawalPayToSection({
    super.key,
    required this.controller,
    required this.onAddMethod,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          TranslationUtils.tr('fv2_receive_in'),
          style: AppTextStyles.bodyText.copyWith(
            color: AppColors.textSecondary,
            fontSize: 12.sp,
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(height: 6.h),
        Obx(
          () => AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: AlignmentDirectional.topStart,
            child: controller.usesPastedAddress
                ? _PastedAddress(controller: controller)
                : _SavedMethod(controller: controller, onAddMethod: onAddMethod),
          ),
        ),
      ],
    );
  }
}

/// Network, address and Paste; a link back to the saved accounts.
class _PastedAddress extends StatelessWidget {
  final WithdrawalAmountController controller;

  const _PastedAddress({required this.controller});

  @override
  Widget build(BuildContext context) {
    final hasSaved = controller.methods.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _NewAddressFields(controller: controller),
        if (hasSaved)
          _InlineAction(
            icon: Icons.bookmark_border_rounded,
            label: TranslationUtils.tr('fv2_use_saved_address'),
            onPressed: () => controller.setUseSavedAddress(true),
          ),
      ],
    );
  }
}

/// The saved account picker, or the prompt to add one.
class _SavedMethod extends StatelessWidget {
  final WithdrawalAmountController controller;
  final VoidCallback onAddMethod;

  const _SavedMethod({required this.controller, required this.onAddMethod});

  Future<void> _pick(BuildContext context) async {
    final picked = await showWithdrawalOptionSheet<UserWithdrawalMethod>(
      context,
      title: TranslationUtils.tr('fv2_receive_in'),
      options: controller.methods,
      labelOf: (method) => method.displayLabel,
      selected: controller.selectedMethod.value,
    );
    if (picked != null) controller.selectMethod(picked);
  }

  @override
  Widget build(BuildContext context) {
    final methods = controller.methods;
    final selected = controller.selectedMethod.value;
    final methodsError = controller.methodsError.value;
    final payToError = controller.payToError.value;
    final canPaste = controller.canPasteAddress;

    final Widget body;
    if (controller.isLoadingMethods.value && methods.isEmpty) {
      body = const FinanceV2Shimmer.cards(count: 1);
    } else if (methods.isEmpty && methodsError != null) {
      body = FinanceV2ErrorRetry(
        compact: true,
        message: methodsError.isEmpty
            ? TranslationUtils.tr('general_something_went_wrong')
            : methodsError,
        onRetry: controller.reloadSources,
      );
    } else if (methods.isEmpty) {
      body = _AddMethodPrompt(onAddMethod: onAddMethod);
    } else {
      body = _MethodField(
        label: selected?.displayLabel ?? '',
        hasError: payToError != null && payToError.isNotEmpty,
        isLoading: controller.isLoadingMethods.value,
        onTap: () => _pick(context),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        body,
        if (payToError != null && payToError.isNotEmpty) ...[
          SizedBox(height: 4.h),
          _FieldError(text: payToError),
        ],
        Wrap(
          spacing: 4.w,
          children: [
            if (methods.isNotEmpty)
              _InlineAction(
                icon: Icons.add_rounded,
                label: TranslationUtils.tr('withdrawal_screen_add_method'),
                onPressed: onAddMethod,
              ),
            if (canPaste)
              _InlineAction(
                icon: Icons.content_paste_rounded,
                label: TranslationUtils.tr('fv2_paste_new_address'),
                onPressed: () => controller.setUseSavedAddress(false),
              ),
          ],
        ),
      ],
    );
  }
}

/// The chosen saved account; a tap opens the list.
class _MethodField extends StatelessWidget {
  final String label;
  final bool hasError;
  final bool isLoading;
  final VoidCallback onTap;

  const _MethodField({
    required this.label,
    required this.hasError,
    required this.isLoading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12.r);

    return Material(
      color: AppColors.textFieldBg,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: hasError ? AppColors.error : AppColors.border),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: isLoading ? null : onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: 48.h),
          child: Padding(
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: 12.w,
              vertical: 10.h,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 18.sp,
                  color: AppColors.primary,
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyText.copyWith(
                      color: AppColors.textPrimary,
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                SizedBox(width: 8.w),
                if (isLoading)
                  SizedBox.square(
                    dimension: 16.r,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primary,
                    ),
                  )
                else
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: AppColors.textGrey,
                    size: 20.sp,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddMethodPrompt extends StatelessWidget {
  final VoidCallback onAddMethod;

  const _AddMethodPrompt({required this.onAddMethod});

  @override
  Widget build(BuildContext context) {
    final primary = AppColors.primary;

    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: AppColors.textFieldBg,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            TranslationUtils.tr(
              'withdrawal_screen_please_add_withdrawal_method_to_continue',
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyText.copyWith(
              color: AppColors.textGrey,
              fontSize: 12.sp,
            ),
          ),
          SizedBox(height: 8.h),
          OutlinedButton.icon(
            onPressed: onAddMethod,
            icon: Icon(Icons.add_rounded, size: 18.sp, color: primary),
            label: Text(
              TranslationUtils.tr('withdrawal_screen_add_method'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyText.copyWith(
                color: primary,
                fontSize: 13.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: Size(96.w, 40.h),
              side: BorderSide(color: primary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12.r),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small text button under the field.
class _InlineAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  const _InlineAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final primary = AppColors.primary;

    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 16.sp, color: primary),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.bodyText.copyWith(
          color: primary,
          fontSize: 12.sp,
          fontWeight: FontWeight.w700,
        ),
      ),
      style: TextButton.styleFrom(
        minimumSize: Size(48.w, 40.h),
        padding: EdgeInsetsDirectional.symmetric(horizontal: 4.w),
      ),
    );
  }
}

class _NewAddressFields extends StatelessWidget {
  final WithdrawalAmountController controller;

  const _NewAddressFields({required this.controller});

  Future<void> _pickNetwork(BuildContext context) async {
    final picked = await showWithdrawalOptionSheet<CryptoNetworkOption>(
      context,
      title: TranslationUtils.tr('deposit_instruction_screen_network'),
      options: controller.networks,
      labelOf: (network) => network.label,
      selected: controller.selectedNetwork.value,
    );
    if (picked != null) controller.selectNetwork(picked);
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.trim().isNotEmpty) controller.pasteAddress(text);
  }

  @override
  Widget build(BuildContext context) {
    final networks = controller.networks;
    final network = controller.selectedNetwork.value;
    final networkError = controller.networkError.value;
    final addressError = controller.addressError.value;
    final hasAddressError = addressError != null && addressError.isNotEmpty;
    final radius = BorderRadius.circular(12.r);
    final border = OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(
        color: hasAddressError ? AppColors.error : AppColors.border,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (networks.isNotEmpty) ...[
          Material(
            color: AppColors.textFieldBg,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(
                color: networkError == null
                    ? AppColors.border
                    : AppColors.error,
              ),
            ),
            child: InkWell(
              borderRadius: radius,
              onTap: () => _pickNetwork(context),
              child: SizedBox(
                height: 48.h,
                child: Padding(
                  padding: EdgeInsetsDirectional.symmetric(horizontal: 12.w),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          network?.label ??
                              TranslationUtils.tr('kyc_crypto_network_hint'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodyText.copyWith(
                            color: network == null
                                ? AppColors.hint
                                : AppColors.textPrimary,
                            fontSize: 13.sp,
                            fontWeight: network == null
                                ? FontWeight.w400
                                : FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: AppColors.textGrey,
                        size: 20.sp,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (networkError != null && networkError.isNotEmpty) ...[
            SizedBox(height: 4.h),
            _FieldError(text: networkError),
          ],
          SizedBox(height: 8.h),
        ],
        TextField(
          controller: controller.addressController,
          onChanged: controller.onAddressChanged,
          // Addresses stay left-to-right even in RTL locales.
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.left,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.visiblePassword,
          cursorColor: AppColors.primary,
          style: AppTextStyles.bodyText.copyWith(
            color: AppColors.textPrimary,
            fontSize: 13.sp,
          ),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: AppColors.textFieldBg,
            hintText: TranslationUtils.tr('bank_list_screen_crypto_address'),
            hintStyle: AppTextStyles.bodyText.copyWith(
              color: AppColors.hint,
              fontSize: 13.sp,
            ),
            contentPadding: EdgeInsetsDirectional.symmetric(
              horizontal: 12.w,
              vertical: 12.h,
            ),
            suffixIcon: TextButton(
              onPressed: _paste,
              child: Text(
                TranslationUtils.tr('common_paste'),
                style: AppTextStyles.bodyText.copyWith(
                  color: AppColors.primary,
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            border: border,
            enabledBorder: border,
            focusedBorder: border.copyWith(
              borderSide: BorderSide(
                color: hasAddressError ? AppColors.error : AppColors.primary,
              ),
            ),
          ),
        ),
        if (hasAddressError) ...[
          SizedBox(height: 4.h),
          _FieldError(text: addressError),
        ],
      ],
    );
  }
}

class _FieldError extends StatelessWidget {
  final String text;

  const _FieldError({required this.text});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.bodyText.copyWith(
        color: AppColors.errorText,
        fontSize: 11.sp,
      ),
    );
  }
}
