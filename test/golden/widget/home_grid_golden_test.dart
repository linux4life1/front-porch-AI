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

// T2 batch A, row 4 — the home-screen character grid, the primary visible
// surface of home_page.dart. The full HomePage widget reads ~10 providers and
// is too heavy to pump as a monolith, so this covers the reusable
// CharacterCardGrid component directly (it receives all data as constructor
// parameters; its async folder-preview helper reads CharacterRepository from
// the provider tree, which never fires during a static golden). The pre-#788
// version of this file is in git history; this one runs on the REBUILT harness
// and carries the full theme matrix CLAUDE.md mandates for this surface:
// Porch light + dark, PLUS Midnight dark and High Contrast light + dark.
//
// Two cases:
//   grid_empty  — no characters: shows the "empty library" prompt
//   grid_cards  — 3 seeded characters: name labels, tag chips, placeholder
//                 avatar icons, and the grid header with sort/scale controls
//
// FakeCharacterRepository / FakeFolderService / FakeGroupChatRepository supply
// the three repo dependencies the widget holds.
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart'
    show CharacterCardGrid, FolderDialogAction, SearchScope;

import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

/// The theme matrix for this surface: the default Porch light+dark pair plus
/// Midnight dark and High Contrast light+dark (COVERAGE.md row 4).
const _themeMatrix = <GoldenTheme>[
  (theme: AppThemeId.porch, brightness: Brightness.light),
  (theme: AppThemeId.porch, brightness: Brightness.dark),
  (theme: AppThemeId.midnight, brightness: Brightness.dark),
  (theme: AppThemeId.highContrast, brightness: Brightness.light),
  (theme: AppThemeId.highContrast, brightness: Brightness.dark),
];

/// Sync StorageService (defaults only): the grid reads no setting that the
/// golden depends on; the async init is irrelevant here.
StorageService _storage() {
  SharedPreferences.setMockInitialValues({});
  return StorageService();
}

/// Build a [CharacterCardGrid] with all no-op callbacks — callers only need to
/// supply repo, folderService, groupRepo, and the character list.
Widget _grid({
  required FakeCharacterRepository repo,
  required FakeFolderService folderService,
  required FakeGroupChatRepository groupRepo,
  required StorageService storage,
}) {
  final searchController = TextEditingController();
  final scrollController = ScrollController();
  addTearDown(searchController.dispose);
  addTearDown(scrollController.dispose);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<StorageService>.value(value: storage),
      // CharacterCardGrid's async _folderPreviewImages reads CharacterRepository
      // from the provider tree; supply the same fake.
      ChangeNotifierProvider<CharacterRepository>.value(value: repo),
    ],
    child: CharacterCardGrid(
      searchQuery: '',
      searchScope: SearchScope.allCharacters,
      activeFolderId: null,
      sortMode: 'name',
      lastActivityCache: const {},
      messageCountCache: const {},
      gridScale: 240,
      isSelecting: false,
      isOrganizing: false,
      selectedCharacterIds: const {},
      selectedGroupIds: const {},
      searchController: searchController,
      gridScrollController: scrollController,
      repo: repo,
      folderService: folderService,
      groupRepo: groupRepo,
      modeToggle: const SizedBox.shrink(),
      onTapCharacter: (_) async {},
      onTapGroup: (_) async {},
      onToggleSelect: (_) {},
      onToggleSelectGroup: (_) {},
      onContextMenuAction: (_, _) {},
      onImport: (_) {},
      onAcceptFolderDrop: (_, _) {},
      onFolderDialogAction: (FolderDialogAction _, {folder, parentId}) {},
      onFolderTap: (_) {},
      onFolderNavigateBack: () {},
      onFolderJump: (_) {},
      onCancelSelection: () {},
      onDeleteSelected: (_) {},
      onMoveToFolder: (_) {},
      onSortChanged: (_) {},
      onGridScaleChanged: (_) {},
      onSearchScopeChanged: (_) {},
      onSearchQueryChanged: (_) {},
      // No characters have imagePath set → this callback is never invoked.
      onResolveCharImage: (c) => File(c.imagePath ?? ''),
      onDeleteGroup: (_) {},
      onAfterNavigateBack: () {},
    ),
  );
}

void main() {
  setupPathProviderMock();

  testWidgets('CharacterCardGrid — empty library', (tester) async {
    final repo = FakeCharacterRepository();
    addTearDown(repo.dispose);
    final folders = FakeFolderService();
    addTearDown(folders.dispose);
    final groups = FakeGroupChatRepository();
    addTearDown(groups.dispose);
    final storage = _storage();
    addTearDown(storage.dispose);

    await expectThemedGoldens(
      tester,
      child: _grid(
        repo: repo,
        folderService: folders,
        groupRepo: groups,
        storage: storage,
      ),
      group: 'home',
      name: 'grid_empty',
      surface: const Size(1000, 700),
      themes: _themeMatrix,
    );
    expect(find.byType(CharacterCardGrid), findsOneWidget);
    expect(find.text('This folder is empty'), findsOneWidget);
    // Empty library: no cards, no grid view.
    expect(find.byType(GridView), findsNothing);
  });

  testWidgets('CharacterCardGrid — 3 characters', (tester) async {
    final characters = [
      CharacterCard(
        name: 'Aria Vale',
        description: 'A lighthouse keeper on a wind-scoured cape.',
        tags: ['lighthouse', 'mystery'],
      ),
      CharacterCard(
        name: 'Dex Marlowe',
        description: 'A retired detective with sharp eyes and old debts.',
        tags: ['detective', 'noir'],
      ),
      CharacterCard(
        name: 'Lyra Sun',
        description: 'A cartographer who maps the unmappable.',
        tags: ['explorer'],
      ),
    ];
    final repo = FakeCharacterRepository(characters);
    addTearDown(repo.dispose);
    final folders = FakeFolderService();
    addTearDown(folders.dispose);
    final groups = FakeGroupChatRepository();
    addTearDown(groups.dispose);
    final storage = _storage();
    addTearDown(storage.dispose);

    await expectThemedGoldens(
      tester,
      child: _grid(
        repo: repo,
        folderService: folders,
        groupRepo: groups,
        storage: storage,
      ),
      group: 'home',
      name: 'grid_cards',
      surface: const Size(1000, 700),
      themes: _themeMatrix,
    );
    expect(find.byType(CharacterCardGrid), findsOneWidget);
    expect(find.byType(GridView), findsOneWidget);
    // Every seeded card rendered its name label.
    expect(find.text('Aria Vale'), findsOneWidget);
    expect(find.text('Dex Marlowe'), findsOneWidget);
    expect(find.text('Lyra Sun'), findsOneWidget);
  });
}
