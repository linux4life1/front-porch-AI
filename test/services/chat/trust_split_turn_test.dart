// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart'
    show GroupRealismKeys, kTrustPreJudge, kTrustPreRepair, rejectedTurnRewindPatch;
import 'package:front_porch_ai/services/chat/prompt_injection/trust_swing.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/chat_realism_read.dart';

import '../../helpers/chat_db_teardown.dart';
import '../../helpers/chat_service_harness.dart';

class _TrustInput extends LLMService {
  int? delta = 0;
  int recovery = 25;
  String prose = 'Ada watches the changing light.';
  int repairCalls = 0;
  bool failRepairOnce = false;

  @override
  bool get isReady => true;

  @override
  String get backendName => 'Trust input';

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    final prompt = params.prompt;
    if (params.systemPrompt != null) {
      yield prose;
    } else if (prompt.contains('trust_recovery')) {
      repairCalls++;
      if (failRepairOnce) {
        failRepairOnce = false;
        return;
      }
      yield '{"trust_recovery":$recovery,"verdict":"partial","reason":"A start."}';
    } else if (prompt.contains('relationship_delta')) {
      final current = delta;
      if (current != null) yield '{"relationship_delta":0,"trust_delta":$current}';
    } else if (prompt.contains('emotion_intensity')) {
      yield '{"emotion":"neutral","emotion_intensity":"mild"}';
    }
  }
}

