// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/ui/pages/home/widgets/home_grid_search_bar.dart';
import 'package:front_porch_ai/ui/pages/home/widgets/toolbar/home_toolbar_controls.dart';
import 'package:front_porch_ai/ui/widgets/library_view.dart';
import 'package:front_porch_ai/utils/character_id.dart';

import '../../golden/support/fakes.dart';

class _Folders extends FakeFolderService {
  @override
  Set<String> getUnfolderedCharacterPaths() => {'quay.png', 'dock.png'};
  @override
  List<String> getCharactersInFolder(String folderId) => ['quay.png'];
  @override
  List<String> getCharactersInFolderRecursive(String folderId) => [
    'quay.png',
    'dock.png',
  ];
  @override
  List<String> groupIdsInFolder(String folderId) => [];
  @override
  List<String> groupIdsInFolderRecursive(String folderId) => [];
}

void main() {
  final cards = [
    CharacterCard(name: 'Arch', imagePath: 'a.png')..setBotCard(true, 'Help'),
    CharacterCard(name: 'Quay', imagePath: 'quay.png', tags: ['port'])
      ..setScenarioCard(true, 'Run'),
    CharacterCard(name: 'dock', imagePath: 'dock.png')
      ..setScenarioCard(true, 'Run'),
    CharacterCard(name: 'Zone', imagePath: 'z.png'),
    CharacterCard(
      name: 'Future',
      imagePath: 'f.png',
      rawExtensions: {
        cardModeExtension: {'version': 2},
      },
    ),
  ];
  final groups = [GroupChat(id: 'crew', name: 'Crew')];
  LibraryView view({
    CardMode? filter,
    String text = '',
    String? folder,
    SearchScope scope = SearchScope.allCharacters,
  }) => libraryViewOf(
    characters: cards,
    groups: groups,
    folders: _Folders(),
    activeFolderId: folder,
    query: text,
    scope: scope,
    sortMode: 'cardType',
    cardTypeFilter: filter,
  );

  test(
    'type order, folder scope, tags and private rosters agree with Select all',
    () {
      expect(view(text: '').characters.map((c) => c.name), [
        'Zone',
        'Arch',
        'Future',
      ]);
      expect(view(text: 'o').characters.map((c) => c.name), [
        'Zone',
        'dock',
        'Quay',
      ]);
      final matches = view(filter: CardMode.scenario);
      expect(matches.characters.map((c) => c.name), ['dock', 'Quay']);
      expect(matches.groupIds, isEmpty);
      expect(matches.selectionOrder, [
        cards[2].stableGroupId,
        cards[1].stableGroupId,
      ]);
      expect(view(filter: CardMode.scenario, text: 'port').characters, [
        cards[1],
      ]);
      expect(
        view(
          filter: CardMode.scenario,
          folder: 'pier',
          scope: SearchScope.currentFolder,
        ).characters,
        [cards[1]],
      );
      expect(
        view(
          filter: CardMode.scenario,
          folder: 'pier',
          scope: SearchScope.folderRecursive,
        ).characters,
        matches.characters,
      );
      expect(view(filter: CardMode.unsupported).characters, [cards.last]);
      expect(view(filter: CardMode.character).characters, [cards[3]]);
      expect(view(filter: CardMode.bot).characters, [cards.first]);
      final tally = tallySelection(
        matches,
        characterIds: {...matches.characterIds, cards.first.stableGroupId},
        groupIds: {'crew'},
        library: cards,
        groupLibrary: groups,
      );
      expect(tally.total, 4);
      expect(tally.hidden, 2);
    },
  );

  testWidgets(
    'choose and clear a filter without losing the search, then sort by type',
    (tester) async {
      final controller = TextEditingController(text: 'port');
      addTearDown(controller.dispose);
      CardMode? filter;
      var sort = 'name';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, update) => Column(
                children: [
                  HomeGridSearchBar(
                    searchController: controller,
                    searchQuery: controller.text,
                    searchScope: SearchScope.allCharacters,
                    activeFolderId: null,
                    onSearchScopeChanged: (_) {},
                    onSearchQueryChanged: (_) {},
                    cardTypeFilter: filter,
                    onCardTypeFilterChanged: (value) =>
                        update(() => filter = value),
                  ),
                  HomeToolbarSortControl(
                    sortMode: sort,
                    labeled: true,
                    onSortChanged: (value) => update(() => sort = value),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      Future<void> choose(String label) async {
        await tester.tap(find.byTooltip('Filter by card type'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      await choose('Scenario');
      expect(filter, CardMode.scenario);
      expect(find.text('Scenario'), findsOneWidget);
      await choose('All types');
      expect(filter, isNull);
      expect(controller.text, 'port');
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Card type').last);
      await tester.pumpAndSettle();
      expect(sort, 'cardType');
      expect(tester.takeException(), isNull);
    },
  );
}
