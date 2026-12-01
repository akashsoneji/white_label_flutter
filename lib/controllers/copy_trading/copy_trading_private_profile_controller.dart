import 'package:crm_app/constants/api_const.dart';
import 'package:crm_app/services/api_service.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:get/get.dart';

/// Private master profile + invite code (TSK-0207).
///
/// The server never sends `null`: empty values arrive as `""` (e.g. `invite`
/// for a public master, `disabled_by` / `disabled_at` when not set), and error
/// bodies carry `data: []`. Every parser below treats `""` like null.

int _toInt(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}'.trim()) ?? 0;
}

String _toStr(dynamic value) => value == null ? '' : value.toString();

Map<String, dynamic>? _dataMap(ApiResponse res) {
  final data = res.data?['data'];
  return data is Map ? data.cast<String, dynamic>() : null;
}

/// `GET copier/invite/status` → `{enabled, default_visibility}`.
class CopyTradingInviteStatus {
  final bool enabled;
  final String defaultVisibility;

  const CopyTradingInviteStatus({
    required this.enabled,
    required this.defaultVisibility,
  });

  static const disabled =
      CopyTradingInviteStatus(enabled: false, defaultVisibility: 'public');

  factory CopyTradingInviteStatus.fromJson(Map<String, dynamic> json) {
    final visibility = _toStr(json['default_visibility']).toLowerCase();
    return CopyTradingInviteStatus(
      enabled: json['enabled'] == true,
      defaultVisibility: visibility == 'private' ? 'private' : 'public',
    );
  }
}

/// `invite` object of the visibility response. `""` for a public master.
class CopyTradingMasterInvite {
  final String code;
  final String status;
  final String createdAt;
  final int redeemedCount;

  /// `""`, `master` or `staff`.
  final String disabledBy;
  final String disabledAt;

  const CopyTradingMasterInvite({
    required this.code,
    required this.status,
    required this.createdAt,
    required this.redeemedCount,
    required this.disabledBy,
    required this.disabledAt,
  });

  bool get isActive => status.toLowerCase() == 'active';
  bool get disabledByStaff => disabledBy.toLowerCase() == 'staff';

  /// Returns null for `""` / anything that is not an object.
  static CopyTradingMasterInvite? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final json = raw.cast<String, dynamic>();
    final code = _toStr(json['code']);
    if (code.isEmpty) return null;
    return CopyTradingMasterInvite(
      code: code,
      status: _toStr(json['status']),
      createdAt: _toStr(json['created_at']),
      redeemedCount: _toInt(json['redeemed_count']),
      disabledBy: _toStr(json['disabled_by']),
      disabledAt: _toStr(json['disabled_at']),
    );
  }
}

/// `GET/PUT master/visibility` and the invite-code actions all return this.
class CopyTradingMasterVisibility {
  final bool enabled;
  final String visibility;
  final CopyTradingMasterInvite? invite;
  final int accessCount;

  const CopyTradingMasterVisibility({
    required this.enabled,
    required this.visibility,
    required this.invite,
    required this.accessCount,
  });

  bool get isPrivate => visibility == 'private';

  factory CopyTradingMasterVisibility.fromJson(Map<String, dynamic> json) {
    final visibility = _toStr(json['visibility']).toLowerCase();
    return CopyTradingMasterVisibility(
      enabled: json['enabled'] == true,
      visibility: visibility == 'private' ? 'private' : 'public',
      invite: CopyTradingMasterInvite.tryParse(json['invite']),
      accessCount: _toInt(json['access_count']),
    );
  }
}

/// `POST copier/invite/redeem` → `{master_code, master_nickname, already_had_access}`.
class CopyTradingInviteRedeemResult {
  final String masterCode;
  final String masterNickname;
  final bool alreadyHadAccess;

  const CopyTradingInviteRedeemResult({
    required this.masterCode,
    required this.masterNickname,
    required this.alreadyHadAccess,
  });

  factory CopyTradingInviteRedeemResult.fromJson(Map<String, dynamic> json) {
    return CopyTradingInviteRedeemResult(
      masterCode: _toStr(json['master_code']),
      masterNickname: _toStr(json['master_nickname']),
      alreadyHadAccess: json['already_had_access'] == true,
    );
  }
}

/// `is_private` on list rows, plan rows and the master profile.
bool copyTradingIsPrivate(Map<String, dynamic> json) =>
    json['is_private'] == true;

/// Copier-side calls: feature switch and invite redeem.
class CopyTradingInviteApi {
  CopyTradingInviteApi._();

