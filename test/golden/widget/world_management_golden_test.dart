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

// T2 batch D, row 18 — WorldManagementPage, the Living Worlds library. The
// ledger row is the empty world list; a second body seeds one place world
// (with a one-entry lorebook) so the populated path is pinned too: the hero
// header's count chips, the stats section (which the empty state skips
// entirely), the "Worlds (1)" section label and the WorldPlaceCard
// (gradient cover + initial, name, description, "Add a place inside",
// entry-count tag). Empty-vs-seeded are deliberately different renders —
// neither body can degrade into the other's duplicate pixels.
//
// The page's only build-time dependency is WorldRepository (Consumer); the
// house FakeWorldRepository mirrors the real placeWorlds filter and the
// chain/climate lookups the cards read. The pre-#788 version of the empty
// body is in git history (pages_golden_test.dart); this file runs on the
// REBUILT harness and keeps the orphaned `pages` baseline group so the
// regenerated PNGs overwrite it in place.
//
// settle: false — the hero header runs AnimationController.repeat() for its
// glow, which blocks pumpAndSettle forever (the old suite's reason, still
// true at HEAD). The fixed 2×50 ms pump schedule makes the captured glow
// value deterministic.
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/world_repository.dart';
import 'package:front_porch_ai/ui/pages/world_management_page.dart';

import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

/// One top-level place world with a single lorebook entry. The explicit id
/// keeps every derived widget key deterministic.
World _worldFixture() => World(
  id: 'misty-harbor',
  name: 'Misty Harbor',
  description: 'A fog-wrapped port town where every rumor costs a coin.',
  lorebook: Lorebook(
    entries: [
      LorebookEntry(
        name: 'Harbor rumors',
        content: 'The lighthouse keeper has not answered in three days.',
      ),
    ],
  ),
);

void main() {
  // StorageService's constructor kicks off an async _init() that resolves
  // path_provider; without the mock that future rejects with a
  // MissingPluginException and fails the test even though no build-time read
  // ever touched the result. House rule: every golden suite calls it.
  setupPathProviderMock();

  testWidgets('WorldManagementPage — empty world list', (tester) async {
    final worldRepo = FakeWorldRepository();
    addTearDown(worldRepo.dispose);

    await expectThemedGoldens(
      tester,
      child: ChangeNotifierProvider<WorldRepository>.value(
        value: worldRepo,
        child: const WorldManagementPage(),
      ),
      group: 'pages',
      name: 'world_management',
      surface: const Size(1280, 900),
      // AnimationController.repeat() drives the header glow — pumpAndSettle
      // blocks on the perpetual ticker.
      settle: false,
    );
    expect(find.byType(WorldManagementPage), findsOneWidget);
    expect(find.text('World Management'), findsOneWidget);
    // The hero chips count zero; the stats section skips itself entirely.
    expect(find.text('0 worlds'), findsOneWidget);
    expect(find.text('0 lore entries'), findsOneWidget);
    expect(find.text('Worlds (0)'), findsOneWidget);
    expect(find.text('Custom climates'), findsNothing);
  });

  testWidgets('WorldManagementPage — seeded world', (tester) async {
    final worldRepo = FakeWorldRepository([_worldFixture()]);
    addTearDown(worldRepo.dispose);

    await expectThemedGoldens(
      tester,
      child: ChangeNotifierProvider<WorldRepository>.value(
        value: worldRepo,
        child: const WorldManagementPage(),
      ),
      group: 'pages',
      name: 'world_management_seeded',
      surface: const Size(1280, 900),
      settle: false,
    );
    expect(find.byType(WorldManagementPage), findsOneWidget);
    // Hero chip flips to the singular, the stats section appears, and the
    // card paints name + description under the gradient cover.
    expect(find.text('1 world'), findsOneWidget);
    expect(find.text('Worlds (1)'), findsOneWidget);
    expect(find.text('Misty Harbor'), findsOneWidget);
    expect(
      find.text('A fog-wrapped port town where every rumor costs a coin.'),
      findsOneWidget,
    );
    expect(find.text('Custom climates'), findsOneWidget);
    expect(find.text('1 entry'), findsOneWidget);
  });
}
