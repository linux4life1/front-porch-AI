// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/providers/auth_state.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/repository/repository.dart';

void main() {
  CharacterCard solo({List<String> into = const [], List<String> not = const []}) => CharacterCard(
    name: 'Test',
    frontPorchExtensions: FrontPorchExtensions(intimateInto: into, intimateNotInto: not),
  );

  GroupMember member(Map<String, dynamic>? prefs) => GroupMember(
    id: 'm1',
    groupId: 'g1',
    name: 'Member',
    frontPorchExtensions: {
      'realism_engine': {
        'ambitions': const ['open a bakery'],
        'intimate_preferences': ?prefs, // null = the key is absent entirely
      },
    },
  );

  group('stoopForcesAdult — solo', () {
    test('an empty intimate_preferences pair does NOT force 18+', () {
      expect(stoopForcesAdult(solo(), null), isFalse);
    });

    test('a card with no Front Porch extensions at all does not force', () {
      expect(stoopForcesAdult(CharacterCard(name: 'Bare'), null), isFalse);
      expect(stoopForcesAdult(null, null), isFalse);
    });

    test('one non-blank phrase in `into` forces 18+', () {
      expect(stoopForcesAdult(solo(into: ['slow mornings']), null), isTrue);
    });

    test('`not_into` alone forces 18+ just the same', () {
      expect(stoopForcesAdult(solo(not: ['being rushed']), null), isTrue);
    });

    test('whitespace-only phrases are not preferences', () {
      expect(stoopForcesAdult(solo(into: ['   ', '\n\t']), null), isFalse);
    });
  });

  group('stoopForcesAdult — group cast', () {
    test('a cast with no preferences does not force', () {
      expect(stoopForcesAdult(null, [member(null), member({})]), isFalse);
      expect(
        stoopForcesAdult(null, [
          member({'into': const [], 'not_into': const []}),
        ]),
        isFalse,
      );
    });

    test('ONE member with a preference forces the whole group 18+', () {
      expect(
        stoopForcesAdult(null, [
          member(null),
          member({
            'into': const ['candlelight'],
          }),
        ]),
        isTrue,
      );
    });

    test('an empty cast, or one still loading, does not force', () {
      expect(stoopForcesAdult(null, const []), isFalse);
      expect(stoopForcesAdult(null, null), isFalse);
    });
  });

  group('stoopForcesAdult — hostile input', () {
    test('wrong-typed fields cost that field, not an exception', () {
      expect(
        stoopForcesAdult(null, [
          member({'into': 'a string, not a list', 'not_into': 42}),
        ]),
        isFalse,
      );
    });

    test('a wrong-typed intimate_preferences or realism_engine is skipped', () {
      expect(
        stoopForcesAdult(null, [
          GroupMember(
            id: 'm2',
            groupId: 'g1',
            name: 'Broken',
            frontPorchExtensions: const {
              'realism_engine': {'intimate_preferences': 'nope'},
            },
          ),
          GroupMember(
            id: 'm3',
            groupId: 'g1',
            name: 'Broken too',
            frontPorchExtensions: const {'realism_engine': 'nope'},
          ),
          GroupMember(id: 'm4', groupId: 'g1', name: 'No extensions'),
        ]),
        isFalse,
      );
    });

    test('non-string entries are ignored, real ones still count', () {
      expect(
        stoopForcesAdult(null, [
          member({
            'into': const [1, null, true],
          }),
        ]),
        isFalse,
      );
      expect(
        stoopForcesAdult(null, [
          member({
            'into': const [1, 'quiet evenings'],
          }),
        ]),
        isTrue,
      );
    });
  });

  group('stoopGroupCardForcesAdult — the published card decides', () {
    CharacterCard cast({List<String> into = const []}) => CharacterCard(
      name: 'Cast',
      frontPorchExtensions: FrontPorchExtensions(intimateInto: into),
    );

    test('a clean cast does not force', () {
      expect(
        stoopGroupCardForcesAdult(GroupCard(name: 'G', members: [cast(), cast()], turnOrder: 'roundRobin')),
        isFalse,
      );
    });

    test('one member with a preference forces the card 18+', () {
      expect(
        stoopGroupCardForcesAdult(
          GroupCard(
            name: 'G',
            members: [
              cast(),
              cast(into: ['candlelight']),
            ],
            turnOrder: 'roundRobin',
          ),
        ),
        isTrue,
      );
    });

    test('raw_member_data alone still forces (both cast lists travel)', () {
      expect(
        stoopGroupCardForcesAdult(
          GroupCard(
            name: 'G',
            members: [cast()],
            rawMemberData: [
              cast(into: ['rain on the roof']).toJson(),
            ],
            turnOrder: 'roundRobin',
          ),
        ),
        isTrue,
      );
    });

    test('an empty / preference-free raw block does not force', () {
      expect(
        stoopGroupCardForcesAdult(
          GroupCard(
            name: 'G',
            members: [cast()],
            rawMemberData: [
              cast().toJson(),
              <String, dynamic>{'name': 'No extensions at all'},
              <String, dynamic>{'extensions': 'wrong type entirely'},
            ],
            turnOrder: 'roundRobin',
          ),
        ),
        isFalse,
      );
    });
  });

  _wizardTests();
}