  /// Any failure counts as "feature off" so the box and the choice stay hidden.
  static Future<CopyTradingInviteStatus> fetchStatus() async {
    try {
      final res = await ApiService.get(
        endpoint: ApiConstants.copyTradingCopierInviteStatus,
        queryParameters: {'_t': DateTime.now().millisecondsSinceEpoch.toString()},
      );
      final data = res.success ? _dataMap(res) : null;
      if (data == null) return CopyTradingInviteStatus.disabled;
      return CopyTradingInviteStatus.fromJson(data);
    } catch (_) {
      return CopyTradingInviteStatus.disabled;
    }
  }

  /// Returns the result on success; otherwise throws the server message
  /// (e.g. "Invalid or expired invite code", "Too Many Attempts.").
  static Future<CopyTradingInviteRedeemResult> redeem(String code) async {
    final res = await ApiService.post(
      endpoint: ApiConstants.copyTradingCopierInviteRedeem,
      data: {'code': code.trim()},
    );
    final data = res.success ? _dataMap(res) : null;
    if (data == null) {
      final message = res.message ?? '';
      // 429 from the 10-per-minute throttle arrives as "Too Many Attempts."
      if (message.toLowerCase().contains('too many attempts')) {
        throw CopyTradingInviteException(
          TranslationUtils.tr('copy_trading_invite_too_many_tries'),
        );
      }
      throw CopyTradingInviteException(
        message.isNotEmpty
            ? message
            : TranslationUtils.tr('copy_trading_invite_invalid_code'),
      );
    }
    final result = CopyTradingInviteRedeemResult.fromJson(data);
    if (result.masterCode.isEmpty) {
      throw CopyTradingInviteException(
        TranslationUtils.tr('copy_trading_invalid_response'),
      );
    }
    return result;
  }
}

class CopyTradingInviteException implements Exception {
  final String message;
  const CopyTradingInviteException(this.message);

  @override
  String toString() => message;
}

/// Master dashboard "Profile visibility" card.
class CopyTradingMasterVisibilityController extends GetxController {
  final RxBool isLoading = false.obs;
  final RxBool isActionRunning = false.obs;
  final RxString errorMessage = ''.obs;
  final Rxn<CopyTradingMasterVisibility> visibility =
      Rxn<CopyTradingMasterVisibility>();

  /// Card is shown only for an approved master with the broker switch on.
  bool get isCardVisible => visibility.value?.enabled == true;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    isLoading.value = true;
    errorMessage.value = '';
    try {
      final res = await ApiService.get(
        endpoint: ApiConstants.copyTradingMasterVisibility,
        queryParameters: {'_t': DateTime.now().millisecondsSinceEpoch.toString()},
      );
      final data = res.success ? _dataMap(res) : null;
      if (data != null) {
        visibility.value = CopyTradingMasterVisibility.fromJson(data);
        return;
      }
      // 404 "Master not found" = not an approved master → hide the card.
      final notFound =
          (res.message ?? '').toLowerCase().contains('master not found');
      if (!notFound && visibility.value != null) {
        errorMessage.value = res.message ??
            TranslationUtils.tr('copy_trading_visibility_load_failed');
      }
      if (notFound) visibility.value = null;
    } catch (e) {
      if (visibility.value != null) {
        errorMessage.value =
            '${TranslationUtils.tr('copy_trading_visibility_load_failed')}: $e';
      }
    } finally {
      isLoading.value = false;
    }
  }

  Future<ApiResponse> setVisibility(String value) => _run(
        () => ApiService.put(
          endpoint: ApiConstants.copyTradingMasterVisibility,
          data: {'visibility': value},
        ),
      );

  Future<ApiResponse> regenerateCode() => _run(
        () => ApiService.post(
          endpoint: ApiConstants.copyTradingMasterInviteRegenerate,
          data: <String, dynamic>{},
        ),
      );

  Future<ApiResponse> disableCode() => _run(
        () => ApiService.post(
          endpoint: ApiConstants.copyTradingMasterInviteDisable,
          data: <String, dynamic>{},
        ),
      );

  Future<ApiResponse> enableCode() => _run(
        () => ApiService.post(
          endpoint: ApiConstants.copyTradingMasterInviteEnable,
          data: <String, dynamic>{},
        ),
      );

  Future<ApiResponse> _run(Future<ApiResponse> Function() call) async {
    isActionRunning.value = true;
    try {
      final res = await call();
      final data = res.success ? _dataMap(res) : null;
      if (data != null) {
        visibility.value = CopyTradingMasterVisibility.fromJson(data);
      }
      return res;
    } catch (e) {
      return ApiResponse.error(
        '${TranslationUtils.tr('copy_trading_visibility_action_failed')}: $e',
      );
    } finally {
      isActionRunning.value = false;
    }
  }
}
