// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/group_memory.dart';
import 'package:front_porch_ai/services/chat/away_self_care.dart';
import 'package:front_porch_ai/services/services.dart';

import '../../helpers/chat_db_teardown.dart';
import '../../helpers/kobold_engine_harness.dart';
import '../../helpers/group_memory_harness.dart' show mockPathProvider;

class _Calls extends LLMService {
  final prompts = <String>[];
  final budgets = <int>[];
  Completer<void>? pause;
  String extra = '';
  @override
  Stream<String> generateStream(GenerationParams p) async* {
    prompts.add('${p.prompt} ${p.systemPrompt} ${p.chatMessages}');
    budgets.add(p.maxLength);
    if (pause != null) await pause!.future;
    yield '*A soft rustle of paper breaks the silence. I fold the map slowly, tracing a narrow bend in the river.*';
    yield '\n\n"That is where the trail starts." *For once I let the thought settle.*';
    if (extra.isNotEmpty) yield extra;
  }

  @override
  Future<LlmToolResponse?> generateWithTools(GenerationParams p, List<Map<String, dynamic>> tools) async {
    prompts.add('${p.prompt} ${p.systemPrompt} ${p.chatMessages}');
    return const LlmToolResponse(calls: [], text: '');
  }

  @override
  bool get isReady => true;
  @override
  String get backendName => 'Cutaway recorder';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late StorageService storage;
  late ChatService chat;
  late _Calls calls;
  late CharacterCard away;
  late CharacterCard present;
  late String id;
  setUp(() async {
    mockPathProvider('private_cutaway_');
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({'update_auto_check': false, 'realism_default': false, 'rag_enabled': false});
    final db = AppDatabase.forTesting();
    storage = StorageService();
    await storage.initialized;
    await storage.memorySettings.setGroupPresenceContextEnabled(true);
    await storage.memorySettings.setJournalEnabled(false);
    await storage.memorySettings.setCharacterEvolutionEnabled(false);
    await storage.realismSettings.setPassageOfTimeDefault(false);
    final groups = GroupChatRepository(storage, db);
    calls = _Calls();
    chat = ChatService(KoboldService(storage), UserPersonaService(db), storage, WorldRepository(storage, db))
      ..setDatabase(db)
      ..setGroupChatRepository(groups)
      ..setCharacterRepository(CharacterRepository(db, storage))
      ..testLlmServiceOverride = calls;
    addTearDown(() async {
      // Edits can still be writing after the visible turn has settled.
      try {
        await chat.flushPendingSaves();
      } finally {
        await disposeChatThenCloseDb(chat, db);
      }
    });
    await db.insertGroup(GroupsCompanion.insert(id: 'g', name: 'Harbor'));
    for (final name in ['Ada', 'Bea', 'Cy']) {
      await db.insertGroupMember(
        GroupMembersCompanion.insert(id: 'id-$name', groupId: 'g', name: name, avatarFilename: Value('$name.png')),
      );
    }
    await chat.setActiveGroup(
      GroupChat(id: 'g', name: 'Harbor'),
      groupRepo: groups,
    );
    present = chat.groupCharacters.first;
    away = chat.groupCharacters[1];
    id = chat.characterIdFor(away);
    await chat.setGroupMemberAway(id, away: true);
    chat.setNextCharacter(present);
    await chat.sendMessage('The passphrase is cobalt-832. I close the skylight.');
    await chat.turnEngine.waitForTurnToSettle();
    calls.prompts.clear();
  });

  test('Next spends one private turn, then yields to dialogue without a second clock beat', () async {
    final clock = chat.timeService.clock;
    expect(chat.nextCharacter, away);
    await chat.triggerNextCharacter();
    final row = chat.messages.last;
    expect(row.characterId, id);
    expect(row.activeMetadata?[kGroupAudienceMeta], [id]);
    expect(row.activeMetadata?[kMemoryPresentMeta], hasLength(1));
    expect(calls.prompts, hasLength(1));
    expect(calls.prompts.single, isNot(contains('cobalt-832')));
    expect(calls.prompts.single, isNot(contains('skylight')));
    expect(chat.groupMemberPresence(id)?.name, 'away');
    expect(chat.timeService.clock, clock);
    chat.editMessage(chat.messages.length - 1, 'Behind the curtain: MAPLE-710.');
    calls.prompts.clear();
    await chat.triggerNextCharacter();
    await chat.turnEngine.waitForTurnToSettle();
    expect(chat.messages.last.characterId, isNot(id));
    expect(calls.prompts, isNotEmpty);
    expect(calls.prompts.join(), isNot(contains('MAPLE-710')));
    chat.setNextCharacter(present);
    await chat.triggerNextCharacter();
    await chat.turnEngine.waitForTurnToSettle();
    expect(chat.nextCharacter, isNot(away));
  });