Map<String, Object?> _trustState(Map state) => {
  'trustLevel': state['trustLevel'],
  'pendingTrustRepair': state['pendingTrustRepair'],
  for (final key in GroupRealismKeys.trustRegisters) key: state[key],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');

  late AppDatabase db;
  late StorageService storage;
  late CharacterRepository repo;
  late ChatService chat;
  late _TrustInput model;

  setUp(() async {
    final home = await Directory.systemTemp.createTemp('fpai_trust_split_');
    messenger.setMockMethodCallHandler(pathProvider, (_) async => home.path);
    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'realism_default': true,
      'needs_sim_default': false,
      'passage_of_time_default': false,
    });
    db = AppDatabase.forTesting();
    storage = StorageService();
    repo = CharacterRepository(db, storage);
    model = _TrustInput();
    chat = buildTestChatService(db, storage, repository: repo, llm: model);
    await storage.initialized;
    await storage.realismSettings.setOneShotMode(OneShotMode.off);
    addTearDown(() async {
      await disposeChatThenCloseDb(chat, db);
      messenger.setMockMethodCallHandler(pathProvider, null);
      await home.delete(recursive: true);
    });
  });

  Future<void> settle() async {
    for (var i = 0; i < 400 && (chat.isGenerating || chat.isSettlingTurn); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await chat.flushPendingSaves();
  }

  Future<void> enterSolo() async {
    await chat.setActiveCharacter(
      CharacterCard(
        name: 'Ada',
        firstMessage: 'Evening.',
        frontPorchExtensions: FrontPorchExtensions(realismEnabled: true, needsSimEnabled: false),
      )..dbId = 'trust-solo',
    );
    await settle();
    // An older imported greeting has no realism state.
    for (final message in chat.messages) {
      message.activeMetadata?.remove('realism_state');
    }
  }

  Future<void> enterGroup() async {
    await db.insertGroup(GroupsCompanion.insert(id: 'trust-group', name: 'Porch Pair'));
    for (final name in ['Ada', 'Ben']) {
      await db.insertGroupMember(
        GroupMembersCompanion.insert(
          id: name.toLowerCase(),
          groupId: 'trust-group',
          name: name,
          avatarFilename: Value('${name.toLowerCase()}.png'),
          frontPorchExtensions: const Value('{"realism_engine":{"realism_enabled":true}}'),
        ),
      );
    }
    await chat.setActiveGroup(
      GroupChat(id: 'trust-group', name: 'Porch Pair'),
      groupRepo: GroupChatRepository(storage, db),
    );
    await chat.setRealismEnabled(true);
    await settle();
  }

  Map<String, Object?> stampedTrust() {
    final stamp = chat.messages.last.activeMetadata?['realism_state'] as Map;
    expect(stamp.keys, containsAll(GroupRealismKeys.trustRegisters));
    return _trustState(stamp);
  }

  for (final group in [false, true]) {
    test(
      '${group ? 'group' : '1:1'} first repair reply retains its trust state through repeated regen and swipe',
      () async {
        if (group) {
          await enterGroup();
        } else {
          await enterSolo();
        }
        final rel = chat.relationshipService;
        rel.loadScalars(
          affectionScore: 0,
          longTermScore: 0,
          trustLevel: -30,
          longTermTrust: 800,
          turnsSinceTrustCheck: 2,
        );
        rel.applyTrustDelta(-22);
        final speaker = group ? chat.groupCharacters.firstWhere((c) => c.name == 'Ada') : chat.activeCharacter!;
        final sid = chat.characterIdFor(speaker);
        final other = group ? chat.characterIdFor(chat.groupCharacters.firstWhere((c) => c.name == 'Ben')) : '';
        if (group) chat.realism.dance.saveScalarsIntoGroup(sid);
        final otherBefore = chat.realism.groups.members[other]?.toJson();
        if (group) chat.setNextCharacter(speaker);
        model.failRepairOnce = true;
        await chat.sendMessage('I can explain why I did that.');
        await settle();
        expect(chat.messages.last.sender, 'Ada');
        expect(model.repairCalls, 2);
        expect(chat.messages.last.activeMetadata?[kTrustPreRepair], -52);
        final preJudge = chat.messages.last.activeMetadata?[kTrustPreJudge] as Map;
        expect(preJudge['pendingTrustRepair'], true);
        final original = stampedTrust();
        expect(original['trustLevel'], -27);
        expect(original['longTermTrust'], 800);
        expect(original['trustCapLevel'], 5);
        expect(original['turnsSinceTrustBreach'], 1);
        expect(original['turnsSinceTrustCheck'], 2);

        for (var i = 0; i < 5; i++) {
          await chat.regenerateLastMessage();
          await settle();
          expect(stampedTrust(), original);
          expect(chat.messages.last.swipes.length, greaterThan(1));
          if (group) {
            final member = chat.realism.groups.members[sid]!;
            expect(member.trust, -27);
            expect(member.longTermTrust, 800);
            expect(chat.realism.groups.members[other]?.toJson(), otherBefore);
          }
          await chat.selectSwipe(chat.messages.length - 1, 0);
          expect(stampedTrust(), original);
        }
        expect(model.repairCalls, 7);
      await chat.deleteMessage(chat.messages.length - 1);
      await settle();
      if (group) {
        final member = chat.realism.groups.members[sid]!;
        expect(member.trust, -52);
        expect(member.trustRepairPending, true);
        expect(member.turnsSinceTrustBreach, 0);
      }

      },
    );
  }

  test('clamped first reply with no earlier stamp replays the same breach', () async {
    await enterSolo();
    chat.relationshipService.loadScalars(affectionScore: 0, longTermScore: 0, trustLevel: 0, longTermTrust: 400);
    model.delta = -200;
    await chat.sendMessage('You can no longer count on me.');
    await settle();
    final original = stampedTrust();
    expect(original['trustLevel'], -185);
    expect(original['pendingTrustRepair'], true);
    for (var i = 0; i < 5; i++) {
      await chat.regenerateLastMessage();
      await settle();
      final undo = chat.messages.last.activeMetadata?[kTrustPreJudge] as Map;
      expect(undo['trustLevel'], 0);
      expect(undo['pendingTrustRepair'], false);
      expect(stampedTrust(), original);
    }
    expect(model.repairCalls, 0);
  });

  test('only full old stamps seed the trust split and partial patches preserve it', () async {
    await enterSolo();
    final rel = chat.relationshipService;
    rel.loadScalars(
      affectionScore: 0,
      longTermScore: 0,
      trustLevel: -60,
      longTermTrust: 400,
      turnsSinceTrustCheck: 2,
      turnsSinceTrustDecayCheck: 2,
      turnsSinceTrustChange: 22,
      trustCapLevel: 3,
      trustBreachLevel: 3,
      turnsSinceTrustBreach: 15,
      trustCapHostility: -7,
    );
    final full = chat.debugCaptureRealismStateForFpchat();
    expect(full.keys, containsAll(GroupRealismKeys.trustRegisters));
    rel.restoreFromMessageState(rejectedTurnRewindPatch(full));
    rel.restoreFromMessageState({'turnsSinceDecayCheck': 3, 'spatialStance': 'nearby'});
    expect(rel.captureTrustState(), _trustState(full));
    final old = Map.of(full)..removeWhere((key, _) => GroupRealismKeys.trustRegisters.contains(key));
    rel.restoreFromMessageState(old);
    expect(rel.longTermTrust, -60);
    expect(rel.turnsSinceTrustBreach, 999);
    expect(rel.trustCapLevel, 0);
    rel.restoreFromMessageState(full);
    expect(rel.captureTrustState(), _trustState(full));
  });

  test('a saved session reloads its trust registers and exposes both bars to the web', () async {
    await enterSolo();
    final rel = chat.relationshipService;
    rel.loadScalars(
      affectionScore: 0,
      longTermScore: 0,
      trustLevel: 110,
      longTermTrust: 400,
      turnsSinceTrustCheck: 2,
      turnsSinceTrustDecayCheck: 2,
      turnsSinceTrustChange: 22,
      trustCapLevel: 3,
      trustBreachLevel: 4,
      turnsSinceTrustBreach: 12,
      trustCapHostility: -7,
    );
    await chat.sendMessage('I left the lamp by the window.');
    await settle();
    final id = chat.currentSessionId!;
    final before = rel.captureTrustState();
    model.prose = 'A moth circles the lamp.';
    await chat.continueGeneration();
    await settle();
    expect(chat.messages.last.text, endsWith(model.prose));
    expect(rel.captureTrustState(), before);
    rel.resetForFreshChat();
    await chat.loadSession(id);
    expect(rel.captureTrustState(), before);
    final web = ChatRealismRead(chat).snapshot();
    expect(web['longTermTrust'], {
      'score': 421,
      'level': 3,
      'label': 'Trusted',
      'percent': 0.12,
      'details': 'Trusted · Rung 3 of 7\n154 points to Confidant\nHighest rung · Blind Trust',
    });
    final trust = web['trust'] as Map;
    expect(trust['level'], 109);
    expect(trust['rung'], {'points': 29, 'target': 30});
    expect(trust['details'], 'Deeply Trusting · Rung 5 of 7\n1 point to Implicit Trust\nHighest rung · Blind Trust');
    rel.setTrustLevelForRevert(110);
    final nextRung = ChatRealismRead(chat).snapshot()['trust'] as Map;
    expect(nextRung['rung'], {'points': 0, 'target': 35});
    expect(nextRung['percent'], 0);
    rel.setTrustLevelForRevert(109);

    final package = await chat.exportToFpchat();
    expect(package, isNotNull);
    final imported = await chat.importChatPackage(package!);
    expect(imported.fullRestore, true);
    expect(rel.captureTrustState(), before);
  });

  test('marking a group promise broken changes its owner’s trust and arms only their repair', () async {
    await enterGroup();
    final ada = chat.groupCharacters.firstWhere((card) => card.name == 'Ada');
    final ben = chat.groupCharacters.firstWhere((card) => card.name == 'Ben');
    final aid = chat.characterIdFor(ada);
    final bid = chat.characterIdFor(ben);
    chat.setNextCharacter(ada);
    await chat.sendMessage('The telescope is put away.');
    await settle();
    final sessionId = chat.currentSessionId!;
    final store = chat.realism.journalStore;
    final owner = chat.realism.groups.memberForWrite(bid)
      ..trust = -30
      ..longTermTrust = 800;
    final otherBefore = chat.realism.groups.memberForWrite(aid).toJson();
    await store.addCard(
      sessionId: sessionId,
      characterId: bid,
      content: 'They gave their word to bring the telescope.',
      category: 'moment',
      kind: 'promise',
      maxCards: 30,
    );
    final promise = (await chat.realism.promiseDebt.listOpen(sessionId, bid)).single;
    expect(await chat.resolvePromiseManually(characterId: bid, cardId: promise.cardId, kept: false), true);
    expect(owner.trust, -52);
    expect(owner.trustCapLevel, 5);
    expect(owner.trustRepairPending, true);
    expect(owner.turnsSinceTrustCheck, 0);
    expect(chat.realism.groups.members[aid]?.toJson(), otherBefore);
  });

  test('a promise breach gets the final word, then an apology eases its swing', () async {
    await enterSolo();
    final rel = chat.relationshipService;
    rel.loadScalars(affectionScore: 0, longTermScore: 0, trustLevel: -30, longTermTrust: 800);
    final before = ChatMessage(
      text: 'Will you be there?',
      sender: 'Ada',
      isUser: false,
      metadata: {'realism_state': chat.debugCaptureRealismStateForFpchat()},
    );
    chat.realism.session.messages.add(before);
    rel.applyTrustDelta(-22);
    final preRepair = rel.trustLevel;
    rel.consumePendingTrustRepair();
    rel.applyTrustDelta(25);
    final injection = chat.realism.relationshipInjection;
    chat.realism.registers.pending = {kTrustPreRepair: preRepair, 'trust_repair_verdict': 'partial'};
    final fresh = injection.buildTrustBehaviorInjection();
    expect(fresh, isNot(contains('Deep down')));
    expect(
      fresh,
      endsWith('When asked something personal, Ada answers briefly in their usual voice. '
          'They can set a firm boundary and stay engaged with the practical conversation. '
          'They keep private details and deeper feelings to themselves.'),
    );

    final afterRepair = ChatMessage(
      text: 'I hear you.',
      sender: 'Ada',
      isUser: false,
      metadata: {...chat.realism.registers.pending!, 'realism_state': chat.debugCaptureRealismStateForFpchat()},
    );
    chat.realism.session.messages
      ..add(afterRepair)
      ..add(ChatMessage(text: 'I understand.', sender: 'User', isUser: true));
    chat.realism.registers.pending = null;
    final eased = injection.buildTrustBehaviorInjection();
    expect(
      eased,
      startsWith(
        'Deep down, Ada has come to trust {{user}} over a long history together, even if that trust has been shaken lately.',
      ),
    );
    expect(
      eased,
      endsWith('Ada is still unsettled by the recent blow to their trust in {{user}}, though it is easing. '
          'If the conversation turns personal, Ada names one small feeling plainly. '
          'They can acknowledge the effort to repair things and keep deeper feelings private.'),
    );

    final older = <ChatMessage>[
      for (var i = 0; i < 6; i++) ChatMessage(text: 'Quiet turn', sender: 'User', isUser: true),
      afterRepair,
      before,
    ];
    expect(
      deriveTrustSwing(messages: older, liveTrust: rel.trustLevel, pending: null, isSpeaker: (_) => true),
      isNull,
    );
  });

  test('the current trust tier governs disclosure when the longer history disagrees', () async {
    await enterSolo();
    final rel = chat.relationshipService;
    final injection = chat.realism.relationshipInjection;

    rel.loadScalars(affectionScore: 0, longTermScore: 0, trustLevel: -55, longTermTrust: 800);
    final guarded = injection.buildTrustBehaviorInjection();
    expect(guarded, startsWith('Deep down, Ada has come to trust'));
    expect(guarded, endsWith('They keep deeper feelings private.'));

    rel.loadScalars(affectionScore: 0, longTermScore: 0, trustLevel: 55, longTermTrust: -800);
    final candid = injection.buildTrustBehaviorInjection();
    expect(candid, startsWith('Deep down, Ada carries a long-standing distrust'));
    expect(candid, contains('When the conversation naturally turns personal, Ada shares one real feeling '
        'with {{user}} directly.'));
    expect(candid, endsWith('They can keep private history to themselves.'));

    rel.loadScalars(affectionScore: 0, longTermScore: 0, trustLevel: 90, longTermTrust: 800);
    chat.realism.session.messages.add(ChatMessage(
      text: 'We can talk about it.',
      sender: 'Ada',
      isUser: false,
      metadata: {'realism_state': chat.debugCaptureRealismStateForFpchat()},
    ));
    rel.setTrustLevelForRevert(55);
    final shakenButOpen = injection.buildTrustBehaviorInjection();
    expect(shakenButOpen, contains('Ada genuinely trusts {{user}}'));
    expect(shakenButOpen, contains('has just been badly shaken'));
    expect(shakenButOpen, contains('put a new condition on relying on {{user}}'));
    expect(shakenButOpen, isNot(contains('They keep private details and deeper feelings to themselves.')));
  });

  test(
    'each upper trust rung guides what the character shares and risks',
    () async {
      await enterSolo();
      final rel = chat.relationshipService;
      final injection = chat.realism.relationshipInjection;
      const guidance = {
        80: (
          'name what they feel about the moment',
          'accept practical help while keeping responsibility',
        ),
        110: (
          'offer one private detail when it matters',
          'carry out something that matters to them, and make the final decision themselves',
        ),
        145: (
          'share something they have never told anyone',
          'invite {{user}} into a decision that leaves them vulnerable',
        ),
        -80: (
          'keep personal details close',
          'keep important decisions in their own hands',
        ),
        -110: ('withhold confidences', 'make their own plan'),
        -145: ('share only what is needed', 'limiting access or stepping away'),
      };
      for (final entry in guidance.entries) {
        rel.loadScalars(
          affectionScore: 0,
          longTermScore: 0,
          trustLevel: entry.key,
        );
        final (openness, reliance) = entry.value;
        final prompt = injection.buildTrustBehaviorInjection();
        expect(prompt, contains(openness), reason: 'raw trust ${entry.key}');
        expect(prompt, contains(reliance), reason: 'raw trust ${entry.key}');
      }
    },
  );

  test('Classic Trust matches Rawhide tiers, fill, and reply text', () async {
    await enterSolo();
    await storage.realismSettings.setClassicTrustEnabled(true);
    final rel = chat.relationshipService;
    // Rawhide used the bond tiers and had separate trust progress segments.
    const tiers = [5, 15, 30, 50, 80];
    const segments = [0, 10, 25, 45, 70, 100];
    for (var score = -100; score <= 100; score++) {
      final abs = score.abs();
      final tier = tiers.where((bound) => bound <= abs).length * score.sign;
      final base = segments.lastWhere((bound) => bound <= abs);
      final target = segments.firstWhere((bound) => bound > abs, orElse: () => 100);
      rel.setTrustLevelForRevert(score);
      expect(rel.trustTier, tier, reason: 'Classic tier at $score');
      expect(rel.trustProgressTarget, target, reason: 'Classic bar at $score');
      expect(rel.trustProgressPercent, target == base ? 1.0 : (abs - base) / (target - base));
    }

    rel.loadScalars(affectionScore: 0, longTermScore: 0, trustLevel: 95, longTermTrust: 800);
    final injection = chat.realism.relationshipInjection;
    const rawhideTrust = "Ada trusts {{user}} at a rarely-given level — fully authentic, no performance, no guard; even never-told things may surface. "
        "Trust governs only how much depth and vulnerability Ada risks with {{user}} — never the baseline temperament: a warm character stays warm, "
        "a prickly one stays prickly, and guardedness shows in what is held back, not in going flat.";
    expect(injection.buildTrustBehaviorInjection(), rawhideTrust);
    rel.setTrustLevelForRevert(0);
    expect(injection.buildTrustBehaviorInjection(), isEmpty);
    expect(injection.buildRelationshipInjection(), contains('Trust is not the live question between them right now'));
    final web = ChatRealismRead(chat).snapshot();
    expect(web['classicTrustEnabled'], true);
    expect(web.containsKey('longTermTrust'), false);

    await storage.realismSettings.setClassicTrustEnabled(false);
    expect(rel.longTermTrust, 800);
    expect(injection.buildTrustBehaviorInjection(), startsWith('Deep down, Ada'));
    expect(ChatRealismRead(chat).snapshot()['longTermTrust'], isA<Map>());
  });

  test('switching to Classic Trust projects a wider score without truncating it on a no-op', () async {
    await enterSolo();
    final rel = chat.relationshipService;
    rel.setTrustLevelForRevert(151);
    await storage.realismSettings.setClassicTrustEnabled(true);

    final classic = ChatRealismRead(chat).snapshot()['trust'] as Map;
    expect(classic['level'], 100);
    expect(classic['tier'], 'Deeply Trusting');
    expect(classic.containsKey('rung'), false);
    rel.applyTrustDelta(5);
    expect(rel.trustLevel, 151);

    await storage.realismSettings.setClassicTrustEnabled(false);
    final split = ChatRealismRead(chat).snapshot()['trust'] as Map;
    expect(split['level'], 151);
    expect(split['rung'], {'points': 6, 'target': 40});

    await storage.realismSettings.setClassicTrustEnabled(true);
    rel.applyTrustDelta(-5);
    expect(rel.trustLevel, 95);
  });

  for (final group in [false, true]) {
    test('Classic Trust keeps Rawhide send, rewind and repair behavior in ${group ? 'groups' : '1:1 chats'}', () async {
      if (group) {
        await enterGroup();
      } else {
        await enterSolo();
      }
      await storage.realismSettings.setClassicTrustEnabled(true);
      final rel = chat.relationshipService;
      final actor = group ? chat.groupCharacters.firstWhere((card) => card.name == 'Ada') : chat.activeCharacter!;
      final sid = chat.characterIdFor(actor);
      final previous = chat.realism.groups.members.entries.where((entry) => entry.key != sid).firstOrNull;
      final otherTrust = previous?.value.trust;
      rel.loadScalars(
        affectionScore: 0, longTermScore: 0, trustLevel: 95, longTermTrust: 800,
        turnsSinceTrustCheck: 2, turnsSinceTrustChange: 11, turnsSinceTrustDecayCheck: 2,
        turnsSinceTrustBreach: 27,
      );
      if (group) {
        chat.realism.dance.saveScalarsIntoGroup(sid);
        chat.setNextCharacter(actor);
      }

      // A split turn would drift first and advance the third-judge check.
      model.delta = -40;
      await chat.sendMessage('I let you down.');
      await settle();
      final after = stampedTrust();
      expect(after['trustLevel'], 55);
      expect(after['pendingTrustRepair'], true);
      expect(after['turnsSinceTrustCheck'], 2);
      expect(after['turnsSinceTrustChange'], 11);
      expect(after['turnsSinceTrustDecayCheck'], 2);
      expect(after['turnsSinceTrustBreach'], 27);
      expect(after['longTermTrust'], 800);
      expect(after['trustCapLevel'], 0);
      final preJudge = chat.messages.last.activeMetadata?[kTrustPreJudge] as Map;
      expect(preJudge['trustLevel'], 95);
      expect(preJudge['pendingTrustRepair'], false);

      await chat.regenerateLastMessage();
      await settle();
      expect(stampedTrust(), after);
      await chat.selectSwipe(chat.messages.length - 1, 0);
      expect(stampedTrust(), after);

      model.failRepairOnce = true;
      if (group) chat.setNextCharacter(actor);
      await chat.sendMessage('Let me explain.');
      await settle();
      final repair = stampedTrust();
      expect(model.repairCalls, 1);
      expect(chat.messages.last.activeMetadata?[kTrustPreRepair], isNull);
      expect(repair, {...after, 'pendingTrustRepair': false});
      if (group) {
        final member = chat.realism.groups.members[sid]!;
        expect(member.trust, 55);
        expect(member.longTermTrust, 800);
        expect(chat.realism.groups.members[previous?.key]?.trust, otherTrust);
      } else {
        final package = await chat.exportToFpchat();
        expect(package, isNotNull);
        expect((await chat.importChatPackage(package!)).fullRestore, true);
        expect(rel.longTermTrust, 800);
        expect(rel.trustLevel, 55);
      }
    });
  }

  test('group drift writes the upcoming slot and uses that member’s repair latch', () async {
    await enterGroup();
    final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
    final ben = chat.groupCharacters.firstWhere((c) => c.name == 'Ben');
    final aid = chat.characterIdFor(ada);
    final bid = chat.characterIdFor(ben);
    final adaSlot = chat.realism.groups.memberForWrite(aid)
      ..trust = 112
      ..turnsSinceTrustChange = 10;
    final benSlot = chat.realism.groups.memberForWrite(bid)
      ..trust = 30
      ..turnsSinceTrustChange = 10
      ..trustRepairPending = true;
    model.recovery = 0;
    for (var i = 0; i < 3; i++) {
      chat.setNextCharacter(ada);
      await chat.sendMessage('The sea is calm.');
      await settle();
    }
    expect(adaSlot.trust, 111);
    expect(adaSlot.turnsSinceTrustChange, 13);
    final adaParticipantId = chat.cast.firstWhere((participant) => participant.card.name == 'Ada').id;
    final adaTrust = ChatRealismRead(chat).participantRealism(adaParticipantId)!['trust'] as Map;
    expect(adaTrust['level'], 111);
    expect(adaTrust['rung'], {'points': 1, 'target': 35});
    expect(benSlot.trust, 30);
    expect(benSlot.turnsSinceTrustChange, 10);
    chat.setNextCharacter(ben);
    await chat.sendMessage('Shall we sit down?');
    await settle();
    expect(benSlot.trust, 30);
    expect(benSlot.turnsSinceTrustChange, 10);
    expect(chat.messages.last.sender, 'Ben');
    expect(chat.realism.groups.members[bid]?.trustRepairPending, false);
  });
}
