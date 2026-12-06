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

@Tags(['golden'])
@TestOn('linux')
library;

// T2 batch D, row 16 — leaf widgets II: RealismFormSection (enabled state,
// all required params as no-ops), NeedsFormSection (enabled with every
// per-need baseline set), SliderWithInput (mid-range float), StyledDropdown
// (three string options) and NsfwToggle (off + on). All prop-only: none of
// them reads a provider at build time, so no fake tree is needed beyond the
// path_provider mock the house rule requires. The pre-#788 versions of these
// bodies are in git history (leaf_widgets_golden_test.dart); this file runs
// on the REBUILT harness and keeps the orphaned `leaf_widgets` baseline group
// so the regenerated PNGs overwrite it in place.
//
// The two form sections are the tall surfaces (1400 / 1200 px): the old
// 900px NeedsFormSection box overflowed by ~139px once the pace segment and
// the per-need toggles landed, so the surfaces carry the grown heights.
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/ui/widgets/needs_form_section.dart';
import 'package:front_porch_ai/ui/widgets/nsfw_toggle.dart';
import 'package:front_porch_ai/ui/widgets/realism_form_section.dart';
import 'package:front_porch_ai/ui/widgets/slider_with_input.dart';
import 'package:front_porch_ai/ui/widgets/styled_dropdown.dart';

import '../support/creator_test_support.dart';
import '../support/golden_app.dart';

/// The enabled RealismFormSection fixture — every required param, every
/// callback a no-op (the old leaf_widgets_golden_test.dart fixture).
Widget _realismForm() => RealismFormSection(
  enabled: true,
  onEnabledChanged: (_) {},
  timeOfDay: 'evening',
  onTimeOfDayChanged: (_) {},
  dayCount: 3,
  onDayCountChanged: (_) {},
  shortTermBond: 120,
  onShortTermBondChanged: (_) {},
  longTermBond: 60,
  onLongTermBondChanged: (_) {},
  trustLevel: 40,
  onTrustLevelChanged: (_) {},
  emotion: 'neutral',
  onEmotionChanged: (_) {},
  emotionIntensity: 'moderate',
  onEmotionIntensityChanged: (_) {},
  chaosModeEnabled: false,
  onChaosModeChanged: (_) {},
  realismVerificationEnabled: true,
  onRealismVerificationChanged: (_) {},
);

/// The enabled NeedsFormSection fixture — every baseline set, every callback
/// a no-op (the old leaf_widgets_golden_test.dart fixture).
Widget _needsForm() => NeedsFormSection(
  enabled: true,
  onEnabledChanged: (_) {},
  enjoysLowHygiene: false,
  onEnjoysLowHygieneChanged: (_) {},
  baselineHunger: 70,
  onBaselineHungerChanged: (_) {},
  baselineBladder: 55,
  onBaselineBladderChanged: (_) {},
  baselineEnergy: 80,
  onBaselineEnergyChanged: (_) {},
  baselineSocial: 45,
  onBaselineSocialChanged: (_) {},
  baselineFun: 65,
  onBaselineFunChanged: (_) {},
  baselineHygiene: 75,
  onBaselineHygieneChanged: (_) {},
  baselineComfort: 60,
  onBaselineComfortChanged: (_) {},
);

void main() {
  // StorageService's constructor kicks off an async _init() that resolves
  // path_provider; without the mock that future rejects with a
  // MissingPluginException and fails the test even though no build-time read
  // ever touched the result. House rule: every golden suite calls it.
  setupPathProviderMock();

  testWidgets('RealismFormSection — enabled state', (tester) async {
    await expectThemedGoldens(
      tester,
      child: SizedBox(width: 520, child: _realismForm()),
      group: 'leaf_widgets',
      name: 'realism_form_section',
      surface: const Size(580, 1400),
    );
    expect(find.byType(RealismFormSection), findsOneWidget);
    expect(find.text('Enable Realism Engine'), findsOneWidget);
    // Every enabled section header renders.
    expect(find.text('Time & Day'), findsOneWidget);
    expect(find.text('Relationship'), findsOneWidget);
    expect(find.text('Starting Emotion'), findsOneWidget);
    expect(find.text('Optional Features'), findsOneWidget);
  });

  testWidgets('NeedsFormSection — enabled with all baselines', (tester) async {
    await expectThemedGoldens(
      tester,
      child: SizedBox(width: 520, child: _needsForm()),
      group: 'leaf_widgets',
      name: 'needs_form_section',
      surface: const Size(580, 1200),
    );
    expect(find.byType(NeedsFormSection), findsOneWidget);
    // The section title and the master toggle row share this label.
    expect(find.text('Needs Simulation'), findsNWidgets(2));
    // The first and last per-need sliders bracket the set.
    expect(find.text('Hunger'), findsOneWidget);
    expect(find.text('Comfort'), findsOneWidget);
  });

  testWidgets('SliderWithInput — mid-range float', (tester) async {
    await expectThemedGoldens(
      tester,
      // SliderWithInput requires a BuildContext constructor param (used for
      // theming in callbacks). Builder provides it from the live widget tree.
      child: Builder(
        builder: (ctx) => SliderWithInput(
          label: 'Temperature',
          value: 0.75,
          min: 0.0,
          max: 2.0,
          onChanged: (_) {},
          context: ctx,
          divisions: 20,
          tooltip: 'Sampling temperature',
        ),
      ),
      group: 'leaf_widgets',
      name: 'slider_with_input',
      surface: const Size(460, 100),
    );
    expect(find.byType(SliderWithInput), findsOneWidget);
    expect(find.text('Temperature'), findsOneWidget);
  });

  testWidgets('StyledDropdown — three string options', (tester) async {
    await expectThemedGoldens(
      tester,
      child: StyledDropdown<String>(
        value: 'morning',
        items: const [
          DropdownMenuItem(value: 'dawn', child: Text('Dawn')),
          DropdownMenuItem(value: 'morning', child: Text('Morning')),
          DropdownMenuItem(value: 'evening', child: Text('Evening')),
        ],
        onChanged: null,
        width: 240,
      ),
      group: 'leaf_widgets',
      name: 'styled_dropdown',
      surface: const Size(300, 80),
    );
    expect(find.byType(StyledDropdown<String>), findsOneWidget);
    // The selected option's label is what paints at rest.
    expect(find.text('Morning'), findsOneWidget);
    expect(find.text('Dawn'), findsNothing);
  });

  testWidgets('NsfwToggle — off state', (tester) async {
    await expectThemedGoldens(
      tester,
      child: NsfwToggle(
        value: false,
        accentColor: Colors.deepPurpleAccent,
        onChanged: (_) {},
      ),
      group: 'leaf_widgets',
      name: 'nsfw_toggle_off',
      surface: const Size(360, 90),
    );
    expect(find.byType(NsfwToggle), findsOneWidget);
    expect(find.text('Enable NSFW Options'), findsOneWidget);
    expect(find.text('Unlock intimate character details'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets('NsfwToggle — on state', (tester) async {
    await expectThemedGoldens(
      tester,
      child: NsfwToggle(
        value: true,
        accentColor: Colors.deepPurpleAccent,
        onChanged: (_) {},
      ),
      group: 'leaf_widgets',
      name: 'nsfw_toggle_on',
      surface: const Size(360, 90),
    );
    expect(find.byType(NsfwToggle), findsOneWidget);
    expect(find.text('Enable NSFW Options'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });
}
