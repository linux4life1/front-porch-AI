// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

// Shared widget-golden harness. Every widget golden renders through
// [expectThemedGoldens] so the suite scales: one deterministic surface, the
// PRODUCTION theme (`AppTheme.build` — the same call the app makes, locked to
// the committed Inter TTFs by flutter_test_config.dart, so the goldens pin
// real typography and the real AppColors-backed palettes), and both light +
// dark themes captured so the mandated AppColors system is locked in both
// modes. Extra non-Porch themes (midnight, high contrast, …) can be added per
// test through [themes] — pixels enforcing CLAUDE.md's non-Porch-theme rule.
//
// PNGs are written relative to the calling test file under
// `_goldens/<group>/<name>.<light|dark>.png` for the default Porch pair
// (i.e. test/golden/widget/_goldens/); an extra theme captures
// `_goldens/<group>/<name>.<themeId>.<light|dark>.png`.
//
// QUALITY-GUARD NOTE: `expectThemedGoldens` lives in this file, so the
// test-quality census (test/quality/) cannot resolve it as an in-file helper
// and counts it as ZERO assertions in the calling body. Every golden test
// body must therefore also carry its own direct matcher(s) — e.g. a
// `find.byType(<the surface>)` proving the widget really rendered — or the
// guard fails the file. See test/golden/README.md.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/ui/theme/theme.dart';

const Key _rootKey = Key('golden-root');

/// One (theme, brightness) pair a golden is captured in.
typedef GoldenTheme = ({AppThemeId theme, Brightness brightness});

/// The default capture set: Porch light + Porch dark. Filenames stay the
/// historical `<name>.<light|dark>.png` pair; only extra themes introduce a
/// `<themeId>` segment.
const List<GoldenTheme> defaultGoldenThemes = <GoldenTheme>[
  (theme: AppThemeId.porch, brightness: Brightness.light),
  (theme: AppThemeId.porch, brightness: Brightness.dark),
];

/// The production font every golden locks to (the app's default; the TTFs are
/// committed under assets/fonts/inter/ and loaded by flutter_test_config).
const UiFont _goldenFont = UiFont.inter;

/// The production corner scale every golden locks to.
const UiCorners _goldenCorners = UiCorners.standard;

/// The baseline filename stem for [t]: the Porch pair keeps the historical
/// `<name>.<mode>` shape; every other theme inserts its key
/// (`<name>.<themeId>.<mode>`).
String goldenStem(String name, GoldenTheme t) {
  final mode = t.brightness == Brightness.light ? 'light' : 'dark';
  return t.theme == AppThemeId.porch
      ? '$name.$mode'
      : '$name.${t.theme.key}.$mode';
}

/// Pump [child] in a deterministic MaterialApp carrying the REAL app theme
/// ([AppTheme.build] with [theme]'s palettes) for the given [brightness] and
/// [surface] size, then settle.
///
/// Set [settle] to false for screens that own a perpetual ticker (e.g. a focused
/// text field's blinking cursor): `pumpAndSettle` would never return, so we pump
/// a couple of bounded frames instead — enough to lay out a static golden.
Future<void> pumpGolden(
  WidgetTester tester,
  Widget child, {
  required Brightness brightness,
  required Size surface,
  bool settle = true,
  AppThemeId theme = AppThemeId.porch,
}) async {
  tester.view.physicalSize = surface;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      // The production theme, not a bare ThemeData: the goldens pin what the
      // app actually paints (palettes, Inter text theme, corner shapes, and
      // the AppThemePalettes/AppCorners theme extensions the AppColors.*
      // helpers read through context).
      theme: AppTheme.build(
        palettes: theme.palettes,
        brightness: brightness,
        font: _goldenFont,
        corners: _goldenCorners,
      ),
      home: RepaintBoundary(
        key: _rootKey,
        child: Scaffold(
          body: Center(
            child: Padding(padding: const EdgeInsets.all(12), child: child),
          ),
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
  }
  // Fully decode any mounted images before the golden is captured. `pumpAndSettle`
  // does NOT await real async image-decode frames, so a golden that renders
  // `Image.asset`/`Image.file` thumbnails (e.g. the background picker grid)
  // would otherwise snapshot whatever decode stage it happened to reach — making
  // that golden flaky (the symptom: a light/dark pair where one variant captures
  // the decoded art and the other captures blanks). Precaching makes it stable.
  await _precacheMountedImages(tester);
  await tester.pump();
}

/// Synchronously force every [Image] currently in the tree to finish decoding so
/// image-heavy goldens are deterministic. No-op when the tree has no images.
/// Unresolved providers (e.g. `Image.network`, which fails under flutter_test)
/// are swallowed so they never hang or throw the capture.
Future<void> _precacheMountedImages(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      final image = element.widget as Image;
      await precacheImage(image.image, element, onError: (_, _) {});
    }
  });
}

/// Render [child] in every (theme, brightness) pair of [themes] (default: the
/// Porch light + dark pair) and assert each against its committed PNG golden.
/// Refresh intentional UI changes with `flutter test --tags golden
/// --update-goldens` on the Linux/CI image (ubuntu-24.04 — the pinned image the
/// baselines are authored on).
///
/// For tests that navigate a [StatefulWidget] via [afterPump], pass
/// [childBuilder] instead of [child]: it is called once per pass so each
/// pass gets a fresh widget instance (and therefore a fresh [State]).  Using a
/// plain [child] would reuse the same [State] across every pass, leaving
/// `_currentStep` or similar fields set to the value from the previous pass.
Future<void> expectThemedGoldens(
  WidgetTester tester, {
  Widget? child,
  Widget Function()? childBuilder,
  required String group,
  required String name,
  Size surface = const Size(420, 220),
  bool settle = true,
  List<GoldenTheme> themes = defaultGoldenThemes,
  Future<void> Function(WidgetTester tester)? afterPump,
}) async {
  assert(
    child != null || childBuilder != null,
    'Provide either child or childBuilder.',
  );
  for (final t in themes) {
    await pumpGolden(
      tester,
      childBuilder != null ? childBuilder() : child!,
      brightness: t.brightness,
      surface: surface,
      settle: settle,
      theme: t.theme,
    );
    // Optional interaction (e.g. expand a collapsible section) before capture.
    if (afterPump != null) {
      await afterPump(tester);
      await tester.pump(const Duration(milliseconds: 50));
    }
    await expectLater(
      find.byKey(_rootKey),
      matchesGoldenFile('_goldens/$group/${goldenStem(name, t)}.png'),
    );
  }
}