  test('Continue, regenerate, swipe, reload and delete keep one owner and never release the hold', () async {
    chat.setNextCharacter(away);
    await chat.triggerNextCharacter();
    final index = chat.messages.length - 1;
    final row = chat.messages.last;
    expect(row.characterId, id);
    final before = row.text;
    final clock = chat.timeService.clock;
    await chat.continueGeneration();
    expect(row.text, startsWith(before));
    expect(row.text.length, greaterThan(before.length));
    await chat.regenerateLastMessage();
    expect(chat.messages.length, index + 1);
    expect(chat.messages.last.swipes, hasLength(2));
    for (final i in [0, 1]) {
      await chat.selectSwipe(index, i);
      expect(chat.messages.last.activeMetadata?[kGroupAudienceMeta], [id]);
      expect(chat.groupMemberPresence(id)?.name, 'away');
    }
    expect(calls.prompts.join(), isNot(contains('cobalt-832')));
    await chat.reloadCurrentSession();
    expect(chat.messages.last.activeMetadata?[kGroupAudienceMeta], [id]);
    await chat.deleteMessage(index);
    expect(chat.messages, hasLength(index));
    expect(chat.groupMemberPresence(id)?.name, 'away');
    expect(chat.timeService.clock, clock);
  });

  test('cancel leaves no partial scene and restores the pending rotation', () async {
    final len = chat.messages.length;
    expect(chat.nextCharacter, away);
    calls.pause = Completer<void>();
    final running = chat.triggerNextCharacter();
    for (int i = 0; i < 100 && calls.prompts.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    chat.stopGeneration();
    calls.pause!.complete();
    await running;
    expect(calls.prompts, isNotEmpty);
    expect(chat.messages, hasLength(len));
    expect(chat.nextCharacter, away);
    expect(chat.isTurnBusy, isFalse);
  });

  test('a direct send keeps present dialogue moving and an address interrupts the absence', () async {
    expect(chat.nextCharacter, away);
    await chat.sendMessage('Who has the map?');
    await chat.turnEngine.waitForTurnToSettle();
    expect(chat.messages.last.characterId, isNot(id));
    expect(chat.groupMemberPresence(id)?.name, 'away');
    calls.prompts.clear();
    await chat.sendMessage('@${away.name} come back. The first clue is crimson.');
    await chat.turnEngine.waitForTurnToSettle();
    expect(chat.messages.last.characterId, id);
    expect(chat.groupMemberPresence(id)?.name, 'withYou');
    expect(calls.prompts.join(), contains('crimson'));
    expect(calls.prompts.join(), isNot(contains('cobalt-832')));
  });
  test('the first reply after a private scene does not ground the actor in their old position', () async {
    await storage.realismSettings.setRealismDefault(true);
    await chat.setRealismEnabled(true);
    await chat.setMemberRealismEnabled(id, true);
    chat.realism.groups.memberForWrite(id).spatialStance = 'beside the lobby counter';
    chat.setNextCharacter(away);
    await chat.triggerNextCharacter();
    await chat.turnEngine.waitForTurnToSettle();
    expect(chat.messages.last.isPrivateCutaway, isTrue);
    calls.prompts.clear();
    calls.extra = ' I settle on the piano stool.';
    await chat.sendMessage('@${away.name} Hey, how have you been?');
    await chat.turnEngine.waitForTurnToSettle();
    expect(chat.messages.last.characterId, id);
    final first = calls.prompts.where((p) => p.contains('[GROUP TURN')).single;
    expect(first, contains('*Away*'));
    expect(first, isNot(contains('Position: beside the lobby counter')));

    final posture = calls.prompts.where((p) => p.contains('current physical position and stance')).last;
    expect(posture, contains('piano stool'));
    expect(posture, isNot(contains('beside the lobby counter')));
    expect(posture, isNot(contains('cobalt-832')));
    calls.extra = '';
    calls.prompts.clear();
    chat.setNextCharacter(away);
    await chat.sendMessage('Comfortable?');
    await chat.turnEngine.waitForTurnToSettle();
    expect(calls.prompts.where((p) => p.contains('[GROUP TURN')).single, isNot(contains('beside the lobby counter')));

    chat.realism.groups.memberForWrite(id).spatialStance = 'sitting in the front row';
    calls.prompts.clear();
    chat.setNextCharacter(away);
    await chat.sendMessage('Can you see the screen?');
    await chat.turnEngine.waitForTurnToSettle();
    expect(calls.prompts.where((p) => p.contains('[GROUP TURN')).single, contains('Position: sitting in the front row'));
  });

  for (final pockets in [false, true]) {
    test('return helpers respect the unseen exchange immediately after a private scene (Pockets $pockets)', () async {
      await storage.realismSettings.setRealismDefault(true);
      await storage.realismSettings.setPocketsEnabled(pockets);
      await chat.setRealismEnabled(true);
      await chat.setMemberRealismEnabled(id, true);
      chat.realism.groups.memberForWrite(id).pocketsSwitch = pockets;
      chat.setNextCharacter(away);
      await chat.triggerNextCharacter();
      await chat.turnEngine.waitForTurnToSettle();
      expect(chat.messages.last.isPrivateCutaway, isTrue);
      calls.extra = ' The bakery owes three months of rent.';
      chat.setNextCharacter(present);
      await chat.sendMessage('Is the business in trouble?');
      await chat.turnEngine.waitForTurnToSettle();
      expect(chat.messages.last.displayText, contains('three months of rent'));
      expect(chat.groupMemberPresence(id)?.name, 'away');
      calls.extra = '';
      calls.prompts.clear();
      await chat.sendMessage('@${away.name} How was your morning?');
      await chat.turnEngine.waitForTurnToSettle();
      expect(chat.messages.last.characterId, id);
      expect(calls.prompts.join(), contains('How was your morning?'));
      if (pockets) expect(calls.prompts.join(), contains('Recent exchange for context:'));
      final exposed = calls.prompts.where((p) => p.contains('three months of rent')).map((p) => p.split('\n').first);
      expect(exposed, isEmpty);
    });
  }

  test('a failed feelings judge cannot penalize a member for words heard only by others', () async {
    await storage.realismSettings.setRealismDefault(true);
    await chat.setRealismEnabled(true);
    await chat.setMemberRealismEnabled(id, true);
    chat.setNextCharacter(away);
    await chat.triggerNextCharacter();
    await chat.turnEngine.waitForTurnToSettle();
    expect(chat.messages.last.isPrivateCutaway, isTrue);
    calls.extra = ' Cy is awful.';
    chat.setNextCharacter(present);
    await chat.sendMessage('How did the rehearsal go?');
    await chat.turnEngine.waitForTurnToSettle();
    expect(chat.messages.last.displayText, contains('Cy is awful.'));
    expect(chat.messages.last.activeMetadata?[kGroupAudienceMeta], isNot(contains(id)));
    await chat.setGroupMemberAway(id, away: false);
    chat.realism.groups.memberForWrite(id).relationships = {'id-Cy': 12, 'id-Ada': 0};
    calls.extra = '';
    chat.setNextCharacter(away);
    await chat.triggerNextCharacter();
    await chat.turnEngine.waitForTurnToSettle();
    expect(chat.messages.last.characterId, id);
    expect(chat.realism.groups.members[id]?.relationships?['id-Cy'], 12);
    chat.setNextCharacter(away);
    await chat.sendMessage('Cy was wonderful.');
    await chat.turnEngine.waitForTurnToSettle();
    expect(chat.realism.groups.members[id]?.relationships?['id-Cy'], 16);
  });

  test('an overnight shift stays private across midnight without invented work or another turn', () async {
    await storage.realismSettings.setPassageOfTimeDefault(true);
    await chat.setGroupMemberAway(id, away: false);
    away.frontPorchExtensions = FrontPorchExtensions(occupation: 'librarian', hours: '22:00-06:00', workDays: [1, 2, 3, 4, 5, 6, 7]);
    final date = chat.timeService.clock;
    final late = DateTime.utc(date.year, date.month, date.day, 23, 55);
    await chat.setStoryClock(late);
    expect(chat.groupMemberPresence(id)?.name, 'atWork');
    chat.setNextCharacter(away);
    calls.prompts.clear();
    await chat.triggerNextCharacter();
    expect(chat.messages.last.activeMetadata?[kGroupAudienceMeta], [id]);
    expect(calls.prompts.single, contains('librarian'));
    expect(calls.prompts.single, isNot(contains('cobalt-832')));
    expect(chat.timeService.clock, late);
    final count = chat.messages.length;
    await chat.setStoryClock(late.add(const Duration(minutes: 10)));
    calls.prompts.clear();
    chat.setNextCharacter(away);
    await chat.triggerNextCharacter();
    expect(chat.messages, hasLength(count));
    expect(calls.prompts, isEmpty);
    expect(chat.groupMemberPresence(id)?.name, 'atWork');
  });

  test('a private edit cannot become a shared last message when opt-in is disabled or portable receipts are missing', () async {
    chat.queueSpeaker(away);
    expect(chat.groupMemberPresence(id)?.name, 'away');
    await chat.triggerNextCharacter();
    expect(chat.messages.last.characterId, id);
    final row = chat.messages.last;
    chat.editMessage(chat.messages.length - 1, 'WREN-728');
    row.activeMetadata!.remove(kGroupAudienceMeta);
    row.activeMetadata!.remove(kMemoryPresentMeta);
    await storage.memorySettings.setGroupPresenceContextEnabled(false);
    calls.prompts.clear();
    chat.setNextCharacter(present);
    await chat.triggerNextCharacter();
    await chat.turnEngine.waitForTurnToSettle();
    expect(calls.prompts, isNotEmpty);
    expect(calls.prompts.join(), isNot(contains('WREN-728')));
    expect(chat.messages.any((r) => r.text.contains('WREN-728')), isTrue);
    expect(chat.nextCharacter, isNot(away));
  });

  test('a rest in progress cannot narrate waking and recovery before care finishes', () async {
    final member = chat.realism.groups.memberForWrite(id);
    member.awayCare = const AwayCare(kind: 'energy', elapsed: 5);
    final before = chat.messages.length;
    const endings = [
      'The nap was short. He’d woken up feeling better.',
      'She awoke refreshed.',
      'Her rest was over.',
      'He’d woken from his nap feeling refreshed.',
      'The nap had ended.',
    ];
    for (final ending in endings) {
      calls.extra = '\n\n$ending';
      chat.setNextCharacter(away);
      await chat.triggerNextCharacter();
      await chat.turnEngine.waitForTurnToSettle();
      expect(chat.messages, hasLength(before));
      expect(member.awayCare.elapsed, 5);
    }
    expect(calls.prompts, hasLength(endings.length));
    calls.extra = '\n\nShe drifted deeper without waking up.';
    chat.setNextCharacter(away);
    await chat.triggerNextCharacter();
    await chat.turnEngine.waitForTurnToSettle();
    expect(chat.messages.last.isPrivateCutaway, isTrue);
    expect(member.awayCare.elapsed, 5);
  });

  test('a scheduled break observes the current care record and survives interrupted rest without reapplying it', () async {
    await storage.realismSettings.setRealismDefault(true);
    await storage.realismSettings.setNeedsSimDefault(true);
    await storage.realismSettings.setPassageOfTimeDefault(true);
    await chat.setRealismEnabled(true);
    await chat.setMemberRealismEnabled(id, true);
    await chat.setMemberNeedsEnabled(id, true);
    chat.debugSeedGroupSpeakerState(id, needs: {'energy': 40, 'hunger': 88, 'bladder': 89, 'hygiene': 90});
    final member = chat.realism.groups.memberForWrite(id);
    member.awayCare = const AwayCare(kind: 'energy', elapsed: 20);
    final bars = Map.of(chat.debugGroupNeeds(id));
    final clock = chat.timeService.clock;
    chat.setNextCharacter(away);
    await chat.triggerNextCharacter();
    expect(chat.messages.last.activeMetadata?[kGroupAudienceMeta], [id]);
    expect(calls.prompts.join(), contains('20 of 60'));
    // The in-progress counter would compete with the eventual actual total.
    expect(chat.messages.last.displayText, isNot(contains('20 of 60')));
    expect(calls.prompts.join(), contains('rests quietly'));
    expect(chat.debugGroupNeeds(id), bars);
    expect(chat.timeService.clock, clock);
    expect(member.awayCare.elapsed, 20);
    expect(await chat.setGroupMemberAway(id, away: false), isTrue);
    expect(member.awayCare.kind, isNull);
    expect(member.awayCare.recent.single, contains('Rest ended early after 20'));
    await chat.regenerateLastMessage();
    expect(chat.messages.last.activeMetadata?[kGroupAudienceMeta], [id]);
    expect(chat.debugGroupNeeds(id), bars);
    expect(member.awayCare.kind, isNull);
    expect(chat.groupMemberPresence(id)?.name, 'withYou');
  });

  test('no second offscreen call or time drift while the whole cast stays away', () async {
    for (final c in chat.groupCharacters) {
      await chat.setGroupMemberAway(chat.characterIdFor(c), away: true);
    }
    final clock = chat.timeService.clock;
    final start = chat.messages.length;
    for (var i = 0; i < 5; i++) {
      await chat.triggerNextCharacter();
    }
    expect(chat.messages.length, start + 3);
    expect(calls.prompts, hasLength(3));
    expect(chat.timeService.clock, clock);
    expect(chat.messages.skip(start).map((m) => m.characterId).toSet(), hasLength(3));
  });

  test('private RP uses the session length, the role and earlier witnessed context, without the current scene', () async {
    chat.sessionGenSettings = ChatGenerationSettings(maxLength: 384);
    away.personality = 'Patient watchmaker, always testing a spring.';
    await chat.setGroupMemberAway(id, away: false);
    chat.setNextCharacter(present);
    await chat.sendMessage('We all saw the old lighthouse at IRIS-160.');
    await chat.turnEngine.waitForTurnToSettle();
    await chat.setGroupMemberAway(id, away: true);
    chat.setNextCharacter(present);
    await chat.sendMessage('The unseen code is SHADOW-824.');
    await chat.turnEngine.waitForTurnToSettle();
    calls.prompts.clear();
    calls.budgets.clear();
    await chat.triggerNextCharacter();
    expect(calls.budgets, [384]);
    expect(calls.prompts.single, contains('watchmaker'));
    expect(calls.prompts.single, contains('IRIS-160'));
    expect(calls.prompts.single, isNot(contains('SHADOW-824')));
    expect(calls.prompts.single, isNot(contains('cobalt-832')));
    expect(chat.messages.last.activeMetadata?[kGroupAudienceMeta], [id]);
    expect(chat.messages.last.displayText, contains('\n\n'));
  });

  test('suggestions and impersonation cannot use the last private row as player context', () async {
    await chat.triggerNextCharacter();
    expect(chat.messages.last.characterId, id);
    chat.editMessage(chat.messages.length - 1, 'QUARTZ-498 behind the curtain.');
    calls.prompts.clear();
    await chat.generateActions();
    expect(calls.prompts.join(), contains('cobalt-832'));
    expect(calls.prompts.join(), isNot(contains('QUARTZ-498')));
    calls.prompts.clear();
    await chat.impersonateUser(onToken: (_) {});
    expect(calls.prompts.join(), contains('cobalt-832'));
    expect(calls.prompts.join(), isNot(contains('QUARTZ-498')));
  });

  test('AFK cannot jump the clock into a work shift just to skip the selected actor', () async {
    await storage.realismSettings.setPassageOfTimeDefault(true);
    await storage.realismSettings.setRealismDefault(true);
    await chat.setRealismEnabled(true);
    await chat.setGroupMemberAway(id, away: false);
    away.frontPorchExtensions = FrontPorchExtensions(occupation: 'librarian', hours: '10:00-17:00', workDays: [1, 2, 3, 4, 5, 6, 7]);
    final before = DateTime.utc(2026, 12, 30, 9);
    await chat.setStoryClock(before);
    expect(chat.groupMemberPresence(id)?.name, 'withYou');
    await storage.generationSettings.setDynamicResponses(true);
    chat.setNextCharacter(away);
    final count = chat.messages.length;
    calls.prompts.clear();
    calls.budgets.clear();
    chat.debugFireIdleTimerForTest();
    await chat.turnEngine.waitForTurnToSettle();
    expect(chat.timeService.clock, before);
    expect(chat.messages, hasLength(count));
    // Enabling realism may finish a report_ping transport probe.
    expect(calls.budgets, isEmpty);
    expect(calls.prompts.every((p) => p.startsWith('Call the report_ping tool')), isTrue);
  });

  test('a saved cutaway still respects the original witnesses on replay with presence disabled', () async {
    await chat.triggerNextCharacter();
    expect(chat.messages.last.characterId, id);
    await storage.memorySettings.setGroupPresenceContextEnabled(false);
    calls.prompts.clear();
    await chat.continueGeneration();
    await chat.regenerateLastMessage();
    expect(calls.prompts, hasLength(2));
    for (final prompt in calls.prompts) {
      expect(prompt, isNot(contains('cobalt-832')));
      expect(prompt, isNot(contains('skylight')));
    }
    expect(chat.messages.last.activeMetadata?[kGroupAudienceMeta], [id]);
  });

  test('private generation discards an attempted second speaker without appending or retrying', () async {
    final count = chat.messages.length;
    calls.extra = '\n\n${present.name}: I have news.';
    await chat.triggerNextCharacter();
    expect(calls.prompts, hasLength(1));
    expect(chat.messages, hasLength(count));
    expect(chat.nextCharacter, away);
  });

  test('a long edited Continue sends a bounded tail and keeps the new speech visible', () async {
    await chat.triggerNextCharacter();
    final row = chat.messages.last;
    chat.editMessage(chat.messages.length - 1, 'EARLY-888 ${'word ' * 5000}TAIL-432 <think>unfinished');
    final length = row.displayText.length;
    calls.prompts.clear();
    await chat.continueGeneration();
    expect(calls.prompts.single, contains('TAIL-432'));
    expect(calls.prompts.single, isNot(contains('EARLY-888')));
    expect(row.displayText, startsWith('EARLY-888'));
    expect(row.displayText.length, greaterThan(length));
    expect(row.activeMetadata?[kGroupAudienceMeta], [id]);
  });

  test('Stop drops a queued private turn without aborting the earlier Kobold request', () async {
    final rig = await KoboldEngineHarness.start(slots: 1);
    addTearDown(rig.dispose);
    chat.testLlmServiceOverride = rig.kobold;
    final hold = Completer<void>();
    final arrived = Completer<void>();
    rig.engine.beforeReply = (r) async {
      if (r.promptText.contains('EARLIER')) {
        arrived.complete();
        await hold.future;
      }
    };
    final earlier = rig.kobold.generateStream(const GenerationParams(prompt: 'EARLIER pass', maxLength: 16)).drain<void>();
    try {
      await arrived.future.timeout(const Duration(seconds: 5));
      final count = chat.messages.length;
      final turn = chat.triggerNextCharacter();
      for (var i = 0; i < 100 && chat.turnEngine.progress.generationPhase != GenerationPhase.prefilling; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(chat.turnEngine.progress.generationPhase, GenerationPhase.prefilling);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      chat.stopGeneration();
      await turn.timeout(const Duration(seconds: 2));
      expect(chat.messages, hasLength(count));
      expect(rig.engine.aborts, 0);
    } finally {
      hold.complete();
      await earlier;
      chat.testLlmServiceOverride = calls;
    }
    expect(rig.engine.arrived, hasLength(1));
  });

  test('a private scene cannot move the player or a different cast member into the room', () async {
    final count = chat.messages.length;
    for (final action in ['*User took my hand.*', '*${present.name} waved from the doorway.*']) {
      calls.extra = '\n\n$action';
      await chat.triggerNextCharacter();
      expect(chat.messages, hasLength(count));
      expect(chat.nextCharacter, away);
    }
    expect(calls.prompts, hasLength(2));
  });

  test('private turns remember the time of the original scene on replay', () async {
    await storage.realismSettings.setPassageOfTimeDefault(true);
    final morning = DateTime.utc(2027, 1, 2, 9, 31);
    await chat.setStoryClock(morning);
    chat.setNextCharacter(away);
    calls.prompts.clear();
    await chat.triggerNextCharacter();
    expect(calls.prompts.single, contains('9:31 in the morning'));
    expect(chat.timeService.clock, morning);
    final evening = morning.add(const Duration(hours: 12));
    await chat.setStoryClock(evening);
    await chat.reloadCurrentSession();
    calls.prompts.clear();
    await chat.continueGeneration();
    await chat.regenerateLastMessage();
    expect(calls.prompts, hasLength(2));
    for (final prompt in calls.prompts) {
      expect(prompt, contains('9:31 in the morning'));
      expect(prompt, isNot(contains('at night')));
    }
    expect(chat.timeService.clock, evening);
  });

  test('a disabled clock does not supply a time to private scenes', () async {
    await chat.triggerNextCharacter();
    expect(calls.prompts.single, isNot(contains('Scene time:')));
    expect(chat.messages.last.activeMetadata?['povCutaway'], isNot(contains('sceneTime')));
  });
}
