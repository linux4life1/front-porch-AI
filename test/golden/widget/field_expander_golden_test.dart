// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// First-release field expander: the shared inline ExpandableTextField and the
// open full-page editor. Porch light/dark plus the non-Porch Midnight dark and
// High Contrast light/dark pairs. The full editor lives in the Navigator
// overlay, so its capture wraps the MaterialApp in the golden RepaintBoundary.

@Tags(['golden'])
@TestOn('linux')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

import '../support/creator_test_support.dart';
import '../support/golden_app.dart';

const List<GoldenTheme> _themes = <GoldenTheme>[
  (theme: AppThemeId.porch, brightness: Brightness.light),
  (theme: AppThemeId.porch, brightness: Brightness.dark),
  (theme: AppThemeId.midnight, brightness: Brightness.dark),
  (theme: AppThemeId.highContrast, brightness: Brightness.light),
  (theme: AppThemeId.highContrast, brightness: Brightness.dark),
];

const Key _surfaceKey = Key('field-expander-golden-root');

const String _prose =
    'Misty Harbor wakes under a low grey sky, its quays slick with rain.\n\n'
    'By noon the market bells compete with the foghorn, and every stall keeps '
    'one ear on the lighthouse road.';

void main() {
  setupPathProviderMock();

  testWidgets(
    'ExpandableTextField — inline trigger on the standard label row',
    (tester) async {
      final controller = TextEditingController(text: _prose);
      addTearDown(controller.dispose);
      await expectThemedGoldens(
        tester,
        child: SizedBox(
          width: 520,
          child: ExpandableTextField(
            controller: controller,
            label: 'Description (place prose)',
            hint: 'Describe the place...',
            maxLines: 3,
          ),
        ),
        group: 'field_expander',
        name: 'inline',
        surface: const Size(580, 260),
        themes: _themes,
      );
      expect(find.byType(ExpandableTextField), findsOneWidget);
      expect(
        find.byTooltip('Expand Description (place prose)'),
        findsOneWidget,
      );
    },
  );

  testWidgets('ExpandableTextField — open full-page editor', (tester) async {
    const size = Size(900, 700);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final t in _themes) {
      final controller = TextEditingController(text: _prose);
      await tester.pumpWidget(
        RepaintBoundary(
          key: _surfaceKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.build(
              palettes: t.theme.palettes,
              brightness: t.brightness,
            ),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 520,
                  child: ExpandableTextField(
                    controller: controller,
                    label: 'Description (place prose)',
                    hint: 'Describe the place...',
                    maxLines: 3,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Expand Description (place prose)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(Dialog), findsOneWidget);
      expect(
        find.descendant(of: find.byType(Dialog), matching: find.text('Cancel')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(Dialog), matching: find.text('Apply')),
        findsOneWidget,
      );

      await expectLater(
        find.byKey(_surfaceKey),
        matchesGoldenFile(
          '_goldens/field_expander/${goldenStem('full_editor', t)}.png',
        ),
      );

      await tester.tap(
        find.descendant(of: find.byType(Dialog), matching: find.text('Cancel')),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });
}
