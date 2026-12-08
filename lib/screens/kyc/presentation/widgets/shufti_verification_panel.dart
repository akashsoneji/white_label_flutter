import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/screens/kyc/presentation/widgets/kyc_colors.dart';
import 'package:crm_app/screens/kyc/view_models/compliance_controller.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/utils/camera_permission_helper.dart';
import 'package:crm_app/widgets/common_loading_widget.dart';

/// Documents step for KYC mode `shufti`: the Shufti Pro page inside the app,
/// or what to do when there is no attempt to show.
class ShuftiVerificationPanel extends StatelessWidget {
  const ShuftiVerificationPanel({super.key, required this.controller});

  final ComplianceController controller;

  @override
  Widget build(BuildContext context) {
    final c = KycColors.of(context);
    return Obx(() {
      final verification = controller.shuftiVerification.value;
      if (verification != null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _ShuftiWebView(
                key: ValueKey(verification.verificationUrl),
                url: verification.verificationUrl,
              ),
            ),
            SizedBox(height: 10.h),
            Text(
              TranslationUtils.tr('kyc_shufti_finish_hint'),
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 12.sp,
                color: c.textGrey,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        );
      }

      final config = controller.documentConfig.value;
      if (controller.isShuftiStarting.value ||
          (config == null && controller.isDocumentConfigLoading.value)) {
        return Center(child: CommonLoadingWidget(size: 40.0, color: c.primary));
      }

      final shufti = config?.shufti;
      final error = controller.shuftiError.value;
      final String message;
      var canRetry = true;
      if (error.isNotEmpty) {
        message = error;
      } else if (shufti != null && shufti.isDeclined) {
        final reason = shufti.declinedReason.trim();
        message =
            reason.isEmpty
                ? TranslationUtils.tr('kyc_shufti_declined')
                : '${TranslationUtils.tr('kyc_shufti_declined')}\n$reason';
        canRetry = shufti.canStart;
      } else if (shufti != null && !shufti.canStart) {
        message = TranslationUtils.tr('kyc_shufti_no_attempts');
        canRetry = false;
      } else {
        message = TranslationUtils.tr('kyc_shufti_start_failed');
      }

      return Align(
        alignment: Alignment.topCenter,
        child: _ShuftiNotice(
          message: message,
          onRetry: canRetry ? controller.startShufti : null,
        ),
      );
    });
  }
}

class _ShuftiNotice extends StatelessWidget {
  const _ShuftiNotice({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = KycColors.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: c.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: c.primary.withValues(alpha: 0.2)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: c.primary, size: 18.w),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  message,
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 12.sp,
                    color: c.textPrimary,
                    fontWeight: FontWeight.w500,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          if (onRetry != null) ...[
            SizedBox(height: 12.h),
            SizedBox(
              width: double.infinity,
              height: 42.h,
              child: ElevatedButton(
                onPressed: onRetry,
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  TranslationUtils.tr('kyc_shufti_try_again'),
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w700,
                    color: c.onPrimary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ShuftiWebView extends StatefulWidget {
  const _ShuftiWebView({super.key, required this.url});

  final String url;

  @override
  State<_ShuftiWebView> createState() => _ShuftiWebViewState();
}

class _ShuftiWebViewState extends State<_ShuftiWebView> {
  static final Set<Factory<OneSequenceGestureRecognizer>> _gestures = {
    Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
  };

  late final Uri? _uri = Uri.tryParse(widget.url);
  double _progress = 0;

  /// Camera and microphone go only to the Shufti site that was opened.
  bool _isShuftiOrigin(WebUri? origin) {
    final expected = _uri?.host.toLowerCase() ?? '';
    final host = origin?.host.toLowerCase() ?? '';
    if (expected.isEmpty || host.isEmpty) return false;
    final labels = expected.split('.');
    final site =
        labels.length > 2
            ? labels.sublist(labels.length - 2).join('.')
            : expected;
    return host == expected || host == site || host.endsWith('.$site');
  }

  Future<PermissionResponse> _onPermissionRequest(
    InAppWebViewController controller,
    PermissionRequest request,
  ) async {
    final granted = <PermissionResourceType>[];
    if (_isShuftiOrigin(request.origin)) {
      for (final resource in request.resources) {
        if (resource == PermissionResourceType.CAMERA &&
            await CameraPermissionHelper.checkAndRequestCameraPermission()) {
          granted.add(resource);
        } else if (resource == PermissionResourceType.MICROPHONE &&
            (await Permission.microphone.request()).isGranted) {
          granted.add(resource);
        } else if (resource == PermissionResourceType.CAMERA_AND_MICROPHONE &&
            await CameraPermissionHelper.checkAndRequestCameraPermission() &&
            (await Permission.microphone.request()).isGranted) {
          granted.add(resource);
        }
      }
    }
    return PermissionResponse(
      resources: granted,
      action:
          granted.isEmpty
              ? PermissionResponseAction.DENY
              : PermissionResponseAction.GRANT,
    );
  }

  @override
  Widget build(BuildContext context) {
    final uri = _uri;
    final c = KycColors.of(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: c.border, width: 0.8),
      ),
      child:
          uri == null || uri.scheme.toLowerCase() != 'https'
              ? Center(
                child: Padding(
                  padding: EdgeInsets.all(16.w),
                  child: Text(
                    TranslationUtils.tr('kyc_shufti_start_failed'),
                    textAlign: TextAlign.center,
                    style: AppTextStyles.bodyText.copyWith(
                      fontSize: 13.sp,
                      color: c.textSecondary,
                    ),
                  ),
                ),
              )
              : Stack(
                children: [
                  InAppWebView(
                    initialUrlRequest: URLRequest(url: WebUri.uri(uri)),
                    gestureRecognizers: _gestures,
                    initialSettings: InAppWebViewSettings(
                      javaScriptEnabled: true,
                      mediaPlaybackRequiresUserGesture: false,
                      allowsInlineMediaPlayback: true,
                      useHybridComposition: true,
                    ),
                    onPermissionRequest: _onPermissionRequest,
                    onProgressChanged: (_, progress) {
                      if (mounted) setState(() => _progress = progress / 100);
                    },
                  ),
                  if (_progress < 1)
                    LinearProgressIndicator(
                      value: _progress == 0 ? null : _progress,
                      minHeight: 2,
                      color: c.primary,
                      backgroundColor: Colors.transparent,
                    ),
                ],
              ),
    );
  }
}
