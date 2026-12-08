import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crm_app/constants/color.dart';
import 'package:crm_app/flavor_config.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    FlavorConfig.reset();
    binding.platformDispatcher.clearPlatformBrightnessTestValue();
  });

  group('giivaa brand background/text colours', () {
    test('config carries the dark background and light text', () {
      final config = FlavorConfig.activate(Flavor.giivaa);
      expect(config.darkBackgroundColor, const Color(0xFF111827));
      expect(config.lightTextColor, const Color(0xFF0A0E17));
      expect(config.lightBackgroundColor, isNull);
      expect(config.darkTextColor, isNull);
    });

    test('light mode uses the brand text colour on a white scaffold', () {
      binding.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      FlavorConfig.activate(Flavor.giivaa);
      expect(AppColors.textPrimary, const Color(0xFF0A0E17));
      expect(AppColors.scaffold, const Color(0xFFFFFFFF));
    });

    test('dark mode uses the brand background and lifts cards from it', () {
      binding.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      FlavorConfig.activate(Flavor.giivaa);
      expect(AppColors.scaffold, const Color(0xFF111827));
      expect(AppColors.surface, const Color(0xFF111827));
      expect(AppColors.primary, const Color(0xFFF0D57E));
      expect(AppColors.textPrimary, const Color(0xFFFFFFFF));
      expect(
        AppColors.card,
        Color.lerp(const Color(0xFF111827), const Color(0xFFFFFFFF), 0.06),
      );
    });
  });

  test('brands without overrides keep the default colours', () {
    binding.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    FlavorConfig.activate(Flavor.vantage);
    expect(AppColors.scaffold, const Color(0xFF121212));
    expect(AppColors.card, const Color(0xFF2C2C2C));
    expect(AppColors.surface, const Color(0xFF000000));
    expect(AppColors.textPrimary, const Color(0xFFFFFFFF));
  });
}
