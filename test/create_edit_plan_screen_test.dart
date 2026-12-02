import 'package:crm_app/constants/color.dart';
import 'package:crm_app/screens/ibm/presentation/pages/create_edit_plan_screen.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

Finder _rateFields() => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.hintText == '0.00',
);

/// Opens the create screen on a 360dp phone and goes to Groups & Rates.
Future<void> _openGroupsTab(
  WidgetTester tester, {
  TextDirection direction = TextDirection.ltr,
}) async {
  Get.put(LanguageService());
  tester.view.physicalSize = const Size(360 * 3, 780 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(375, 812),
      builder:
          (_, __) => GetMaterialApp(
            builder:
                (_, child) =>
                    Directionality(textDirection: direction, child: child!),
            home: const CreateEditPlanScreen(),
          ),
    ),
  );
  // No backend in tests: let the real request fail so the screen falls
  // back to its built-in groups.
  for (var i = 0; i < 50; i++) {
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();

  await tester.tap(find.byType(Tab).at(1));
  await tester.pumpAndSettle();
}

Future<void> _addFirstGroup(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.add_rounded).first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'groups and rate rows fit a 360dp phone; copy to all fills rows',
    (tester) async {
      await _openGroupsTab(tester);
      await _addFirstGroup(tester);

      // The first fallback group has 4 categories, one with a $5 cap.
      expect(_rateFields(), findsNWidgets(4));
      await tester.enterText(_rateFields().first, '8');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.copy_all_rounded));
      await tester.pumpAndSettle();

      for (var i = 0; i < 4; i++) {
        final field = tester.widget<TextField>(_rateFields().at(i));
        expect(field.controller!.text, '8');
      }
      // Only the $5 row is over its cap.
      expect(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.errorText != null,
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('dark mode, right-to-left: fits, and group badges stay visible', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await _openGroupsTab(tester, direction: TextDirection.rtl);
    expect(AppColors.isDarkMode, isTrue);

    // A group that is not added yet must not blend into its dark card.
    final badge = tester.widget<AnimatedContainer>(
      find
          .ancestor(
            of: find.byIcon(Icons.layers_outlined).first,
            matching: find.byType(AnimatedContainer),
          )
          .first,
    );
    expect((badge.decoration! as BoxDecoration).color, isNot(AppColors.card));

    await _addFirstGroup(tester);
    expect(_rateFields(), findsNWidgets(4));
  });
}
