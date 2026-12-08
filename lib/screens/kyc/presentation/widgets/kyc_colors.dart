import 'package:crm_app/brands/brand_resolver.dart';
import 'package:crm_app/brands/celestial/celestial_theme.dart';
import 'package:crm_app/brands/meta/meta_theme.dart';
import 'package:crm_app/constants/color.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// KYC colours: the MT5 palette on Celestial and Meta children, [AppColors]
/// on every other parent. Status colours (green/yellow/red) stay on [AppColors].
class KycColors {
  KycColors.of(this._context) : _parent = _activeParent();

  final BuildContext _context;
  final String _parent;

  static String _activeParent() =>
      Get.isRegistered<BrandResolver>()
          ? Get.find<BrandResolver>().activeUiParent
          : '';

  bool get _isDark => Theme.of(_context).brightness == Brightness.dark;

  Color _pick(
    Color Function(BuildContext) celestial,
    Color Function(BuildContext) meta,
    Color fallback,
  ) => switch (_parent) {
    'celestial' => celestial(_context),
    'meta' => meta(_context),
    _ => fallback,
  };

  Color get primary => _pick(CelTheme.buy, MetaTheme.buy, AppColors.primary);

  Color get onPrimary =>
      primary.computeLuminance() > 0.5
          ? AppColors.pureBlack
          : AppColors.pureWhite;

  Color get textPrimary =>
      _pick(CelTheme.mainText, MetaTheme.mainText, AppColors.textPrimary);

  Color get textSecondary =>
      _pick(CelTheme.subText, MetaTheme.subText, AppColors.textSecondary);

  Color get textGrey =>
      _pick(CelTheme.subText, MetaTheme.subText, AppColors.textGrey);

  Color get icongrey =>
      _pick(CelTheme.subText, MetaTheme.subText, AppColors.icongrey);

  Color get border =>
      _pick(CelTheme.divider, MetaTheme.divider, AppColors.border);

  Color get card => _pick(CelTheme.card, MetaTheme.card, AppColors.card);

  Color get scaffold => _pick(CelTheme.bg, MetaTheme.bg, AppColors.scaffold);

  Color get surface =>
      _pick(CelTheme.softBg, MetaTheme.softBg, AppColors.surface);

  Color get textFieldBg =>
      _pick(CelTheme.softBg, MetaTheme.softBg, AppColors.textFieldBg);

  Color get shadow {
    if (_parent != 'celestial' && _parent != 'meta') return AppColors.shadow;
    // Same soft card shadow the Celestial/Meta settings screens use.
    return Colors.black.withValues(alpha: _isDark ? 0.35 : 0.06);
  }
}
