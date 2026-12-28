// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Dynamic Responses ("AFK") write a solitary montage of the member's own
// day and the cue tells the model not to mention the user. The With you /
// Away glance used to score that montage, answer "not with the user", and
// flip every speaker Away after their own AFK turn — so a group emptied
// itself and skipped the cast out of its own auto-play.
//
// Proven red: remove the `t.autonomous` gate from the glance pass and the
// bit falls to false on the AFK turn.

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/utils.dart';
import '../../helpers/chat_db_teardown.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return Directory.systemTemp.createTempSync('fpai_afk_wu_').path;
        }
        return null;
      });
}

const _realismOn =
    '{"version":"2.5","realism_engine":{"realism_enabled":true}}';
const _lite = '{"version":"2.5","realism_engine":{"tier":"lite"}}';

class _ScriptedLlm extends LLMService {
  final List<String> withUserPrompts = [];

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    final p = params.prompt;
    // The judge's honest answer to a solitary montage: the user is not in
    // it. The fix is that the glance must not ask at all on an AFK turn.
    if (p.contains('WITH USER') || p.contains('"with_user"')) {
      withUserPrompts.add(p);
      yield '{"with_user": false}';
      return;
    }
    if (params.systemPrompt != null) {
      yield '*Nia sorts the mail on her own.*';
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
  String get backendName => 'ScriptedAfkPresence';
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

  /// Fire the idle turn and wait until it is really running, so the
  /// assertions cannot read the previous exchange and call it green. The
  /// production timer retries when a turn is still busy; the debug bridge
  /// does one synchronous fire, so retry here the same way.
  Future<void> fireIdleAndDrain() async {
    for (var attempt = 0; attempt < 50 && !chat!.isGenerating; attempt++) {
      chat!.debugFireIdleTimerForTest();
      for (var i = 0; i < 10 && !chat!.isGenerating; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }
    await drainTurn();
  }

  Future<void> boot() async {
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
      GroupsCompanion.insert(id: 'grp-afk-wu', name: 'The Porch'),
    );
    await db!.insertGroupMember(
      GroupMembersCompanion.insert(
        id: 'mem-full-0',
        groupId: 'grp-afk-wu',
        name: 'Nia',
        firstMessage: const Value('Evening.'),
        avatarFilename: const Value('mem-full-0.png'),
        frontPorchExtensions: const Value(_realismOn),
      ),
    );
    await db!.insertGroupMember(
      GroupMembersCompanion.insert(
        id: 'mem-soft-0',
        groupId: 'grp-afk-wu',
        name: 'Misty',
        firstMessage: const Value('Hi.'),
        avatarFilename: const Value('mem-soft-0.png'),
        frontPorchExtensions: const Value(_lite),
      ),
    );
    await chat!.setActiveGroup(
      GroupChat(id: 'grp-afk-wu', name: 'The Porch'),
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

  test('an AFK montage does not flip a full member Away', () async {
    await boot();
    final nia = named('Nia');
    chat!.setNextCharacter(nia);
    await chat!.sendMessage('Evening, Nia.');
    await drainTurn();
    chat!.debugSetGroupWithUser(nia.stableGroupId, true);
    llm!.withUserPrompts.clear();
    final before = chat!.messages.length;
    await storage!.generationSettings.setDynamicResponses(true);
    chat!.setNextCharacter(nia);

    await fireIdleAndDrain();

    expect(
      chat!.messages.length,
      greaterThan(before),
      reason: 'the idle turn must actually run for this guard to mean anything',
    );
    expect(chat!.messages.last.sender, 'Nia');
    expect(chat!.messages.last.text, contains('sorts the mail on her own'));
    expect(
      llm!.withUserPrompts,
      isEmpty,
      reason: 'an AFK montage must not run the With you / Away glance',
    );
    expect(chat!.withUserForGroupCharacter(nia), isTrue);
    expect(glance(nia), PresenceWhere.withYou);
  });

  test('an AFK montage does not flip a soft member Away', () async {
    await boot();
    final misty = named('Misty');
    chat!.setNextCharacter(misty);
    await chat!.sendMessage('Evening, Misty.');
    await drainTurn();
    chat!.debugSetGroupWithUser(misty.stableGroupId, true);
    llm!.withUserPrompts.clear();
    final before = chat!.messages.length;
    await storage!.generationSettings.setDynamicResponses(true);
    chat!.setNextCharacter(misty);

    await fireIdleAndDrain();

    expect(
      chat!.messages.length,
      greaterThan(before),
      reason: 'the idle turn must actually run for this guard to mean anything',
    );
    expect(chat!.messages.last.sender, 'Misty');
    expect(chat!.messages.last.text, contains('sorts the mail on her own'));
    expect(
      llm!.withUserPrompts,
      isEmpty,
      reason: 'an AFK montage must not run the With you / Away glance',
    );
    expect(chat!.withUserForGroupCharacter(misty), isTrue);
    expect(glance(misty), PresenceWhere.withYou);
  });
}
