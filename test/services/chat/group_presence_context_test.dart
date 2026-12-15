// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/group_memory.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/utils.dart';

import '../../helpers/chat_db_teardown.dart';
import '../../helpers/group_memory_harness.dart'
    show mockPathProvider, FakeVectors, FakeVectorsBytes;

const _flag = bool.fromEnvironment('GROUP_PRESENCE_CONTEXT_POC');
const _secret = 'the violet turnip code opens the observatory cellar';

class _Recorder extends LLMService {
  final requests = <GenerationParams>[];

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    requests.add(params);
    yield params.kvChat != null ? 'The porch is quiet.' : '{}';
  }

  @override
  Future<LlmToolResponse?> generateWithTools(
    GenerationParams params,
    List<Map<String, dynamic>> tools,
  ) async {
    requests.add(params);
    return const LlmToolResponse(calls: [], text: '');
  }

  @override
  bool get isReady => true;
  @override
  String get backendName => 'PresenceRecorder';
}

String _content(GenerationParams p) =>
    '${p.prompt}\n${p.systemPrompt}\n${p.chatMessages}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late StorageService storage;
  late ChatService chat;
  late _Recorder recorder;

  Future<void> settle() async {
    final wait = Stopwatch()..start();
    while (chat.isTurnBusy && wait.elapsed < const Duration(seconds: 45)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(
      chat.isTurnBusy,
      isFalse,
      reason: 'the turn must finish before inspecting requests',
    );
  }

  setUp(() async {
    mockPathProvider('presence_context_');
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'realism_default': true,
      'needs_sim_default': false,
      'rag_enabled': false,
    });
    db = AppDatabase.forTesting();
    storage = StorageService();
    recorder = _Recorder();
    chat =
        ChatService(
            KoboldService(storage),
            UserPersonaService(db),
            storage,
            WorldRepository(storage, db),
          )
          ..setDatabase(db)
          ..setCharacterRepository(CharacterRepository(db, storage))
          ..setGroupChatRepository(GroupChatRepository(storage, db))
          ..testLlmServiceOverride = recorder;
    await storage.initialized;
    await storage.memorySettings.setRagEnabled(false);
    await storage.memorySettings.setJournalEnabled(false);
    await storage.memorySettings.setCharacterEvolutionEnabled(false);
    await storage.realismSettings.setPassageOfTimeDefault(false);
    await db.insertGroup(
      GroupsCompanion.insert(id: 'presence-group', name: 'Cast'),
    );
    for (final name in ['Ada', 'Bea', 'Cy']) {
      await db.insertGroupMember(
        GroupMembersCompanion.insert(
          id: 'member-$name',
          groupId: 'presence-group',
          name: name,
          avatarFilename: Value('$name.png'),
          frontPorchExtensions: const Value(
            '{"realism_engine":{"realism_enabled":true}}',
          ),
        ),
      );
    }
    await chat.setActiveGroup(
      GroupChat(id: 'presence-group', name: 'Cast'),
      groupRepo: GroupChatRepository(storage, db),
    );
    await settle();
  });
  tearDown(() => disposeChatThenCloseDb(chat, db));

  test(
    'witness and returning member receive their appropriate history',
    () async {
      final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
      final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
      chat.setNextCharacter(ada);
      await chat.sendMessage('The blue kettle belongs on the porch.');
      await settle();
      expect(
        await chat.setGroupMemberAway(groupMemberStoreId(bea), away: true),
        isTrue,
      );
      chat.setNextCharacter(ada);
      await chat.sendMessage(_secret);
      await settle();
      final secretMessage = chat.messages.lastWhere(
        (m) => m.text.contains(_secret),
      );
      expect(secretMessage.metadata?[kMemoryPresentMeta], isNotNull);
      expect(
        secretMessage.metadata![kMemoryPresentMeta],
        contains(groupMemberStoreId(ada)),
      );
      expect(
        secretMessage.metadata![kMemoryPresentMeta],
        isNot(contains(groupMemberStoreId(bea))),
      );
      final witness = recorder.requests.lastWhere((p) => p.kvChat != null);
      expect(_content(witness), contains(_secret));
      expect(witness.kvChat, chat.currentSessionId);
      recorder.requests.clear();
      await chat.sendMessage('@Bea please come back to the porch.');
      await settle();
      expect(chat.messages.last.sender, 'Bea');
      final returning = recorder.requests.lastWhere((p) => p.kvChat != null);
      expect(returning.kvChat, witness.kvChat);
      expect(_content(returning), contains('blue kettle'));
      expect(_content(returning), contains('please come back'));
      expect(
        _content(returning),
        _flag ? isNot(contains(_secret)) : contains(_secret),
      );
      final beforeContinue = chat.messages.last.promptText;
      for (final (name, run) in [
        ('Continue', chat.continueGeneration),
        ('Regenerate', () => chat.regenerateLastMessage()),
      ]) {
        recorder.requests.clear();
        await run();
        await settle();
        final retry = recorder.requests.lastWhere((p) => p.kvChat != null);
        expect(retry.kvChat, witness.kvChat, reason: name);
        expect(chat.messages.last.sender, 'Bea', reason: name);
        final retryContent = _content(retry);
        expect(retryContent, contains('please come back'), reason: name);
        expect(
          retryContent,
          _flag ? isNot(contains(_secret)) : contains(_secret),
          reason: name,
        );
        if (name == 'Continue') {
          expect(chat.messages.last.promptText, startsWith(beforeContinue));
          expect(
            chat.messages.last.promptText.length,
            greaterThan(beforeContinue.length),
          );
        }
      }
      await chat.deleteMessage(chat.messages.length - 1);
      await settle();
      expect(chat.messages.last.isUser, isTrue);
      recorder.requests.clear();
      chat.setNextCharacter(bea);
      await chat.regenerateLastMessage();
      await settle();
      final tryAgain = recorder.requests.lastWhere((p) => p.kvChat != null);
      expect(tryAgain.kvChat, witness.kvChat, reason: 'Try Again');
      expect(chat.messages.last.sender, 'Bea', reason: 'Try Again');
      final tryAgainContent = _content(tryAgain);
      expect(
        tryAgainContent,
        contains('please come back'),
        reason: 'Try Again',
      );
      expect(
        tryAgainContent,
        _flag ? isNot(contains(_secret)) : contains(_secret),
        reason: 'Try Again',
      );
      expect(chat.messages.any((m) => m.text.contains(_secret)), isTrue);
    },
  );

  test(
    'an addressed automatic return receives only its own invitation',
    () async {
      await chat.setRealismEnabled(true);
      expect(chat.isGroupRealismActive, isTrue);
      final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
      final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
      final beaId = groupMemberStoreId(bea);
      chat.debugSetGroupWithUser(beaId, false);
      expect(chat.groupMemberPresence(beaId)?.name, 'away');
      chat.setNextCharacter(ada);
      await chat.sendMessage(_secret);
      await settle();

      recorder.requests.clear();
      await chat.sendMessage('@Bea please come back to the porch.');
      await settle();
      final returning = recorder.requests.lastWhere((p) => p.kvChat != null);
      expect(chat.messages.last.sender, 'Bea');
      expect(_content(returning), contains('please come back'));
      expect(
        _content(returning),
        _flag ? isNot(contains(_secret)) : contains(_secret),
      );
      // Realism helpers evaluate on the speaking member's turn. Their
      // requests must not carry a scene she missed, and none may inherit
      // the reply's slot key. The scene-level presence probe is exempt:
      // it reads the raw tail precisely to decide whether she has returned,
      // and its only output is that return, not a scene fact.
      bool isPresenceProbe(GenerationParams p) =>
          _content(p).contains('WITH USER —');
      final helpers = recorder.requests.where((p) => p.kvChat == null);
      expect(
        helpers.any(
          (p) =>
              _content(p).contains('realism') ||
              _content(p).contains('feeling') ||
              p.chatMessages != null,
        ),
        isTrue,
        reason: 'realism/helper traffic expected on this turn',
      );
      if (_flag) {
        for (final p in recorder.requests.where((p) => !isPresenceProbe(p))) {
          expect(
            _content(p),
            isNot(contains(_secret)),
            reason: 'helper or reply leaked the missed scene',
          );
        }
        expect(
          helpers.any(isPresenceProbe),
          isTrue,
          reason: 'presence probe still reads the scene',
        );
      } else {
        expect(
          helpers
              .where((p) => !isPresenceProbe(p))
              .any((p) => _content(p).contains(_secret)),
          isTrue,
          reason: 'flag-off control: state judges read the raw tail',
        );
      }
    },
  );

  test(
    'overflow history respects a manually returned member’s earlier absence',
    () async {
      final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
      final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
      chat.setNextCharacter(ada);
      await chat.sendMessage('The blue kettle belongs on the porch.');
      await settle();
      final beaId = groupMemberStoreId(bea);
      expect(await chat.setGroupMemberAway(beaId, away: true), isTrue);
      chat.setNextCharacter(ada);
      await chat.sendMessage(_secret);
      await settle();
      expect(await chat.setGroupMemberAway(beaId, away: false), isTrue);

      storage.backendSettings.setEngineContextSize(128);
      recorder.requests.clear();
      chat.setNextCharacter(bea);
      await chat.triggerNextCharacter();
      await settle();

      final returning = recorder.requests.lastWhere((p) => p.kvChat != null);
      expect(chat.messages.last.sender, 'Bea');
      expect(chat.promptDroppedMessages, greaterThan(0));
      expect(
        _content(returning),
        _flag ? isNot(contains(_secret)) : contains(_secret),
      );
      expect(chat.messages.any((m) => m.text.contains(_secret)), isTrue);
    },
  );

  test(
    'one-to-one still gives its only character direct input while away',
    () async {
      final solo = CharacterCard(
        name: 'Solo',
        firstMessage: 'The porch looks quiet today.',
        imagePath: 'solo-presence.png',
        frontPorchExtensions: FrontPorchExtensions(realismEnabled: true),
      );
      await CharacterRepository(db, storage).addCharacter(solo);
      await chat.setActiveCharacter(solo);
      await settle();
      await chat.sendMessage('The blue kettle belongs on the porch.');
      await settle();
      chat.relationshipService.setWithUser(false);
      recorder.requests.clear();
      await chat.sendMessage('I sent a note about the kettle.');
      await settle();
      final request = recorder.requests.lastWhere((p) => p.kvChat != null);
      expect(chat.isGroupMode, isFalse);
      expect(chat.messages.last.sender, 'Solo');
      expect(_content(request), contains('blue kettle'));
      expect(_content(request), contains('I sent a note about the kettle.'));
    },
  );
  test(
    'shared recap cannot disclose a scene missed by the returning member',
    () async {
      final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
      final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
      final cy = chat.groupCharacters.firstWhere((c) => c.name == 'Cy');
      final all = [
        for (final c in [ada, bea, cy]) groupMemberStoreId(c),
      ];
      final witnesses = [groupMemberStoreId(ada), groupMemberStoreId(cy)];
      await storage.memorySettings.setJournalEnabled(true);
      const sessionId = 'presence-recap-seed';
      await db.insertSession(
        SessionsCompanion.insert(
          id: sessionId,
          groupId: const Value('presence-group'),
          summary: const Value(_secret),
          summaryLastIndex: const Value(13),
        ),
      );
      const filler =
          'The porch boards creak while the evening settles over the street and the neighbours talk about the garden, the fence, the dog and the light through the screen door. ';
      for (var i = 0; i < 70; i++) {
        final missed = i >= 1 && i < 13;
        final user = i.isOdd;
        final text = i == 5 ? _secret : filler + 'Line $i.';
        await db.insertMessage(
          MessagesCompanion.insert(
            id: 'presence-recap-$i',
            sessionId: sessionId,
            position: i,
            sender: user ? 'You' : 'Ada',
            isUser: user,
            swipes: Value(jsonEncode([text])),
            metadata: Value(
              jsonEncode({kMemoryPresentMeta: missed ? witnesses : all}),
            ),
          ),
        );
      }
      await chat.loadSession(sessionId);
      await settle();
      expect(chat.messages, hasLength(70));
      storage.backendSettings.setEngineContextSize(256);

      recorder.requests.clear();
      chat.setNextCharacter(ada);
      await chat.triggerNextCharacter();
      await settle();
      final witness = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(witness, contains('do not continue or restate it): ' + _secret));
      expect(witness, contains(_secret));

      recorder.requests.clear();
      chat.setNextCharacter(bea);
      await chat.triggerNextCharacter();
      await settle();
      final returning = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(chat.messages.last.sender, 'Bea');
      expect(chat.messages.any((m) => m.text.contains(_secret)), isTrue);
      expect(returning, _flag ? isNot(contains(_secret)) : contains(_secret));
    },
  );

  // Phase 2 — normal memory features on: retrieval, journal, and growth must
  // each carry a positive witness control and withhold the missed scene from
  // the returning member. Attendance for seeded rows follows the stamps.
  test('memory lanes keep the missed scene from the returning member', () async {
    const sessionId = 'presence-normal-seed';
    final memory = MemoryService(FakeVectors(storage), storage, db);
    chat.setMemoryService(memory);
    addTearDown(() async {
      while (memory.isEmbedding) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      memory.dispose();
    });
    await storage.memorySettings.setRagEnabled(true);
    await storage.memorySettings.setJournalEnabled(true);
    await storage.memorySettings.setCharacterEvolutionEnabled(true);
    chat.setGroupRAGEnabled(true);

    final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
    final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
    final cy = chat.groupCharacters.firstWhere((c) => c.name == 'Cy');
    final all = [
      for (final c in [ada, bea, cy]) groupMemberStoreId(c),
    ];
    final witnesses = [groupMemberStoreId(ada), groupMemberStoreId(cy)];

    await db.insertSession(
      SessionsCompanion.insert(
        id: sessionId,
        groupId: const Value('presence-group'),
      ),
    );
    const filler =
        'The porch boards creak while the evening settles over the street and the neighbours talk about the garden, the fence, the dog and the light through the screen door. ';
    for (var i = 0; i < 70; i++) {
      final missed = i >= 1 && i < 13;
      final user = i.isOdd;
      final text = i == 5 ? _secret : filler + 'Line $i.';
      await db.insertMessage(
        MessagesCompanion.insert(
          id: 'presence-normal-$i',
          sessionId: sessionId,
          position: i,
          sender: user ? 'You' : 'Ada',
          isUser: user,
          swipes: Value(jsonEncode([text])),
          metadata: Value(
            jsonEncode({kMemoryPresentMeta: missed ? witnesses : all}),
          ),
        ),
      );
    }
    Future<void> seedWindow(String key, String text, int at) =>
        db.insertEmbedding(
          MessageEmbeddingsCompanion(
            sessionId: const Value(sessionId),
            characterId: Value(key),
            positionStart: Value(at),
            positionEnd: Value(at + 2),
            content: Value(text),
            embedding: Value(FakeVectorsBytes.bytes),
            dimensions: const Value(4),
          ),
        );
    // A pre-existing shared recall entry spanning the missed scene, one
    // stale per-member row from before masking, and honest witnessed rows.
    await seedWindow(
      'group_presence-group',
      'The violet lantern count was twelve.',
      4,
    );
    await seedWindow('member-Ada', 'Ada logged the lantern shelf.', 4);
    await seedWindow('member-Bea', 'Bea ran the lantern errand.', 2);
    await seedWindow('member-Bea', 'Bea mended the kettle together.', 15);

    await db
        .into(db.journalMemories)
        .insert(
          JournalMemoriesCompanion.insert(
            id: 'jd-b-missed',
            sessionId: sessionId,
            characterId: 'member-Bea',
            content: 'I never saw the BEADIARY-MISSED lantern count.',
            sourceMessageIds: const Value('[5]'),
            pinned: const Value(true),
          ),
        );
    await db
        .into(db.journalMemories)
        .insert(
          JournalMemoriesCompanion.insert(
            id: 'jd-b-seen',
            sessionId: sessionId,
            characterId: 'member-Bea',
            content: 'I watched the BEADIARY-WITNESSED kettle mend.',
            sourceMessageIds: const Value('[15]'),
            pinned: const Value(true),
          ),
        );
    await db
        .into(db.journalMemories)
        .insert(
          JournalMemoriesCompanion.insert(
            id: 'jd-b-uncited',
            sessionId: sessionId,
            characterId: 'member-Bea',
            content: 'A BEA-UNCITED keepsake stays available.',
            pinned: const Value(true),
          ),
        );
    await db
        .into(db.journalMemories)
        .insert(
          JournalMemoriesCompanion.insert(
            id: 'jd-a-seen',
            sessionId: sessionId,
            characterId: 'member-Ada',
            content: 'I keep the ADADIARY-WITNESSED shelf note.',
            sourceMessageIds: const Value('[0]'),
            pinned: const Value(true),
          ),
        );
    await db.insertGrowthRing(
      GrowthRingsCompanion(
        sessionId: const Value(sessionId),
        characterId: const Value('member-Bea'),
        content: const Value('Bea guards the BEAGROWTH-MISSED shelf.'),
        category: const Value('trait'),
        strength: const Value(0.8),
        sourceMessageIds: const Value('[5]'),
      ),
    );
    await db.insertGrowthRing(
      GrowthRingsCompanion(
        sessionId: const Value(sessionId),
        characterId: const Value('member-Bea'),
        content: const Value('Bea keeps the BEAGROWTH-WITNESSED ledger.'),
        category: const Value('trait'),
        strength: const Value(0.8),
        sourceMessageIds: const Value('[15]'),
      ),
    );

    await chat.loadSession(sessionId);
    await settle();
    expect(chat.messages, hasLength(70));
    storage.backendSettings.setEngineContextSize(4096);

    chat.setNextCharacter(ada);
    await chat.sendMessage('What did you say about the lantern?');
    await settle();
    final witnessBody = _content(
      recorder.requests.lastWhere((p) => p.kvChat != null),
    );
    expect(
      witnessBody,
      contains('violet lantern count'),
      reason: 'witness recall',
    );
    expect(witnessBody, contains('Ada logged the lantern shelf'));
    expect(
      witnessBody,
      contains('ADADIARY-WITNESSED'),
      reason: 'witness journal',
    );

    recorder.requests.clear();
    chat.setNextCharacter(bea);
    await chat.sendMessage('What did you say about the kettle?');
    await settle();
    final returning = _content(
      recorder.requests.lastWhere((p) => p.kvChat != null),
    );
    expect(chat.messages.last.sender, 'Bea');
    expect(
      returning,
      contains('BEADIARY-WITNESSED'),
      reason: 'witnessed journal',
    );
    expect(returning, contains('BEA-UNCITED'), reason: 'uncited card stays');
    expect(
      returning,
      contains('BEAGROWTH-WITNESSED'),
      reason: 'witnessed ring',
    );
    expect(
      returning,
      _flag
          ? allOf(
              isNot(contains('violet lantern count')),
              isNot(contains('Bea ran the lantern errand')),
              isNot(contains('BEADIARY-MISSED')),
              isNot(contains('BEAGROWTH-MISSED')),
              isNot(contains(_secret)),
            )
          : allOf(
              contains('violet lantern count'),
              contains('Bea ran the lantern errand'),
              contains('BEADIARY-MISSED'),
              contains('BEAGROWTH-MISSED'),
            ),
      reason: 'flag ${_flag ? "on" : "off"} expectations',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));

  // Live sends must persist both attendance stamps, survive a reopen, and
  // keep the missed scene filtered on the reloaded session.
  test(
    'attendance stamps survive reopen and keep filtering after hydration',
    () async {
      final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
      final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
      chat.setNextCharacter(ada);
      await chat.sendMessage('The blue kettle belongs on the porch.');
      await settle();
      expect(
        await chat.setGroupMemberAway(groupMemberStoreId(bea), away: true),
        isTrue,
      );
      chat.setNextCharacter(ada);
      await chat.sendMessage(_secret);
      await settle();
      await chat.sendMessage('@Bea please come back to the porch.');
      await settle();
      expect(chat.messages.last.sender, 'Bea');

      final savedSession = chat.currentSessionId;
      expect(savedSession, isNotNull);
      final rows = await db.select(db.messages).get();
      final secretRow = rows.firstWhere((r) => r.swipes.contains(_secret));
      final stamped =
          jsonDecode(secretRow.metadata ?? '{}') as Map<String, dynamic>;
      expect(stamped[kMemoryPresentMeta], contains(groupMemberStoreId(ada)));
      expect(
        stamped[kMemoryPresentMeta],
        isNot(contains(groupMemberStoreId(bea))),
      );
      if (_flag) {
        expect(
          stamped[kGroupAudienceMeta],
          contains(groupMemberStoreId(ada)),
          reason: 'audience stamp persists',
        );
        expect(
          stamped[kGroupAudienceMeta],
          isNot(contains(groupMemberStoreId(bea))),
        );
      }

      recorder.requests.clear();
      chat.setNextCharacter(bea);
      await chat.sendMessage('What did I miss while inside?');
      await settle();
      final afterReturn = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(
        afterReturn,
        _flag ? isNot(contains(_secret)) : contains(_secret),
        reason: 'same session, pre-reopen',
      );

      await chat.loadSession(savedSession!);
      await settle();
      expect(chat.messages.any((m) => m.text.contains(_secret)), isTrue);
      final hydrated = chat.messages.lastWhere((m) => m.text.contains(_secret));
      expect(hydrated.metadata?[kMemoryPresentMeta], isNotNull);
      if (_flag) {
        expect(hydrated.metadata?[kGroupAudienceMeta], isNotNull);
      }

      recorder.requests.clear();
      chat.setNextCharacter(bea);
      await chat.sendMessage('Tell me about the kettle again.');
      await settle();
      final reopened = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(chat.messages.last.sender, 'Bea');
      expect(reopened, contains('kettle'), reason: 'witnessed facts stay');
      expect(
        reopened,
        _flag ? isNot(contains(_secret)) : contains(_secret),
        reason: 'visibility survives reopen',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
