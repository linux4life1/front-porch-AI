// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A silent user is still in a group's shared scene. The With you / Away
// glance used to ask the 1:1 question ("are they physically with the
// user?") against the last three messages; after a couple of Next turns
// those were all cast lines, so the judge answered false and every speaker
// flipped Away. Regular groups now judge the shared scene instead.
//
// Proven red: drop `inGroup: _activeGroup != null` from runWithUserPass and
// the first cast-only Next turn flips the speaker Away.

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/services.dart';
import '../../helpers/chat_db_teardown.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return Directory.systemTemp.createTempSync('fpai_silent_wu_').path;
        }
        return null;
      });
}

const _realismOn =
    '{"version":"2.5","realism_engine":{"realism_enabled":true}}';
const _lite = '{"version":"2.5","realism_engine":{"tier":"lite"}}';

class _ScriptedLlm extends LLMService {
  final List<String> withUserPrompts = [];
  final List<String> pulsePrompts = [];
  String speak = '*She stays on the porch.*';

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    final p = params.prompt;
    if (p.contains('IN SCENE')) {
      yield '{"with_user": true}';
      return;
    }
    if (p.contains('rejoined the scene')) {
      pulsePrompts.add(p);
      // The quiet pulse must see an actual return in these lines; an exit
      // that merely scrolled out of the window is not one.
      final back = p.contains('steps back') || p.contains('is back');
      yield '{"with_user": $back}';
      return;
    }
    if (p.contains('WITH USER') || p.contains('"with_user"')) {
      withUserPrompts.add(p);
      // The group rubric is the only one that explains a silent user; the
      // 1:1 wording gets the honest "no evidence they are together" answer.
      final group = p.contains('cast-only exchange is not evidence');
      final left = p.contains('walks out');
      yield '{"with_user": ${group && !left ? 'true' : 'false'}}';
      return;
    }
    if (params.systemPrompt != null) {
      yield speak;
      return;
    }
    if (p.contains('current physical position and stance')) {
      yield '{"posture": "none"}';
      return;
    }
    if (p.contains('"is_climax"')) {
      yield '{"is_climax": false}';
      return;
    }
    if (p.contains('relationship_delta')) {
      yield '{"relationship_delta":0,"trust_delta":0,'
          '"bond_reason":"steady","trust_reason":"steady"}';
      return;
    }
    if (p.contains('emotion_intensity')) {
      yield '{"emotion":"neutral","emotion_intensity":"mild"}';
      return;
    }
    if (p.contains('fixation_topic')) {
      yield '{"fixation_topic":"none","proposed_objective":"none"}';
      return;
    }
    if (p.contains('minutes_elapsed')) {
      yield '{"minutes_elapsed": 5, "new_day": false}';
      return;
    }
    yield '';
  }

  @override
  bool get isReady => true;

  @override
  String get backendName => 'ScriptedSilentUser';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  AppDatabase? db;
  StorageService? storage;
  ChatService? chat;
  _ScriptedLlm? llm;

  Future<void> drainTurn() async {
    final waited = Stopwatch()..start();
    while (chat!.isTurnBusy && waited.elapsed < const Duration(seconds: 30)) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  Future<void> boot({bool softSecond = false}) async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'realism_default': true,
      'needs_sim_default': false,
    });
    db = AppDatabase.forTesting();
    storage = StorageService();
    llm = _ScriptedLlm();
    chat =
        ChatService(
            KoboldService(storage!),
            UserPersonaService(db!),
            storage!,
            WorldRepository(storage!, db!),
          )
          ..setDatabase(db!)
          ..setCharacterRepository(CharacterRepository(db!, storage!))
          ..setGroupChatRepository(GroupChatRepository(storage!, db!))
          ..testLlmServiceOverride = llm;
    await storage!.initialized;

    await db!.insertGroup(
      GroupsCompanion.insert(id: 'grp-silent-wu', name: 'The Porch'),
    );
    await db!.insertGroupMember(
      GroupMembersCompanion.insert(
        id: 'mem-nia',
        groupId: 'grp-silent-wu',
        name: 'Nia',
        firstMessage: const Value('Evening.'),
        avatarFilename: const Value('mem-nia.png'),
        frontPorchExtensions: const Value(_realismOn),
      ),
    );
    await db!.insertGroupMember(
      GroupMembersCompanion.insert(
        id: 'mem-misty',
        groupId: 'grp-silent-wu',
        name: 'Misty',
        firstMessage: const Value('Hi.'),
        avatarFilename: const Value('mem-misty.png'),
        frontPorchExtensions: Value(softSecond ? _lite : _realismOn),
      ),
    );
    await chat!.setActiveGroup(
      GroupChat(id: 'grp-silent-wu', name: 'The Porch'),
      groupRepo: GroupChatRepository(storage!, db!),
    );
    await chat!.setRealismEnabled(true);
    await chat!.setNeedsSimEnabled(false);
  }

  CharacterCard named(String name) =>
      chat!.groupCharacters.firstWhere((c) => c.name == name);

  PresenceWhere glance(CharacterCard card) => derivePresence(
    occupation: '',
    hours: '',
    clockMinutes: 0,
    weekday: DateTime.tuesday,
    inScene: inSceneForPresence(
      stance: chat!.spatialStanceForGroupCharacter(card),
      withUser: chat!.withUserForGroupCharacter(card),
    ),
  );

  tearDown(() => disposeChatThenCloseDb(chat, db));

  test('Next keeps a silent user\'s cast With you', () async {
    await boot();
    chat!.setNextCharacter(named('Nia'));
    await chat!.sendMessage('Evening, both of you.');
    await drainTurn();
    llm!.withUserPrompts.clear();

    // One send is not enough to drop the user out of the eval window; these
    // Next turns are. Under the 1:1 rubric the cast-only exchange read as
    // "not with the user".
    for (var i = 0; i < 5; i++) {
      await chat!.triggerNextCharacter();
      await drainTurn();
    }

    expect(llm!.withUserPrompts, isNotEmpty);
    for (final prompt in llm!.withUserPrompts) {
      expect(
        prompt,
        contains('cast-only exchange is not evidence'),
        reason: 'every group glance must use the shared-scene rubric',
      );
    }
    expect(chat!.withUserForGroupCharacter(named('Nia')), isTrue);
    expect(chat!.withUserForGroupCharacter(named('Misty')), isTrue);
    expect(glance(named('Nia')), PresenceWhere.withYou);
    expect(glance(named('Misty')), PresenceWhere.withYou);
    expect(
      chat!.messages.where((m) => m.sender == 'System'),
      isEmpty,
      reason: 'a silent user must not trigger an away banner',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('a real departure still flips Away under the group rubric', () async {
    await boot();
    chat!.setNextCharacter(named('Nia'));
    await chat!.sendMessage('Evening, both of you.');
    await drainTurn();
    llm!.withUserPrompts.clear();

    llm!.speak = '*Misty walks out into the rain.*';
    chat!.setNextCharacter(named('Misty'));
    await chat!.triggerNextCharacter();
    await drainTurn();

    expect(
      llm!.withUserPrompts.single,
      contains('cast-only exchange is not evidence'),
    );
    expect(chat!.withUserForGroupCharacter(named('Misty')), isFalse);
    expect(glance(named('Misty')), PresenceWhere.away);

    chat!.setNextCharacter(named('Nia'));
    await chat!.triggerNextCharacter();
    await drainTurn();
    expect(chat!.messages.last.sender, 'Nia');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('a soft member uses the same group rubric on Next', () async {
    await boot(softSecond: true);
    chat!.setNextCharacter(named('Misty'));
    await chat!.sendMessage('Evening, Misty.');
    await drainTurn();
    llm!.withUserPrompts.clear();

    chat!.setNextCharacter(named('Misty'));
    await chat!.triggerNextCharacter();
    await drainTurn();

    expect(llm!.withUserPrompts, isNotEmpty);
    expect(
      llm!.withUserPrompts.last,
      contains('cast-only exchange is not evidence'),
    );
    expect(chat!.withUserForGroupCharacter(named('Misty')), isTrue);
    expect(glance(named('Misty')), PresenceWhere.withYou);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test(
    'a quiet pulse does not bring back a member who only aged out',
    () async {
      await boot();
      chat!.setNextCharacter(named('Nia'));
      await chat!.sendMessage('Evening, both of you.');
      await drainTurn();
      chat!.debugSetGroupWithUser(chat!.characterIdFor(named('Misty')), false);

      // The send is present-speaker turn 1. Two unforced Nexts make it 3, so
      // the third Next runs the quiet pulse before it picks a speaker.
      for (var i = 0; i < 2; i++) {
        await chat!.triggerNextCharacter();
        await drainTurn();
      }
      expect(chat!.withUserForGroupCharacter(named('Misty')), isFalse);
      llm!.pulsePrompts.clear();

      await chat!.triggerNextCharacter();
      await drainTurn();

      expect(llm!.pulsePrompts, isNotEmpty);
      expect(
        llm!.pulsePrompts.single,
        contains('simply not mentioned'),
        reason: 'the pulse must ask for a shown return, not the speaker glance',
      );
      expect(chat!.withUserForGroupCharacter(named('Misty')), isFalse);
      expect(
        chat!.messages.last.sender,
        'Nia',
        reason: 'an exit that aged out of the window must not rejoin',
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('the quiet pulse still recovers a member shown back', () async {
    await boot();
    chat!.setNextCharacter(named('Nia'));
    await chat!.sendMessage('Evening, both of you.');
    await drainTurn();
    chat!.debugSetGroupWithUser(chat!.characterIdFor(named('Misty')), false);

    llm!.speak = '*Nia looks up as Misty steps back onto the porch.*';
    for (var i = 0; i < 2; i++) {
      await chat!.triggerNextCharacter();
      await drainTurn();
    }
    llm!.pulsePrompts.clear();
    llm!.speak = '*Misty settles back onto the porch.*';

    await chat!.triggerNextCharacter();
    await drainTurn();

    expect(llm!.pulsePrompts, isNotEmpty);
    expect(
      llm!.pulsePrompts.single,
      contains('rejoined the scene'),
      reason: 'the quiet pulse uses its own shown-return question',
    );
    expect(
      chat!.messages.last.sender,
      'Misty',
      reason: 'a shown return must be picked for the rejoin',
    );
    expect(chat!.withUserForGroupCharacter(named('Misty')), isTrue);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
