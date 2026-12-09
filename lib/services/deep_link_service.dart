import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:crm_app/flavor_config.dart';
import 'package:crm_app/routes/app_pages.dart';
import 'package:crm_app/screens/auth/view_models/auth_controller.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/services/referral_service.dart';
import 'package:crm_app/services/secure_storage_service.dart';
import 'package:crm_app/widgets/custom_toast.dart';

/// Receives universal links / App Links from the native side
/// (MainActivity on Android, DeepLinkPlugin in AppDelegate.swift on iOS) and
/// acts on them once the app has left splash/auth-check.
///
/// Links never trigger money actions: they only save a referral code, prefill
/// registration or bring the app to the front. A no-op for flavors without
/// `deepLink.host` in their brand.yaml.
class DeepLinkService extends GetxService {
  static const MethodChannel _methods = MethodChannel('app/deeplink');
  static const EventChannel _events = EventChannel('app/deeplink/events');

  StreamSubscription<dynamic>? _subscription;
  Uri? _pendingLink;

  Future<DeepLinkService> init() async {
    if (!FlavorConfig.instance.isDeepLinkEnabled) return this;

    String? initialLink;
    try {
      initialLink = await _methods.invokeMethod<String>('getInitialLink');
    } on PlatformException catch (e) {
      debugPrint('DeepLinkService: initial link unavailable: $e');
    } on MissingPluginException {
      return this;
    }
    if (initialLink != null) _accept(initialLink);

    _subscription = _events.receiveBroadcastStream().listen(
      (event) => _accept(event as String?),
      onError: (Object e) => debugPrint('DeepLinkService: link stream error: $e'),
    );

    if (initialLink == null) unawaited(_claimDeferredIfLoggedOut());
    return this;
  }

  @override
  void onClose() {
    _subscription?.cancel();
    super.onClose();
  }

  /// Hooked to GetMaterialApp.routingCallback: runs the pending link as soon
  /// as the app reaches a real screen (home when logged in, login/get-started
  /// when logged out).
  void onRouteChanged(String? route) {
    if (_pendingLink == null || _isStartupRoute(route)) return;
    final link = _pendingLink!;
    _pendingLink = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => _handle(link));
  }

  void _accept(String? raw) {
    final uri = raw == null ? null : Uri.tryParse(raw);
    if (uri == null || !_isTrusted(uri)) {
      debugPrint('DeepLinkService: ignored link $raw');
      return;
    }
    if (_isStartupRoute(Get.currentRoute)) {
      _pendingLink = uri;
      return;
    }
    _handle(uri);
  }

  bool _isTrusted(Uri uri) {
    final config = FlavorConfig.instance;
    if (uri.scheme != 'https' || !config.deepLinkHosts.contains(uri.host)) return false;
    if (uri.path.isEmpty || uri.path == '/') {
      return uri.queryParameters.containsKey('sponsorcode');
    }
    return FlavorConfig.deepLinkPaths
        .any((prefix) => uri.path == prefix || uri.path.startsWith('$prefix/'));
  }

  static bool _isStartupRoute(String? route) =>
      route == null ||
      route.isEmpty ||
      route == '/' ||
      route == AppPages.SPLASH ||
      route == '/AuthCheckScreen';

  Future<void> _handle(Uri uri) async {
    final link = signUpLinkFrom(uri);
    if (link == null) {
      // /app, /reset-password, /verify-email: opening the app is the action.
      return;
    }

    if (await _isLoggedIn()) {
      if (link.code != null) {
        CustomToastService.showInfo(
          message: TranslationUtils.tr('deeplink_referral_already_registered'),
        );
      }
      return;
    }

    final referrals = Get.find<ReferralService>();
    await referrals.saveFromLink(uri, code: link.code, isIbm: link.isIbm);
    final code = link.code;
    if (code != null) unawaited(referrals.trackVisit(code, isIbm: link.isIbm));
    if (Get.currentRoute != AppPages.CREATE_ACCOUNT) {
      Get.toNamed(AppPages.CREATE_ACCOUNT);
    }
  }

  /// Null when [uri] is not a sign-up link. Otherwise the code it carries
  /// (null when none) and whether it is a new partner (`ibm_link_code`) code.
  @visibleForTesting
  static ({String? code, bool isIbm})? signUpLinkFrom(Uri uri) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final q = uri.queryParameters;
    final isSignUp = switch (segments) {
      [] => q.containsKey('sponsorcode'),
      ['register', ...] || ['referral', ...] || ['ref', ...] => true,
      ['user', 'invite', ...] => true,
      _ => false,
    };
    if (!isSignUp) return null;

    final pathCode = switch (segments) {
      ['user', 'invite', final code, ...] => code,
      ['ref', final code, ...] => code,
      _ => null,
    };
    final ibm = _firstValid(q, const ['ref', 'ibm_link_code', 'ibm_ref_code']);
    if (ibm != null) return (code: ibm, isIbm: true);
    final legacy = _firstValid(
      q,
      const ['refcode', 'sponsorcode', 'ib_affiliate_refcode', 'br', 'invite', 'ref_code'],
      pathCode,
    );
    return (code: legacy, isIbm: false);
  }

  // Unlike `??`, skips empty values (?ref=&refcode=X gives X).
  static String? _firstValid(Map<String, String> q, List<String> keys, [String? extra]) {
    for (final value in [...keys.map((k) => q[k]), extra]) {
      final v = value?.trim();
      if (v != null && v.isNotEmpty) return ReferralService.isValidCode(v) ? v : null;
    }
    return null;
  }

  Future<void> _claimDeferredIfLoggedOut() async {
    if (await _isLoggedIn()) return;
    try {
      await Get.find<ReferralService>().claimDeferredOnce();
    } catch (e) {
      debugPrint('DeepLinkService: deferred claim failed: $e');
    }
  }

  static Future<bool> _isLoggedIn() async {
    if (Get.isRegistered<AuthController>() && Get.find<AuthController>().isAuthenticated) {
      return true;
    }
    final token = await SecureStorageService.getAuthToken();
    return token != null && token.isNotEmpty;
  }
}