final _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _FakeCharacterRepository extends ChangeNotifier implements CharacterRepository {
  _FakeCharacterRepository(this._characters);
  final List<CharacterCard> _characters;

  @override
  List<CharacterCard> get characters => List.unmodifiable(_characters);
  @override
  bool get isLoading => false;
  @override
  int get coverEpoch => 0;
  @override
  Future<void> loadCharacters() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFolderService extends ChangeNotifier implements FolderService {
  @override
  List<CharacterFolder> get folders => const [];
  @override
  List<CharacterFolder> getSubfolders(String? parentId) => const [];
  @override
  CharacterFolder? getFolderForCharacter(String filename) => null;
  @override
  CharacterFolder? getFolderForGroup(String groupId) => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeGroupChatRepository extends ChangeNotifier implements GroupChatRepository {
  _FakeGroupChatRepository([this._groups = const []]);
  final List<GroupChat> _groups;

  final membersReady = Completer<List<GroupMember>>();

  @override
  List<GroupChat> get groups => List.unmodifiable(_groups);
  @override
  Future<List<GroupMember>> getMembersForGroup(String groupId) => membersReady.future;
  @override
  Future<List<File>> getMemberAvatarFiles(String groupId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWorldRepository extends ChangeNotifier implements WorldRepository {
  _FakeWorldRepository([this._worlds = const []]);
  final List<World> _worlds;

  @override
  List<World> get worlds => List.unmodifiable(_worlds);
  @override
  List<World> get placeWorlds => List.unmodifiable(_worlds);
  @override
  bool get isLoading => false;
  @override
  Map<String, dynamic> fpWorldJson(World world) => {
    'name': world.name,
    'description': world.description,
    'biome': const <String, dynamic>{},
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _wizardTests() {
  late Directory tmp;
  late CharacterCard dirty;
  late CharacterCard clean;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('stoop_adult_lock');
    File('${tmp.path}/dana.png').writeAsBytesSync(_pngBytes);
    File('${tmp.path}/clive.png').writeAsBytesSync(_pngBytes);
    dirty = CharacterCard(
      name: 'Dirty Dana',
      description: 'She keeps the porch light on.',
      imagePath: '${tmp.path}/dana.png',
      frontPorchExtensions: FrontPorchExtensions(intimateInto: const ['candlelight']),
    );
    clean = CharacterCard(
      name: 'Clean Clive',
      description: 'He mows the lawn at dawn.',
      imagePath: '${tmp.path}/clive.png',
      frontPorchExtensions: FrontPorchExtensions(),
    );
  });

  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Future<void> pumpWizard(
    WidgetTester tester, {
    List<CharacterCard> cards = const [],
    _FakeGroupChatRepository? groups,
    List<World> worlds = const [],
  }) async {
    tester.view.physicalSize = const Size(1400, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthState>(create: (_) => AuthState()),
          ChangeNotifierProvider<CharacterRepository>(create: (_) => _FakeCharacterRepository(cards)),
          ChangeNotifierProvider<GroupChatRepository>(create: (_) => groups ?? _FakeGroupChatRepository()),
          ChangeNotifierProvider<FolderService>(create: (_) => _FakeFolderService()),
          ChangeNotifierProvider<WorldRepository>(create: (_) => _FakeWorldRepository(worlds)),
        ],
        child: const MaterialApp(home: StoopUploadPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> toContent(WidgetTester tester, String pick) async {
    await tapText(tester, pick);
    await tapText(tester, 'Next');
    await tapText(tester, 'Next');
  }

  Future<void> backToPick(WidgetTester tester) async {
    await tapText(tester, 'Back');
    await tapText(tester, 'Back');
  }

  Finder adultSwitchFinder() =>
      find.descendant(of: find.byType(StoopAdultSwitch), matching: find.byType(SwitchListTile));

  SwitchListTile adultSwitch(WidgetTester tester) => tester.widget<SwitchListTile>(adultSwitchFinder());

  group('the share wizard\'s 18+ flag', () {
    testWidgets('a forced tick is WITHDRAWN when a clean card is picked next', (tester) async {
      await pumpWizard(tester, cards: [dirty, clean]);

      await toContent(tester, 'Dirty Dana');
      expect(adultSwitch(tester).value, isTrue, reason: 'forced on by the rule');
      expect(adultSwitch(tester).onChanged, isNull, reason: 'locked');
      expect(find.byType(StoopAdultLockBanner), findsOneWidget);

      await backToPick(tester);
      await toContent(tester, 'Clean Clive');

      expect(find.byType(StoopAdultLockBanner), findsNothing);
      expect(adultSwitch(tester).onChanged, isNotNull, reason: 'unlocked again');
      expect(adultSwitch(tester).value, isFalse);
    });

    testWidgets('the author\'s own tick SURVIVES a force that comes and goes', (tester) async {
      await pumpWizard(tester, cards: [dirty, clean]);

      await toContent(tester, 'Clean Clive');
      await tester.tap(adultSwitchFinder());
      await tester.pumpAndSettle();
      expect(adultSwitch(tester).value, isTrue);

      await backToPick(tester);
      await toContent(tester, 'Dirty Dana');
      expect(adultSwitch(tester).value, isTrue);
      await backToPick(tester);
      await toContent(tester, 'Clean Clive');

      expect(adultSwitch(tester).value, isTrue, reason: 'withdrawing the rule must not undo a human tick');
      expect(adultSwitch(tester).onChanged, isNotNull);
    });

    testWidgets('a PLACE picked after a forced card is not published 18+', (tester) async {
      final place = World(
        name: 'Wisteria Landing',
        description: 'A jetty, a heron, and the smell of creosote.',
        lorebook: Lorebook(entries: const []),
        coverImage: 'data:image/png;base64,${base64Encode(_pngBytes)}',
      );
      await pumpWizard(tester, cards: [dirty], worlds: [place]);

      await toContent(tester, 'Dirty Dana');
      expect(adultSwitch(tester).value, isTrue);

      await backToPick(tester);
      await toContent(tester, 'Wisteria Landing');

      expect(find.byType(StoopAdultLockBanner), findsNothing);
      expect(adultSwitch(tester).value, isFalse);
      expect(adultSwitch(tester).onChanged, isNotNull);
    });

    testWidgets('a group whose cast is still loading says so instead of "off"', (tester) async {
      final repo = _FakeGroupChatRepository([
        GroupChat(id: 'g1', name: 'The Tuesday Club', scenario: 'They meet on the porch every Tuesday.'),
      ]);
      await pumpWizard(tester, cards: [clean], groups: repo);

      await toContent(tester, 'The Tuesday Club');
      expect(adultSwitch(tester).onChanged, isNull, reason: 'held while unknown');
      expect(find.textContaining('Checking who’s in this group'), findsOneWidget);

      repo.membersReady.complete([
        GroupMember(
          id: 'm1',
          groupId: 'g1',
          name: 'Rosalie',
          frontPorchExtensions: const {
            'realism_engine': {
              'intimate_preferences': {
                'into': ['being read to'],
              },
            },
          },
        ),
      ]);
      await tester.pumpAndSettle();

      expect(adultSwitch(tester).value, isTrue);
      expect(adultSwitch(tester).onChanged, isNull, reason: 'now locked on');
      expect(find.byType(StoopAdultLockBanner), findsOneWidget);

      await backToPick(tester);
      await toContent(tester, 'Clean Clive');
      expect(adultSwitch(tester).value, isFalse);
    });
  });
}
