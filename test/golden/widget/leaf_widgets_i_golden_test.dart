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

// T2 batch D, row 15 — leaf widgets I: NeedsBar (healthy / critical / mini),
// NeedsGrid (full 7-need set), FixationChip (compact + expanded with
// lifespan) and RealismProgressRow (positive bond "Close" tier + negative
// trust). Every one is a prop-only StatelessWidget: no provider tree, no
// perpetual ticker (the progress bars are determinate), so pumpAndSettle is
// safe. The pre-#788 versions of these bodies are in git history
// (needs_bar_golden_test.dart and leaf_widgets_golden_test.dart); this file
// runs on the REBUILT harness and keeps the orphaned `needs_bar` and
// `leaf_widgets` baseline groups so the regenerated PNGs overwrite them in
// place.
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/ui/widgets/fixation_chip.dart';
import 'package:front_porch_ai/ui/widgets/needs_bar.dart';
import 'package:front_porch_ai/ui/widgets/realism_progress_row.dart';

import '../support/creator_test_support.dart';
import '../support/golden_app.dart';

void main() {
  // StorageService's constructor kicks off an async _init() that resolves
  // path_provider; without the mock that future rejects with a
  // MissingPluginException and fails the test even though no build-time read
  // ever touched the result. House rule: every golden suite calls it.
  setupPathProviderMock();

  testWidgets('NeedsBar — healthy value', (tester) async {
    await expectThemedGoldens(
      tester,
      child: const SizedBox(
        width: 360,
        child: NeedsBar(need: 'hunger', value: 72, reason: 'ate recently'),
      ),
      group: 'needs_bar',
      name: 'bar_healthy',
      surface: const Size(420, 220),
    );
    expect(find.byType(NeedsBar), findsOneWidget);
    expect(find.text('Hunger'), findsOneWidget);
    expect(find.text('72%'), findsOneWidget);
  });

  testWidgets('NeedsBar — critical value', (tester) async {
    await expectThemedGoldens(
      tester,
      child: const SizedBox(
        width: 360,
        child: NeedsBar(need: 'bladder', value: 4, reason: 'desperate'),
      ),
      group: 'needs_bar',
      name: 'bar_critical',
      surface: const Size(420, 220),
    );
    expect(find.byType(NeedsBar), findsOneWidget);
    expect(find.text('Bladder'), findsOneWidget);
    // Critical values render the percentage in the negative accent.
    expect(find.text('4%'), findsOneWidget);
  });

  testWidgets('NeedsBar — mini variant', (tester) async {
    await expectThemedGoldens(
      tester,
      child: const SizedBox(
        width: 160,
        child: NeedsBar(need: 'energy', value: 30, mini: true),
      ),
      group: 'needs_bar',
      name: 'bar_mini',
      surface: const Size(220, 120),
    );
    expect(find.byType(NeedsBar), findsOneWidget);
    // The mini variant drops the label and the percent sign.
    expect(find.text('30'), findsOneWidget);
    expect(find.text('30%'), findsNothing);
  });

  testWidgets('NeedsGrid — full 7-need set', (tester) async {
    await expectThemedGoldens(
      tester,
      child: const SizedBox(
        width: 380,
        child: NeedsGrid(
          needs: {
            'hunger': 75,
            'bladder': 10,
            'energy': 55,
            'social': 40,
            'fun': 88,
            'hygiene': 62,
            'comfort': 30,
          },
        ),
      ),
      group: 'needs_bar',
      name: 'grid_full',
      surface: const Size(440, 420),
    );
    expect(find.byType(NeedsGrid), findsOneWidget);
    // The grid sorts most-urgent-first and renders one bar per need.
    expect(find.byType(NeedsBar), findsNWidgets(7));
    expect(find.text('Bladder'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
    expect(find.text('Fun'), findsOneWidget);
  });

  testWidgets('FixationChip — compact', (tester) async {
    await expectThemedGoldens(
      tester,
      child: const FixationChip(topic: 'mystery novels', compact: true),
      group: 'leaf_widgets',
      name: 'fixation_chip_compact',
      surface: const Size(250, 60),
    );
    expect(find.byType(FixationChip), findsOneWidget);
    expect(find.text('Fixated: mystery novels'), findsOneWidget);
  });

  testWidgets('FixationChip — expanded with lifespan', (tester) async {
    await expectThemedGoldens(
      tester,
      child: const FixationChip(
        topic: 'stargazing together',
        lifespan: 8,
        compact: false,
      ),
      group: 'leaf_widgets',
      name: 'fixation_chip_expanded',
      surface: const Size(300, 100),
    );
    expect(find.byType(FixationChip), findsOneWidget);
    expect(find.text('CURRENT FIXATION'), findsOneWidget);
    expect(find.text('stargazing together · 8t'), findsOneWidget);
  });

  testWidgets('RealismProgressRow — positive bond Close tier', (tester) async {
    await expectThemedGoldens(
      tester,
      child: const RealismProgressRow(
        label: 'Bond',
        value: 120,
        tier: 3,
        tierName: 'Close',
        color: Colors.pinkAccent,
        icon: Icons.favorite,
      ),
      group: 'leaf_widgets',
      name: 'realism_progress_positive',
      surface: const Size(440, 80),
    );
    expect(find.byType(RealismProgressRow), findsOneWidget);
    expect(find.text('Bond: Close'), findsOneWidget);
    expect(find.text('120/300'), findsOneWidget);
  });

  testWidgets('RealismProgressRow — negative trust red', (tester) async {
    await expectThemedGoldens(
      tester,
      child: const RealismProgressRow(
        label: 'Trust',
        value: -60,
        tier: -2,
        tierName: 'Suspicious',
        color: Colors.redAccent,
        icon: Icons.shield_outlined,
      ),
      group: 'leaf_widgets',
      name: 'realism_progress_negative',
      surface: const Size(440, 80),
    );
    expect(find.byType(RealismProgressRow), findsOneWidget);
    expect(find.text('Trust: Suspicious'), findsOneWidget);
    // Negative values display the absolute magnitude against the range.
    expect(find.text('60/300'), findsOneWidget);
  });
}
