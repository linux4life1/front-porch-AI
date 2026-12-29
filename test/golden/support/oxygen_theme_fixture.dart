// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/providers/app_state.dart';
import 'package:front_porch_ai/services/update_service.dart';
import 'package:front_porch_ai/ui/widgets/sidebar.dart';
import 'package:front_porch_ai/ui/pages/home/widgets/home_mode_toggle.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart' show CharacterCardGrid, FolderDialogAction, SearchScope;
import 'creator_test_support.dart';
import 'fakes.dart';

/// Actual production navigation rail and grid with isolated synthetic cards.
Future<Widget> oxygenLibraryFixture(WidgetTester tester) async {
  final storage = (await tester.runAsync(makeGoldenStorage))!;
  final repo = FakeCharacterRepository([
    CharacterCard(name: 'Aria Vale', description: 'A lighthouse keeper on a wind-scoured cape.', tags: ['lighthouse', 'mystery']),
    CharacterCard(name: 'Dex Marlowe', description: 'A retired detective with sharp eyes and old debts.', tags: ['detective', 'noir']),
    CharacterCard(name: 'Lyra Sun', description: 'A cartographer who maps the unmappable.', tags: ['explorer']),
  ]);
  final folders = FakeFolderService();
  final groups = FakeGroupChatRepository();
  final app = FakeAppState(selectedIndex: 0);
  final update = FakeUpdateService();
  final searchController = TextEditingController();
  final scrollController = ScrollController();
  addTearDown(repo.dispose); addTearDown(folders.dispose); addTearDown(groups.dispose);
  addTearDown(storage.dispose); addTearDown(app.dispose); addTearDown(update.dispose);
  addTearDown(searchController.dispose); addTearDown(scrollController.dispose);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AppState>.value(value: app),
      ChangeNotifierProvider<UpdateService>.value(value: update),
      ChangeNotifierProvider<StorageService>.value(value: storage),
      ChangeNotifierProvider<CharacterRepository>.value(value: repo),
    ],
    child: Builder(builder: (context) => ThemeChrome.sky(context, Row(children: [
      const Sidebar(),
      Expanded(child: CharacterCardGrid(
        searchQuery: '', searchScope: SearchScope.allCharacters, activeFolderId: null, sortMode: 'name',
        lastActivityCache: const {}, messageCountCache: const {}, gridScale: 240,
        isSelecting: false, isOrganizing: false, selectedCharacterIds: const {}, selectedGroupIds: const {},
        searchController: searchController, gridScrollController: scrollController,
        repo: repo, folderService: folders, groupRepo: groups,
        modeToggle: HomeModeToggle(showStories: false, onShowChats: () {}, onShowStories: () {}, onShowWaifu: () {}),
        onTapCharacter: (_) async {}, onTapGroup: (_) async {}, onToggleSelect: (_) {}, onToggleSelectGroup: (_) {},
        onContextMenuAction: (_, _) {}, onImport: (_) {}, onAcceptFolderDrop: (_, _) {},
        onFolderDialogAction: (FolderDialogAction _, {folder, parentId}) {},
        onFolderTap: (_) {}, onFolderNavigateBack: () {}, onFolderJump: (_) {}, onCancelSelection: () {},
        onDeleteSelected: (_) {}, onMoveToFolder: (_) {}, onSortChanged: (_) {}, onGridScaleChanged: (_) {},
        onSearchChats: () {},
        onSearchScopeChanged: (_) {}, onSearchQueryChanged: (_) {}, onResolveCharImage: (c) => File(c.imagePath ?? ''),
        onDeleteGroup: (_) {}, onAfterNavigateBack: () {},
      )),
    ]))),
  );
}
