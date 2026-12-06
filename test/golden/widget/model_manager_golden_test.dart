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

// T2 batch D, row 17 — ModelManagerPage, the My Models tab. The ledger row
// is the empty local list ("No models found" state); a second body seeds one
// Q4_K_M 8B model so the LocalModelCard row (quant chip, filename, size /
// VRAM / param chips, VRAM-usage bar) is pinned too — the empty state alone
// cannot catch a regression in the card the list actually renders.
//
// The page's three build-time Provider reads (ModelManager, HardwareService,
// StorageService.customModelsPath) are supplied by the house fakes:
// FakeModelManager carries a real empty-queue DownloadManager so the
// DownloadQueuePanel list getters resolve without IO (it renders
// SizedBox.shrink while the queue is empty), and its no-op refreshModels()
// keeps the post-frame call in initState harmless. The pre-#788 version of
// the empty body is in git history (pages_golden_test.dart); this file runs
// on the REBUILT harness and keeps the orphaned `pages` baseline group so the
// regenerated PNGs overwrite it in place.
//
// settle stays on: the tab bar and the filter TextField (unfocused) are the
// only moving parts, and neither ticks perpetually.
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/local_model_info.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/model_manager_page.dart';
import 'package:front_porch_ai/ui/widgets/local_model_card.dart';

import '../support/creator_test_support.dart';
import '../support/fakes_services.dart';
import '../support/fakes_storage.dart';
import '../support/golden_app.dart';

/// The seeded model — the old leaf_widgets_golden_test.dart fixture: an 8B
/// Q4_K_M GGUF, 4.5 GiB on disk, which the card's VRAM estimator turns into
/// a deterministic 38%-of-12-GB usage bar against FakeHardwareService's
/// seeded RTX 4070.
LocalModelInfo _modelFixture() => LocalModelInfo(
  path: '/models/llama-3-8B-Q4_K_M.gguf',
  filename: 'llama-3-8B-Q4_K_M.gguf',
  sizeBytes: 4_831_838_208,
  modified: DateTime(2026, 1, 1),
  paramCountB: 8.0,
);

void main() {
  // StorageService's constructor kicks off an async _init() that resolves
  // path_provider; without the mock that future rejects with a
  // MissingPluginException and fails the test even though no build-time read
  // ever touched the result. House rule: every golden suite calls it.
  setupPathProviderMock();

  testWidgets('ModelManagerPage — My Models tab, empty list', (tester) async {
    final modelManager = FakeModelManager();
    addTearDown(modelManager.dispose);
    final hardware = FakeHardwareService();
    addTearDown(hardware.dispose);
    final storage = FakeStorageService();
    addTearDown(storage.dispose);

    await expectThemedGoldens(
      tester,
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<ModelManager>.value(value: modelManager),
          ChangeNotifierProvider<HardwareService>.value(value: hardware),
          ChangeNotifierProvider<StorageService>.value(value: storage),
        ],
        child: const ModelManagerPage(),
      ),
      group: 'pages',
      name: 'model_manager',
      surface: const Size(1280, 900),
    );
    expect(find.byType(ModelManagerPage), findsOneWidget);
    expect(find.text('Model Manager'), findsOneWidget);
    expect(find.text('My Models'), findsOneWidget);
    // The fake's models path paints in the folder row.
    expect(find.text('/models'), findsOneWidget);
    expect(find.text('No models found'), findsOneWidget);
    expect(find.byType(LocalModelCard), findsNothing);
  });

  testWidgets('ModelManagerPage — seeded local model', (tester) async {
    final modelManager = FakeModelManager(localModels: [_modelFixture()]);
    addTearDown(modelManager.dispose);
    final hardware = FakeHardwareService();
    addTearDown(hardware.dispose);
    final storage = FakeStorageService();
    addTearDown(storage.dispose);

    await expectThemedGoldens(
      tester,
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<ModelManager>.value(value: modelManager),
          ChangeNotifierProvider<HardwareService>.value(value: hardware),
          ChangeNotifierProvider<StorageService>.value(value: storage),
        ],
        child: const ModelManagerPage(),
      ),
      group: 'pages',
      name: 'model_manager_seeded',
      surface: const Size(1280, 900),
    );
    expect(find.byType(ModelManagerPage), findsOneWidget);
    expect(find.byType(LocalModelCard), findsOneWidget);
    expect(find.text('llama-3-8B-Q4_K_M.gguf'), findsOneWidget);
    // The seeded list replaces the empty state.
    expect(find.text('No models found'), findsNothing);
  });
}
