// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:front_porch_ai/services/chat/doors/turn/pov_recall.dart';
import 'package:front_porch_ai/services/chat/doors/turn/speaker_history.dart';
import 'package:front_porch_ai/services/chat/doors/turn/pov_controls.dart';


import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/fpchat_codec.dart';
import 'package:front_porch_ai/services/chat/group_memory.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/utils.dart';

import '../../helpers/chat_db_teardown.dart';
import '../../helpers/group_memory_harness.dart'
    show mockPathProvider, FakeVectors, FakeVectorsBytes;

const _secret = 'the violet turnip code opens the observatory cellar';


class _CapacityKobold extends KoboldService {
  _CapacityKobold(super.storage);
  int? slots;
  final forgotten = <String>[];

  @override
  void forgetChat(String chat) {
    forgotten.add(chat);
    super.forgetChat(chat);
  }

  @override
  int? get povCacheCapacity => slots ?? super.povCacheCapacity;
}

class _Recorder extends LLMService {
  final requests = <GenerationParams>[];
  String reply = 'The porch is quiet.';

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    requests.add(params);
    yield params.kvChat != null ? reply : '{}';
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

class _MaintenanceRecorder extends _Recorder {
  final journalOwners = <String>[];
  final growthOwners = <String>[];

  static final _journalOwnerRe = RegExp(
    r'^You are ([^.]+)\. You privately keep a journal',
  );
  static final _growthOwnerRe = RegExp(
    r'^You track how ([^—\n]+?) — a roleplay character',
  );
  static final _windowLineRe = RegExp(r'^#(\d+) ([^:]+): (.*)$', multiLine: true);

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    requests.add(params);
    if (params.kvChat != null) {
      yield reply;
      return;
    }
    final prompt = params.prompt;
    final jMatch = _journalOwnerRe.firstMatch(prompt);
    if (jMatch != null) {
      final owner = jMatch.group(1)!.trim();
      journalOwners.add(owner);
      final lines = _windowLineRe.allMatches(prompt).toList();
      final last = lines.isEmpty ? null : lines.last;
      final idx = last?.group(1) ?? '0';
      final snippet = (last?.group(3) ?? 'quiet').trim();
      yield '<recap>Recap through #$idx.</recap>\n'
          '<memory action="add" category="moment" msgs="$idx">'
          'J-$owner-#$idx: $snippet</memory>';
      return;
    }
    final gMatch = _growthOwnerRe.firstMatch(prompt);
    if (gMatch != null) {
      final owner = gMatch.group(1)!.trim();
      growthOwners.add(owner);
      final lines = _windowLineRe.allMatches(prompt).toList();
      final last = lines.isEmpty ? null : lines.last;
      final idx = last?.group(1) ?? '0';
      final snippet = (last?.group(3) ?? 'quiet').trim();
      yield '<ring action="add" category="trait" src="$idx">'
          'G-$owner-#$idx: $snippet</ring>';
      return;
    }
    yield '{}';
  }
}

String _content(GenerationParams p) =>
    '${p.prompt}\n${p.systemPrompt}\n${p.chatMessages}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late StorageService storage;
  late ChatService chat;
  late _Recorder recorder;
  late _CapacityKobold kobold;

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
    kobold = _CapacityKobold(storage);
    chat =
        ChatService(
            kobold,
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
    await storage.memorySettings.setGroupPresenceContextEnabled(true);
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
          frontPorchExtensions: Value(
            name == 'Bea'
                ? jsonEncode(
                    FrontPorchExtensions(
                      realismEnabled: true,
                      occupation: 'clerk',
                      hours: '3-4',
                    ).toJson(),
                  )
                : '{"realism_engine":{"realism_enabled":true}}',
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

  for (final pockets in [false, true]) {
    test(
      'cast, presence and posture see only the returning speaker’s exchange (Pockets $pockets)',
      () async {
        final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
        final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
        final id = groupMemberStoreId(bea);
        await chat.setRealismEnabled(true);
        await chat.setMemberRealismEnabled(id, true);
        await storage.realismSettings.setPocketsEnabled(pockets);
        if (pockets) await chat.setMemberPocketsEnabled(id, true);
        await chat.setGroupMemberAway(id, away: true);
        recorder.reply = 'Keep the observatory key hidden.';
        chat.setNextCharacter(ada);
        await chat.sendMessage(_secret);
        await settle();
        expect(await chat.setGroupMemberAway(id, away: false), isTrue);
        recorder.requests.clear();
        recorder.reply = 'I sit on the blue bench.';
        chat.setNextCharacter(bea);
        await chat.sendMessage('Welcome back to the garden.');
        await settle();
        final prompts = recorder.requests.map(_content).toList();
        expect(prompts, everyElement(isNot(contains('observatory'))));
        final cast = prompts.firstWhere(
          (s) => s.contains('Judge how this reply shows'),
        );
        expect(cast, contains('Welcome back to the garden'));
        final glance = prompts.firstWhere((s) => s.contains('WITH USER —'));
        expect(glance, contains('Welcome back to the garden'));
        final posture = prompts.lastWhere(
          (s) => s.contains(
            pockets ? 'inventory_ops' : 'current physical position and stance',
          ),
        );
        expect(posture, contains('blue bench'));
        expect(chat.realism.turnTranscript, isNull);
      },
    );
  }


  test('Away rest follows presence and clock without a separate opt-in', () async {
    await storage.realismSettings.setNeedsSimDefault(true);
    await storage.realismSettings.setPassageOfTimeDefault(true);
    await chat.setRealismEnabled(true);
    await chat.setNeedsSimEnabled(true);
    final ids = {for (final card in chat.groupCharacters) card.name: chat.characterIdFor(card)};
    final cy = ids['Cy']!;
    await chat.setMemberNeedsEnabled(cy, true);
    chat.debugSeedGroupSpeakerState(cy, needs: {'energy': 30, 'hunger': 90, 'bladder': 90, 'hygiene': 90});
    expect(await chat.setGroupMemberAway(cy, away: true), isTrue);
    final start = chat.timeService.clock;
    await chat.timeService.evaluateTimeProgressAndPostureIfNeeded(
      charName: 'Ada',
      recent: 'User: Take a break.\nAda: Sure.',
      shortTermTierName: 'Warm',
      onChunk: null,
      fireLLMEval: (prompt, {onChunk}) async => '{"minutes_elapsed":20,"new_day":false}',
      stripThinkBlocks: (s) => s,
      extractJsonBool: (text, key) => jsonDecode(text)[key] as bool?,
      setSpatialStance: (_) {},
      getCurrentSpatialStance: () => '',
      getCharacterEmotion: () => '',
      getEmotionIntensity: () => '',
      timeOnly: true,
    );
    chat.debugPinTurnSpeakerForRealism(ids['Ada']);
    try {
      chat.realism.needsPass.wearBeatOn(ChatMessage(text: 'Sure.', sender: 'Ada', isUser: false));
    } finally {
      chat.debugPinTurnSpeakerForRealism(null);
    }
    expect(chat.timeService.clock.difference(start).inMinutes, 20);
    expect(chat.realism.groups.members[cy]!.awayCare.elapsed, 20);
    expect(chat.debugGroupNeeds(cy)['energy'], 40);
    expect(await chat.setGroupMemberAway(cy, away: false), isTrue);
    expect(chat.realism.groups.members[cy]!.awayCare.kind, isNull);
    expect(chat.realism.groups.members[cy]!.awayCare.prompt, contains('Rest ended early'));
    for (final name in ['Ada', 'Cy']) {
      recorder.requests.clear();
      chat.setNextCharacter(chat.groupCharacters.firstWhere((c) => c.name == name));
      await chat.sendMessage('How was your break?');
      await settle();
      final request = recorder.requests.lastWhere((p) => p.kvChat != null);
      expect(chat.messages.last.sender, name);
      expect(_content(request).contains('Rest ended early after 20 minutes'), name == 'Cy');
    }
  });

  for (final stamped in [false, true]) {
    test('shared slot keeps common history before private events, stamped=$stamped', () async {
      kobold.slots = 1;
      final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
      final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
      const session = 'prefix-test';
      await db.insertSession(
        SessionsCompanion.insert(id: session, groupId: const Value('presence-group')),
      );
      final everyone = chat.groupCharacters.map(chat.characterIdFor).toList();
      final common = stamped ? {kGroupAudienceMeta: everyone} : <String, dynamic>{};
      final rows = [
        ('The blue kettle. ' * 40 + 'END_COMMON', common),
        (
          _secret,
          {
            kGroupAudienceMeta: [chat.characterIdFor(ada)],
          },
        ),
        ('Inherited secret', <String, dynamic>{}),
        ('Everyone returned', {kGroupAudienceMeta: everyone}),
      ];
      for (var i = 0; i < rows.length; i++) {
        await db.insertMessage(
          MessagesCompanion.insert(
            id: 'row-$i',
            sessionId: session,
            position: i,
            sender: 'You',
            isUser: true,
            swipes: Value(jsonEncode([rows[i].$1])),
            metadata: Value(jsonEncode(rows[i].$2)),
          ),
        );
      }
      await chat.loadSession(session);
      await settle();
      final prompts = <String>[];
      for (final speaker in [ada, bea]) {
        chat.setNextCharacter(speaker);
        await chat.sendMessage('Describe the porch.');
        await settle();
        final request = recorder.requests.lastWhere((p) => p.kvChat != null);
        final prompt = '${request.systemPrompt}\n${request.prompt}';
        expect(prompt, contains('END_COMMON'));
        expect(prompt.contains(_secret), speaker == ada);
        expect(prompt.contains('Inherited secret'), speaker == ada);
        prompts.add(prompt);
      }
      final first = prompts.first;
      final end = first.indexOf('END_COMMON') + 'END_COMMON'.length;
      expect(first.indexOf('[Personal observations'), greaterThan(end));
      expect(prompts.last, startsWith(first.substring(0, end)));
    });
  }

  test('restoring removed sources preserves attendance, other exclusions and chat slots', () async {
    final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
    final id = chat.characterIdFor(ada);
    final session = chat.currentSessionId!;
    chat.debugSeedTranscriptForFpchat([
      for (final audience in [[id], <String>[]])
        ChatMessage(sender: 'You', isUser: true, text: 'An old note.', metadata: {
          kGroupAudienceMeta: audience,
          'povHidden': {id: ['gone'], 'Bea': ['another']},
        }),
    ]);
    expect(chat.orphanedSources(id, const []).keys, [0, 1]);
    expect(await chat.restoreOrphanedSources('wrong session', id), isFalse);
    expect(await chat.restoreOrphanedSources(session, id), isTrue);
    expect(chat.castDoor.memory.speakerVisibility(ada), [true, false]);
    expect(chat.messages.last.activeMetadata?['povHidden'], {'Bea': ['another']});
    await chat.invalidatePovRecap(session, id);
    expect(kobold.forgotten, isNot(contains(session)));
  });

  test('cached reminders lose missed sources and retired cards before generation', () async {
    final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
    final owner = chat.characterIdFor(ada);
    final session = chat.currentSessionId!;
    final debt = chat.realism.promiseDebt;
    for (final pos in [0, 1]) {
      await chat.journalStore.addCard(
        sessionId: session, characterId: owner, content: 'Commitment $pos',
        category: 'moment', kind: 'promise', maxCards: 20, sourcePositions: [pos],
      );
    }
    final open = await debt.listOpen(session, owner);
    expect(open, hasLength(2));
    final view = SpeakerHistory(
      sessionId: session, speakerId: owner,
      messages: [for (final i in [0, 1]) ChatMessage(sender: 'You', isUser: true, text: 'Note $i')],
      visible: [false, true],
    );
    debt.promptView = view;
    expect(debt.cachedOpen(session, owner)!.single.text, 'Commitment 1');
    await db.deleteJournalCard(open.singleWhere((p) => p.text == 'Commitment 1').cardId);
    debt.refreshPromptLedger(view, await chat.journalStore.cardsFor(session, owner));
    expect(debt.cachedOpen(session, owner), isEmpty);
    debt.promptView = null;
    expect(debt.cachedOpen(session, owner)!.single.text, 'Commitment 0');
  });

  test('a missing original speaker cannot be replaced by the next group member', () async {
    final missing = ChatMessage(sender: 'Departed', characterId: 'departed', isUser: false, text: _secret);
    chat.debugSeedTranscriptForFpchat([
      ChatMessage(sender: 'You', isUser: true, text: 'Which boat?'),
      missing,
    ]);
    recorder.requests.clear();
    await chat.regenerateLastMessage(critique: 'Be precise.');
    await settle();
    expect(chat.messages.last, same(missing));
    expect(missing.swipes, hasLength(1));
    expect(recorder.requests.where((p) => p.kvChat != null), isEmpty);
  });

  test('last-message macros read the speaker transcript even when the view is empty', () {
    final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
    final seen = ChatMessage(sender: 'You', isUser: true, text: 'The bell rang.');
    chat.debugSeedTranscriptForFpchat([
      seen,
      ChatMessage(sender: 'Bea', isUser: false, text: _secret),
      ChatMessage(sender: 'You', isUser: true, text: _secret),
    ]);
    chat.realism.turnTranscript = [seen];
    final macros = chat.promptAssembler.macroContext(ada);
    expect(macros.lastMessage, seen.text);
    expect(macros.lastUserMessage, seen.text);
    expect(macros.lastCharMessage, isNull);
    chat.realism.turnTranscript = [];
    expect(chat.promptAssembler.macroContext(ada).lastMessage, isNull);
    chat.realism.turnTranscript = null;
    expect(chat.promptAssembler.macroContext(ada).lastMessage, _secret);
  });

  test('hidden speaker tip cannot seed Continue or regenerate with feedback', () async {
    final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
    chat.setNextCharacter(ada);
    await chat.sendMessage('Which boat is ready?');
    await settle();
    final tip = chat.messages.last;
    final before = List.of(tip.swipes);
    tip.activeMetadata = {...?tip.activeMetadata, 'povHidden': {chat.characterIdFor(ada): ['held']}};
    recorder.requests.clear();
    await chat.continueGeneration();
    await settle();
    await chat.regenerateLastMessage(critique: 'Explain your reasoning.');
    await settle();
    expect(recorder.requests.where((p) => p.kvChat != null), isEmpty);
    expect(chat.messages.last, same(tip));
    expect(tip.swipes, before);
    expect(tip.swipeIndex, 0);
  });

  test('receipt follows its stamped variant through regeneration merge', () {
    final row = ChatMessage(sender: 'Ada', text: 'Open the gate.', isUser: false);
    row.activeMetadata = {'povEvent': 'new'};
    final view = SpeakerHistory(speakerId: 'Ada', messages: [row], visible: [true]);
    final proof = jsonEncode({'povSources': view.sources([0])});
    row.swipes.insert(0, row.text);
    row.swipeMetadata.insert(0, {'povEvent': 'old'});
    row.swipeIndex = 1;
    expect(view.citationsVisible('[0]', proof), isTrue);
    row.swipeIndex = 0;
    expect(view.citationsVisible('[0]', proof), isFalse);
  });

  test('shared history spends a bounded allowance on sparse passage markers', () async {
    final history = chat.promptAssembler.history;
    final rows = [
      for (var i = 0; i < 128; i++)
        ChatMessage(
          sender: 'You',
          isUser: true,
          text: switch (i) {
            0 => 'The buoy is at Brook Light.',
            18 => 'The telescope badge is Topaz.',
            19 => 'Only Bea knows the seal.',
            _ => 'The crew checks the cargo again.',
          },
        ),
    ];
    final view = SpeakerHistory(
      speakerId: 'member-Ada',
      messages: rows,
      visible: [for (var i = 0; i < rows.length; i++) i != 19],
      common: [for (var i = 0; i < rows.length; i++) i != 18 && i != 19],
      splitShared: true,
    );
    // Allow a small fixed overhead beyond the unstamped, authorized text.
    var budget = 96;
    for (final row in view.visibleMessages) {
      budget += await history.countTokens(history.formatHistoryLine(row));
    }
    final result = await history.buildChatHistoryWithBudget(
      budget,
      transcript: rows,
      speakerHistory: view,
    );
    expect(result.tokenCount, lessThanOrEqualTo(budget));
    expect(result.droppedCount, 0);
    expect(result.history, contains('Brook Light'));
    expect(result.history, contains('Topaz'));
    expect(result.history, isNot(contains('Only Bea')));
  });

  test('single slot keeps recent shared and personal turns in order without numbering each row', () async {
    kobold.slots = 1;
    final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
    final all = chat.groupCharacters.map(chat.characterIdFor).toList();
    ChatMessage row(String text, [String? only]) => ChatMessage(
      sender: 'You', isUser: true, text: text,
      metadata: {kGroupAudienceMeta: only == null ? all : [only]},
    );
    chat.debugSeedTranscriptForFpchat([
      row('Red badge', chat.characterIdFor(ada)),
      for (var i = 0; i < 38; i++) row('Unloading bay $i.'),
      row('Open the crate.'),
      row('The label is Jade.', chat.characterIdFor(ada)),
      row('Seal the crate.'),
    ]);
    chat.setNextCharacter(ada);
    await chat.sendMessage('What was in the crate?');
    await settle();
    final body = recorder.requests.lastWhere((p) => p.kvChat != null).prompt;
    expect(body, contains('Unloading bay 0.'));
    expect(body, contains('Red badge'));
    expect(body, contains('The label is Jade.'));
    expect(body.indexOf('Open the crate.'), greaterThan(body.indexOf('Red badge')));
    expect(body.indexOf('The label is Jade.'), greaterThan(body.indexOf('Open the crate.')));
    expect(body.indexOf('Seal the crate.'), greaterThan(body.indexOf('The label is Jade.')));
    expect(RegExp(r'\[(?:Event |#)\d+\]').allMatches(body).length, lessThan(6));
  });

  test('promise pass filters the owner exchange including a newly delivered promise', () async {
    await storage.memorySettings.setJournalEnabled(true);
    await storage.realismSettings.setPromiseLedgerEnabled(true);
    final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
    chat.debugSeedTranscriptForFpchat([
      ChatMessage(sender: 'You', isUser: true, text: 'I promise to keep $_secret.',
        metadata: {kGroupAudienceMeta: ['member-Bea']}),
      ChatMessage(sender: 'You', isUser: true, text: 'We all returned.',
        metadata: {kGroupAudienceMeta: chat.groupCharacters.map(chat.characterIdFor).toList()}),
    ]);
    for (final status in ['open', 'kept']) {
      await db.into(db.journalMemories).insert(JournalMemoriesCompanion.insert(
        id: 'hidden-$status',
        sessionId: chat.currentSessionId!,
        characterId: chat.characterIdFor(ada),
        content: 'Hidden pledge $status',
        sourceMessageIds: const Value('[0]'),
        metadata: Value(jsonEncode({'kind': 'promise', 'status': status})),
      ));
    }
    chat.setNextCharacter(ada);
    await chat.sendMessage('I promise to repair the telescope.');
    await settle();
    final prompts = recorder.requests.where((p) => p.prompt.contains('You track PROMISES'));
    final limit = DateTime.now().add(const Duration(seconds: 15));
    while (prompts.isEmpty && DateTime.now().isBefore(limit)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(prompts, isNotEmpty);
    final text = prompts.last.prompt;
    expect(text, contains('repair the telescope'));
    expect(text, contains('We all returned.'));
    expect(text, isNot(contains('Hidden pledge')));
    expect(text, isNot(contains(_secret)));
  });

  test('cross-session recall reads only the witnessed active variant', () async {
    await db.insertSession(SessionsCompanion.insert(
      id:'earlier', groupId:const Value('presence-group')));
    await db.insertMessage(MessagesCompanion.insert(
      id:'variant', sessionId:'earlier', position:0, sender:'User',isUser:true,
      swipes:Value(jsonEncode([_secret,'A brass key'])), swipeIndex:const Value(1),
      swipeMetadata:Value(jsonEncode([
        {kGroupAudienceMeta:['member-Bea']},
        {kGroupAudienceMeta:['member-Ada']},
      ]))));
    const hit=RetrievedMemory(content:_secret, sessionId:'earlier',
      positionStart:0,positionEnd:0,score:1);
    Future<RetrievedMemory?> read(String who) => projectRecall(hit,
      SpeakerHistory(speakerId:who, sessionId:'now', messages:[],visible:[]),
      0, 'presence-group',db,who);
    final ada=await read('member-Ada');
    expect(ada?.content,contains('A brass key'));
    expect(ada?.content,isNot(contains(_secret)));
    expect(await read('member-Bea'),isNull);
  });

  test('review can decline one private recap independently of other witnesses', () async {
    chat
      ..setLLMProvider(LLMProvider(KoboldService(storage), OpenRouterService(), storage, BackendManager(storage)))
      ..testLlmServiceOverride = _MaintenanceRecorder();
    await storage.memorySettings.setJournalEnabled(true);
    await storage.memorySettings.setJournalReviewFirst(true);
    await storage.realismSettings.setPreferTextEvals(true);
    chat.setNextCharacter(chat.groupCharacters.firstWhere((c) => c.name == 'Ada'));
    await chat.sendMessage('The three witnesses observe the rain.');
    await settle();
    await chat.forceSummaryUpdate();
    final batch = chat.journalReview.pending!;
    final cy = batch.owners.singleWhere((o) => o.ownerName == 'Cy');
    final ada = batch.owners.singleWhere((o) => o.ownerName == 'Ada');
    expect(cy.pass?.recap, isNotEmpty);
    cy.recapAccepted = false;
    await chat.journalReview.apply();
    expect(cy.pass!.view.recap, isEmpty);
    expect(ada.pass!.view.recap, isNotEmpty);
    expect(cy.pass!.view.checkpoint('journal'), isNotNull);
    await chat.invalidatePovRecap(batch.sessionId, ada.ownerId);
    expect(ada.pass!.view.recap, isEmpty);
    expect(cy.pass!.view.checkpoint('journal'), isNotNull);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('a silent witness gets both passes and can hide a source across reload', () async {
    final passRecorder = _MaintenanceRecorder();
    chat
      ..setLLMProvider(LLMProvider(KoboldService(storage), OpenRouterService(), storage, BackendManager(storage)))
      ..testLlmServiceOverride = passRecorder;
    await storage.memorySettings.setJournalEnabled(true);
    await storage.memorySettings.setCharacterEvolutionEnabled(true);
    await storage.realismSettings.setPreferTextEvals(true);
    final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
    final cy = chat.groupCharacters.firstWhere((c) => c.name == 'Cy');
    chat.setNextCharacter(ada);
    await chat.sendMessage('The witness observes a copper bell.');
    await settle();
    await chat.forceSummaryUpdate();
    await chat.forceGrowthPass();
    expect(passRecorder.journalOwners, contains('Cy'));
    expect(passRecorder.growthOwners, contains('Cy'));
    final id = groupMemberStoreId(cy);
    final session = chat.currentSessionId!;
    final card = (await db.getJournalCards(session, id)).first;
    expect(card.metadata, contains('povSources'));
    final pos = (jsonDecode(card.sourceMessageIds!) as List).first as int;
    expect(await chat.setPovHidden(card, true), isTrue);
    expect(chat.castDoor.memory.speakerVisibility(cy)[pos], isFalse);
    expect(chat.castDoor.memory.speakerVisibility(ada)[pos], isTrue);
    await chat.loadSession(session);
    await settle();
    expect(chat.povHidden(card), isTrue);
    expect(await chat.setPovHidden(card, false), isTrue);
    expect(chat.castDoor.memory.speakerVisibility(cy)[pos], isTrue);
  }, timeout: const Timeout(Duration(minutes: 3)));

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
      expect(_content(returning), isNot(contains(_secret)));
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
        expect(retryContent, isNot(contains(_secret)), reason: name);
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
      expect(tryAgainContent, isNot(contains(_secret)), reason: 'Try Again');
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
      expect(_content(returning), isNot(contains(_secret)));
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
      expect(_content(returning), isNot(contains(_secret)));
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
    'preference off uses the standard path and toggling applies next turn',
    () async {
      final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
      final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
      await storage.memorySettings.setGroupPresenceContextEnabled(false);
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
      final offSecret = chat.messages.lastWhere(
        (m) => m.text.contains(_secret),
      );
      expect(
        offSecret.activeMetadata?[kGroupAudienceMeta],
        isNull,
        reason: 'off keeps the existing stamp shape',
      );

      recorder.requests.clear();
      await chat.sendMessage('@Bea please come back to the porch.');
      await settle();
      final offReturn = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(chat.messages.last.sender, 'Bea');
      expect(
        offReturn,
        contains(_secret),
        reason: 'off restores the standard prompt path on the next turn',
      );

      await storage.memorySettings.setGroupPresenceContextEnabled(true);
      expect(
        await chat.setGroupMemberAway(groupMemberStoreId(bea), away: true),
        isTrue,
      );
      chat.setNextCharacter(ada);
      const secondSecret = 'the amber key fits the side gate';
      await chat.sendMessage(secondSecret);
      await settle();
      final onSecret = chat.messages.lastWhere(
        (m) => m.text.contains(secondSecret),
      );
      expect(
        onSecret.activeMetadata?[kGroupAudienceMeta],
        isNot(contains(groupMemberStoreId(bea))),
        reason: 'on stamps audience ids',
      );

      recorder.requests.clear();
      await chat.sendMessage('@Bea come look at the side gate.');
      await settle();
      final onReturn = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(chat.messages.last.sender, 'Bea');
      expect(onReturn, contains('side gate'));
      expect(
        onReturn,
        isNot(contains(secondSecret)),
        reason: 'on filters from the next turn',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test('at-work member misses the scene and returns filtered', () async {
    final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
    final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
    await chat.timeService.setClockDirect(DateTime.utc(2026, 1, 1, 3, 30));
    expect(
      chat.groupMemberPresence(groupMemberStoreId(bea))?.name,
      'atWork',
      reason: 'Bea is on her 3-4 shift',
    );
    chat.setNextCharacter(ada);
    await chat.sendMessage(_secret);
    await settle();
    final missed = chat.messages.lastWhere((m) => m.text.contains(_secret));
    expect(
      missed.activeMetadata?[kMemoryPresentMeta],
      isNot(contains(groupMemberStoreId(bea))),
    );
    expect(
      missed.activeMetadata?[kGroupAudienceMeta],
      isNot(contains(groupMemberStoreId(bea))),
    );

    await chat.timeService.setClockDirect(DateTime.utc(2026, 1, 1, 12, 0));
    expect(chat.groupMemberPresence(groupMemberStoreId(bea))?.name, 'withYou');
    recorder.requests.clear();
    chat.setNextCharacter(bea);
    await chat.sendMessage('What did I miss while I was at work?');
    await settle();
    final returning = _content(
      recorder.requests.lastWhere((p) => p.kvChat != null),
    );
    expect(chat.messages.last.sender, 'Bea');
    expect(returning, contains('while I was at work'));
    expect(
      returning,
      isNot(contains(_secret)),
      reason: 'at-work absence filters like Away',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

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
      expect(returning, isNot(contains(_secret)));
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
      allOf(
        isNot(contains('violet lantern count')),
        isNot(contains('Bea ran the lantern errand')),
        isNot(contains('BEADIARY-MISSED')),
        isNot(contains('BEAGROWTH-MISSED')),
        isNot(contains(_secret)),
      ),
      reason: 'presence preference on expectations',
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
      expect(
        stamped[kGroupAudienceMeta],
        contains(groupMemberStoreId(ada)),
        reason: 'audience stamp persists',
      );
      expect(
        stamped[kGroupAudienceMeta],
        isNot(contains(groupMemberStoreId(bea))),
      );

      recorder.requests.clear();
      chat.setNextCharacter(bea);
      await chat.sendMessage('What did I miss while inside?');
      await settle();
      final afterReturn = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(
        afterReturn,
        isNot(contains(_secret)),
        reason: 'same session, pre-reopen',
      );

      await chat.loadSession(savedSession!);
      await settle();
      expect(chat.messages.any((m) => m.text.contains(_secret)), isTrue);
      final hydrated = chat.messages.lastWhere((m) => m.text.contains(_secret));
      expect(hydrated.metadata?[kMemoryPresentMeta], isNotNull);
      expect(hydrated.metadata?[kGroupAudienceMeta], isNotNull);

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
        isNot(contains(_secret)),
        reason: 'visibility survives reopen',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'swipe variants keep attendance and only the active variant reaches requests',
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
      recorder.reply = 'The porch is quiet.';
      await chat.sendMessage('@Bea please come back to the porch.');
      await settle();
      expect(chat.messages.last.sender, 'Bea');

      recorder.reply = 'VARIANT ONE is on the porch.';
      chat.setNextCharacter(ada);
      await chat.sendMessage('Tell me about the kettle.');
      await settle();
      final replyIndex = chat.messages.length - 1;
      final firstReply = chat.messages[replyIndex];
      expect(firstReply.text, contains('VARIANT ONE'));
      expect(
        firstReply.activeMetadata?[kGroupAudienceMeta],
        contains(groupMemberStoreId(ada)),
      );
      expect(
        firstReply.activeMetadata?[kGroupAudienceMeta],
        contains(groupMemberStoreId(bea)),
        reason: 'witnessed reply records the present member',
      );

      recorder.reply = 'VARIANT TWO is on the porch.';
      recorder.requests.clear();
      await chat.regenerateLastMessage();
      await settle();
      final swiped = chat.messages[replyIndex];
      expect(swiped.swipes, hasLength(2));
      expect(swiped.swipes[1], contains('VARIANT TWO'));
      expect(
        swiped.swipeMetadata[0]?[kGroupAudienceMeta],
        contains(groupMemberStoreId(ada)),
      );
      expect(
        swiped.swipeMetadata[1]?[kGroupAudienceMeta],
        contains(groupMemberStoreId(ada)),
      );
      expect(
        swiped.swipeMetadata[1]?[kGroupAudienceMeta],
        contains(groupMemberStoreId(bea)),
      );

      await chat.selectSwipe(replyIndex, 0);
      expect(swiped.swipeIndex, 0);
      recorder.requests.clear();
      chat.setNextCharacter(bea);
      await chat.sendMessage('Say that again.');
      await settle();
      final onVariantOne = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(chat.messages.last.sender, 'Bea');
      expect(onVariantOne, contains('VARIANT ONE'));
      expect(onVariantOne, isNot(contains('VARIANT TWO')));
      expect(onVariantOne, isNot(contains(_secret)));

      await chat.selectSwipe(replyIndex, 1);
      recorder.requests.clear();
      chat.setNextCharacter(bea);
      await chat.sendMessage('Say that again.');
      await settle();
      final onVariantTwo = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(onVariantTwo, contains('VARIANT TWO'));
      expect(onVariantTwo, isNot(contains('VARIANT ONE')));
      expect(onVariantTwo, isNot(contains(_secret)));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'one-to-one Continue and regenerate keep direct input while away',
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
      expect(_content(request), contains('blue kettle'));
      expect(_content(request), contains('I sent a note about the kettle.'));

      final beforeContinue = chat.messages.last.promptText;
      recorder.requests.clear();
      await chat.continueGeneration();
      await settle();
      final continued = recorder.requests.lastWhere((p) => p.kvChat != null);
      expect(chat.messages.last.sender, 'Solo');
      expect(_content(continued), contains('I sent a note about the kettle.'));
      expect(chat.messages.last.promptText, startsWith(beforeContinue));
      expect(
        chat.messages.last.promptText.length,
        greaterThan(beforeContinue.length),
      );

      recorder.requests.clear();
      await chat.regenerateLastMessage();
      await settle();
      final regenerated = recorder.requests.lastWhere((p) => p.kvChat != null);
      expect(chat.messages.last.sender, 'Solo');
      expect(
        _content(regenerated),
        contains('I sent a note about the kettle.'),
      );
      expect(chat.messages.last.swipes.length, greaterThanOrEqualTo(2));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'tail edit invalidates citations from the edited position only',
    () async {
      const sessionId = 'presence-edit-seed';
      final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
      final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
      final cy = chat.groupCharacters.firstWhere((c) => c.name == 'Cy');
      final all = [
        for (final c in [ada, bea, cy]) groupMemberStoreId(c),
      ];
      final witnesses = [groupMemberStoreId(ada), groupMemberStoreId(cy)];
      await storage.memorySettings.setJournalEnabled(true);
      await storage.memorySettings.setCharacterEvolutionEnabled(true);
      await db.insertSession(
        SessionsCompanion.insert(
          id: sessionId,
          groupId: const Value('presence-group'),
        ),
      );
      final rows = [
        ('The blue kettle belongs on the porch.', true, all),
        ('The violet turnip code opens the cellar.', false, witnesses),
        ('Ada, did you lock up?', true, witnesses),
        ('The porch is quiet tonight.', false, witnesses),
      ];
      for (var i = 0; i < rows.length; i++) {
        await db.insertMessage(
          MessagesCompanion.insert(
            id: 'presence-edit-$i',
            sessionId: sessionId,
            position: i,
            sender: rows[i].$2 ? 'You' : 'Ada',
            isUser: rows[i].$2,
            swipes: Value(jsonEncode([rows[i].$1])),
            metadata: Value(jsonEncode({kMemoryPresentMeta: rows[i].$3})),
          ),
        );
      }
      await db
          .into(db.journalMemories)
          .insert(
            JournalMemoriesCompanion.insert(
              id: 'j-ada-tail',
              sessionId: sessionId,
              characterId: 'member-Ada',
              content: 'ADAT-TAIL card about the quiet porch.',
              sourceMessageIds: const Value('[3]'),
              pinned: const Value(true),
            ),
          );
      await db
          .into(db.journalMemories)
          .insert(
            JournalMemoriesCompanion.insert(
              id: 'j-ada-seen',
              sessionId: sessionId,
              characterId: 'member-Ada',
              content: 'ADAT-SEEN card about the kettle.',
              sourceMessageIds: const Value('[0]'),
              pinned: const Value(true),
            ),
          );
      await db
          .into(db.journalMemories)
          .insert(
            JournalMemoriesCompanion.insert(
              id: 'j-bea-tail',
              sessionId: sessionId,
              characterId: 'member-Bea',
              content: 'BEAT-TAIL card about the quiet porch.',
              sourceMessageIds: const Value('[3]'),
              pinned: const Value(true),
            ),
          );
      await db.insertGrowthRing(
        GrowthRingsCompanion(
          sessionId: const Value(sessionId),
          characterId: const Value('member-Ada'),
          content: const Value('ADAG-TAIL ring about the quiet porch.'),
          category: const Value('trait'),
          strength: const Value(0.8),
          sourceMessageIds: const Value('[3]'),
        ),
      );
      await db.insertGrowthRing(
        GrowthRingsCompanion(
          sessionId: const Value(sessionId),
          characterId: const Value('member-Ada'),
          content: const Value('ADAG-SEEN ring about the kettle.'),
          category: const Value('trait'),
          strength: const Value(0.8),
          sourceMessageIds: const Value('[0]'),
        ),
      );

      await chat.loadSession(sessionId);
      await settle();
      storage.backendSettings.setEngineContextSize(4096);
      chat.setNextCharacter(ada);
      await chat.triggerNextCharacter();
      await settle();
      final beforeEdit = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(beforeEdit, contains('ADAT-TAIL'));
      expect(beforeEdit, contains('ADAT-SEEN'));
      expect(beforeEdit, contains('quiet tonight'));

      chat.editMessage(3, 'The porch is loud tonight.');
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      List<JournalMemoryData> cards = const [];
      List<GrowthRingData> cachedRings = const [];
      while (DateTime.now().isBefore(deadline)) {
        cards = await db.getJournalCardsForSession(sessionId);
        cachedRings = chat.growthRingsForOwner('member-Ada');
        final cardGone = !cards.any((c) => c.id == 'j-ada-tail');
        final ringGone = !cachedRings.any(
          (r) => r.content.contains('ADAG-TAIL'),
        );
        if (cardGone && ringGone) break;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(
        cards.any((c) => c.id == 'j-ada-tail'),
        isFalse,
        reason: 'card citing the edited tail is invalidated',
      );
      expect(
        cards.any((c) => c.id == 'j-bea-tail'),
        isFalse,
        reason: 'every owner card citing the edited tail is invalidated',
      );
      expect(
        cards.any((c) => c.id == 'j-ada-seen'),
        isTrue,
        reason: 'card citing an earlier position survives',
      );
      final rings = await db.select(db.growthRings).get();
      expect(
        rings.where(
          (r) => r.sessionId == sessionId && r.sourceMessageIds == '[3]',
        ),
        isEmpty,
        reason: 'growth ring citing the edited tail is invalidated',
      );
      expect(
        rings.where(
          (r) => r.sessionId == sessionId && r.sourceMessageIds == '[0]',
        ),
        isNotEmpty,
        reason: 'growth ring citing an earlier position survives',
      );

      recorder.requests.clear();
      chat.setNextCharacter(ada);
      await chat.triggerNextCharacter();
      await settle();
      final afterEdit = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(afterEdit, contains('loud tonight'));
      expect(afterEdit, isNot(contains('quiet tonight')));
      expect(afterEdit, contains('ADAT-SEEN'));
      expect(afterEdit, isNot(contains('ADAT-TAIL')));
      expect(afterEdit, isNot(contains('ADAG-TAIL')));

      recorder.requests.clear();
      chat.setNextCharacter(bea);
      await chat.triggerNextCharacter();
      await settle();
      final returning = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(returning, isNot(contains('BEAT-TAIL')));
      expect(returning, isNot(contains('loud tonight')));
      expect(returning, isNot(contains('quiet tonight')));
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'portable export strips stamps and imported scenes stay readable to all',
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

      final bytes = await chat.exportToFpchat();
      expect(bytes, isNotNull);
      final decoded = decodeFpchatBytes(bytes!);
      final fpai = decoded.chatJson['fpai'] as Map<String, dynamic>;
      final extras = fpai['messages_extra'] as List<dynamic>;
      expect(extras, isNotEmpty);
      for (final raw in extras) {
        final entry = raw as Map<String, dynamic>;
        final meta = entry['metadata'];
        if (meta is Map) {
          expect(meta.containsKey(kMemoryPresentMeta), isFalse);
          expect(meta.containsKey(kGroupAudienceMeta), isFalse);
        }
        final swipes = entry['swipe_metadata'];
        if (swipes is List) {
          for (final swipe in swipes.whereType<Map>()) {
            expect(swipe.containsKey(kMemoryPresentMeta), isFalse);
            expect(swipe.containsKey(kGroupAudienceMeta), isFalse);
          }
        }
      }

      final imported = await chat.importChatPackage(bytes);
      await settle();
      expect(imported.fullRestore, isTrue);
      final importedSecret = chat.messages.firstWhere(
        (m) => m.text.contains(_secret),
      );
      expect(importedSecret.activeMetadata?[kMemoryPresentMeta], isNull);
      expect(importedSecret.activeMetadata?[kGroupAudienceMeta], isNull);

      recorder.requests.clear();
      chat.setNextCharacter(bea);
      await chat.sendMessage('What about the kettle?');
      await settle();
      final request = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(chat.messages.last.sender, 'Bea');
      expect(
        request,
        contains(_secret),
        reason: 'unknown attendance after import stays readable to everyone',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'director notes follow attendance for the directed speaker and the return',
    () async {
      final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
      final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
      expect(
        await chat.setGroupMemberAway(groupMemberStoreId(bea), away: true),
        isTrue,
      );
      chat.setObserverMode(true);
      expect(chat.observerMode, isTrue);
      chat.setNextCharacter(ada);
      await chat.sendMessage('DIRECTOR-MISSED: Ada walks to the window.');
      await settle();
      final directorNote = chat.messages.lastWhere(
        (m) => m.text.contains('DIRECTOR-MISSED'),
      );
      expect(directorNote.sender, 'Director');
      expect(directorNote.isUser, isTrue);
      expect(
        directorNote.activeMetadata?[kGroupAudienceMeta],
        contains(groupMemberStoreId(ada)),
      );
      expect(
        directorNote.activeMetadata?[kGroupAudienceMeta],
        isNot(contains(groupMemberStoreId(bea))),
      );
      final adaRequest = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(adaRequest, contains('DIRECTOR-MISSED'));

      expect(
        await chat.setGroupMemberAway(groupMemberStoreId(bea), away: false),
        isTrue,
      );
      recorder.requests.clear();
      chat.setNextCharacter(bea);
      await chat.sendMessage('DIRECTOR-SEEN: Bea looks at the door.');
      await settle();
      final beaRequest = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(chat.messages.last.sender, 'Bea');
      expect(beaRequest, contains('DIRECTOR-SEEN'));
      expect(
        beaRequest,
        isNot(contains('DIRECTOR-MISSED')),
        reason:
            'the missed director note stays out of the returned member view',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'guest, scenario facilitator and impersonation read the shared transcript',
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

      final beforeImpersonation = chat.messages.length;
      recorder.requests.clear();
      await chat.impersonateUser(onToken: (_) {});
      await settle();
      final impersonationRequest = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(impersonationRequest, contains(_secret));
      expect(
        chat.messages.length,
        beforeImpersonation,
        reason: 'impersonation drafts a player line without posting it',
      );

      final scene = CharacterCard(name: 'Station', scenario: 'A quiet porch.')
        ..setScenarioCard(true, 'Leave the next move open.');
      await CharacterRepository(db, storage).addCharacter(scene);
      await chat.joinFull(scene);
      await settle();
      final facilitator = chat.groupCharacters.firstWhere(
        (c) => c.name == 'Station',
      );
      recorder.requests.clear();
      chat.queueSpeaker(facilitator);
      await chat.sendMessage('Set the scene.');
      await settle();
      final facilitatorRequest = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(chat.messages.last.isScenarioProse, isTrue);
      expect(
        facilitatorRequest,
        contains(_secret),
        reason: 'scenario facilitation reads the shared transcript',
      );

      final gale = CharacterCard(
        name: 'Gale',
        description: 'A neighbor.',
        frontPorchExtensions: FrontPorchExtensions(tier: 'lite'),
      );
      await CharacterRepository(db, storage).addCharacter(gale);
      await chat.joinSceneGuest(gale);
      await settle();
      final guest = chat.groupCharacters.firstWhere((c) => c.name == 'Gale');
      recorder.requests.clear();
      await chat.generateGuestTurn(guest);
      await settle();
      final guestRequest = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(
        guestRequest,
        contains(_secret),
        reason: 'a scene guest reads the shared transcript',
      );

      expect(
        await chat.setGroupMemberAway(groupMemberStoreId(bea), away: false),
        isTrue,
      );
      recorder.requests.clear();
      chat.setNextCharacter(bea);
      await chat.sendMessage('What did I miss?');
      await settle();
      final returning = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(
        returning,
        isNot(contains(_secret)),
        reason: 'ordinary member turns stay filtered after the other routes',
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  for (final presenceOn in [true, false]) {
    test(
      'journal and growth passes stay aligned with full chat after returning member speaks (presenceOn=$presenceOn)',
      () async {
        final passRecorder = _MaintenanceRecorder();
        chat
          ..setLLMProvider(
            LLMProvider(
              KoboldService(storage),
              OpenRouterService(),
              storage,
              BackendManager(storage),
            ),
          )
          ..testLlmServiceOverride = passRecorder;
        await storage.memorySettings.setGroupPresenceContextEnabled(presenceOn);
        await storage.memorySettings.setJournalEnabled(true);
        await storage.memorySettings.setJournalInterval(3);
        await storage.memorySettings.setCharacterEvolutionEnabled(true);
        await storage.memorySettings.setGrowthInterval(3);
        await storage.realismSettings.setPreferTextEvals(true);

        Future<void> settleAll() async {
          await settle();
          await Future<void>.delayed(const Duration(milliseconds: 50));
          final wait = Stopwatch()..start();
          while ((chat.isTurnBusy ||
                  chat.isSummaryGenerating ||
                  chat.isGrowthPassRunning) &&
              wait.elapsed < const Duration(seconds: 45)) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          expect(chat.isTurnBusy, isFalse);
          expect(chat.isSummaryGenerating, isFalse);
          expect(chat.isGrowthPassRunning, isFalse);
        }

        final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
        final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');

        // Turn 1 (messages 0..1): both Ada and Bea present.
        chat.setNextCharacter(ada);
        await chat.sendMessage('Opening porch beat 0.');
        await settleAll();

        // Bea leaves for turns 2..8 (messages 2..15).
        expect(
          await chat.setGroupMemberAway(groupMemberStoreId(bea), away: true),
          isTrue,
        );
        for (var i = 1; i <= 7; i++) {
          chat.setNextCharacter(ada);
          final text = i == 3
              ? 'Missed turn $i: $_secret'
              : 'Missed porch beat $i.';
          await chat.sendMessage(text);
          await settleAll();
        }

        // Bea returns and speaks for turns 9..12 (messages 16..23).
        expect(
          await chat.setGroupMemberAway(groupMemberStoreId(bea), away: false),
          isTrue,
        );
        for (var i = 1; i <= 4; i++) {
          chat.setNextCharacter(i == 2 ? ada : bea);
          await chat.sendMessage('Returned porch beat $i.');
          await settleAll();
        }

        expect(chat.messages, hasLength(24));
        expect(
          chat.summaryLastIndex,
          24,
          reason:
              'Journal cursor must advance to the end of the full chat even '
              'after a returning member speaks with a shorter filtered view',
        );
        expect(
          passRecorder.journalOwners,
          containsAll(['Ada', 'Bea']),
          reason: 'Journal maintenance must run for both Ada and Bea',
        );
        expect(
          passRecorder.growthOwners,
          containsAll(['Ada', 'Bea']),
          reason: 'Growth pass must run for both Ada and Bea',
        );

        final sessionId = chat.currentSessionId!;
        final beaCards = await db.getJournalCards(sessionId, 'member-Bea');
        final beaRings = await db.getGrowthRings(sessionId, 'member-Bea');
        expect(beaCards, isNotEmpty);
        expect(beaRings, isNotEmpty);

        // Every citation index must refer to the true full-chat message index.
        final posTag = RegExp(r'#(\d+): (.*)$');
        for (final card in beaCards) {
          final m = posTag.firstMatch(card.content);
          expect(m, isNotNull);
          final citedPos = int.parse(m!.group(1)!);
          final ids = (jsonDecode(card.sourceMessageIds!) as List).cast<int>();
          expect(ids, contains(citedPos));
          expect(citedPos, inInclusiveRange(0, chat.messages.length - 1));
          expect(chat.messages[citedPos].displayText, contains(m.group(2)!));
        }
        for (final ring in beaRings) {
          final m = posTag.firstMatch(ring.content);
          expect(m, isNotNull);
          final citedPos = int.parse(m!.group(1)!);
          final ids = (jsonDecode(ring.sourceMessageIds!) as List).cast<int>();
          expect(ids, contains(citedPos));
          expect(citedPos, inInclusiveRange(0, chat.messages.length - 1));
          expect(chat.messages[citedPos].displayText, contains(m.group(2)!));
        }

        // Next turn for Bea: missed lines must stay excluded when presenceOn.
        passRecorder.requests.clear();
        chat.setNextCharacter(bea);
        await chat.sendMessage('Checking what I remember.');
        await settleAll();
        final beaRequest = _content(
          passRecorder.requests.lastWhere((p) => p.kvChat != null),
        );
        if (presenceOn) {
          expect(
            beaRequest,
            isNot(contains(_secret)),
            reason: 'missed secret must stay out of returning member request',
          );
        } else {
          expect(
            beaRequest,
            contains(_secret),
            reason: 'with setting off, full shared transcript stays visible',
          );
        }
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }

  for (final presenceOn in [true, false]) {
    test(
      'personality macro filters missed-scene growth rings for returning member (presenceOn=$presenceOn)',
      () async {
        await storage.memorySettings.setGroupPresenceContextEnabled(presenceOn);
        await storage.memorySettings.setCharacterEvolutionEnabled(true);
        final ada = chat.groupCharacters.firstWhere((c) => c.name == 'Ada');
        final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');

        chat.setSystemPromptForGroupCharacter(
          bea,
          'Member profile: {{personality}}',
        );

        chat.setNextCharacter(ada);
        await chat.sendMessage('Opening line.');
        await settle();

        expect(
          await chat.setGroupMemberAway(groupMemberStoreId(bea), away: true),
          isTrue,
        );
        chat.setNextCharacter(ada);
        await chat.sendMessage(_secret);
        await settle();
        final missedPos = chat.messages.length - 1;

        expect(
          await chat.setGroupMemberAway(groupMemberStoreId(bea), away: false),
          isTrue,
        );
        chat.setNextCharacter(ada);
        await chat.sendMessage('Welcome back to the porch.');
        await settle();
        final witnessedPos = chat.messages.length - 1;

        final sessionId = chat.currentSessionId!;
        await db.insertGrowthRing(
          GrowthRingsCompanion(
            sessionId: Value(sessionId),
            characterId: const Value('member-Bea'),
            content: const Value('BEAGROWTH-MACRO-MISSED'),
            category: const Value('trait'),
            strength: const Value(0.8),
            sourceMessageIds: Value('[$missedPos]'),
          ),
        );
        await db.insertGrowthRing(
          GrowthRingsCompanion(
            sessionId: Value(sessionId),
            characterId: const Value('member-Bea'),
            content: const Value('BEAGROWTH-MACRO-WITNESSED'),
            category: const Value('trait'),
            strength: const Value(0.8),
            sourceMessageIds: Value('[$witnessedPos]'),
          ),
        );
        await chat.loadSession(sessionId);
        await settle();
        chat.setSystemPromptForGroupCharacter(
          bea,
          'Member profile: {{personality}}',
        );

        recorder.requests.clear();
        chat.setNextCharacter(bea);
        await chat.sendMessage('How do I feel now?');
        await settle();
        final req = _content(
          recorder.requests.lastWhere((p) => p.kvChat != null),
        );
        expect(req, contains('BEAGROWTH-MACRO-WITNESSED'));
        if (presenceOn) {
          expect(
            req,
            isNot(contains('BEAGROWTH-MACRO-MISSED')),
            reason:
                '{{personality}} macro must not inject missed-scene Growth rings',
          );
        } else {
          expect(
            req,
            contains('BEAGROWTH-MACRO-MISSED'),
            reason: 'setting off leaves {{personality}} Growth unfiltered',
          );
        }
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }

  // Rank two real database windows deterministically against FakeVectors'
  // uniform query. The cached text is deliberately stale for stamped rows.
  for (final mode in [
    'missed',
    'journal',
    'question',
    'solo',
    'unrelated',
    'correction',
    'compound',
    'second only',
    'number',
    'direction',
    'multiline',
  ]) {
    test('overflow recall selects eligible evidence for $mode', () async {
      const sid = 'ranked-recall';
      const covered = 'The shipwright signed the manifest.';
      final fact = switch (mode) {
        'number' => 'The dispatch password for bay 4 is LARCH-592.',
        'direction' => 'The east gate password is LARCH-592.',
        _ => 'The dispatch password is LARCH-592.',
      };
      const chatter =
          'We replaced the warped hinges and delivered a stack of fresh '
          'pine boards to the boatyard before closing.';
      final solo = mode == 'solo';
      final journal = mode == 'journal' || mode == 'second only' || solo;
      final question = mode == 'second only' || (!journal && mode != 'missed');
      final bea = chat.groupCharacters.firstWhere((c) => c.name == 'Bea');
      final card = CharacterCard(
        name: 'Bea',
        imagePath: 'ranked-bea.png',
        firstMessage: 'Morning.',
      )..dbId = 'solo-bea';
      if (solo) {
        await CharacterRepository(db, storage).addCharacter(card);
        await chat.setActiveCharacter(card);
      }
      final key = chat.characterIdFor(solo ? card : bea);
      final memory = MemoryService(FakeVectors(storage), storage, db);
      chat.setMemoryService(memory);
      addTearDown(() async {
        while (memory.isEmbedding) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        memory.dispose();
      });
      await storage.memorySettings.setRagEnabled(true);
      await storage.memorySettings.setJournalEnabled(journal);
      await storage.memorySettings.setRagRetrievalCount(1);
      await db.insertSession(
        SessionsCompanion.insert(
          id: sid,
          groupId: Value(solo ? null : 'presence-group'),
          characterId: Value(solo ? card.dbId : null),
        ),
      );
      final first = switch (mode) {
        'missed' => _secret,
        'correction' => 'The dispatch password was OLD-114.',
        _ => covered,
      };
      for (var i = 0; i < 104; i++) {
        final text = switch (i) {
          2 => first,
          6 => mode == 'multiline' ? 'A note for you.\n$fact' : fact,
          7 => chatter,
          _ => 'Work log $i. $chatter',
        };
        final user = i.isEven;
        await db.insertMessage(
          MessagesCompanion.insert(
            id: 'row-$i',
            sessionId: sid,
            position: i,
            isUser: user,
            sender: user ? 'You' : 'Bea',
            characterId: Value(user || solo ? null : key),
            swipes: Value(jsonEncode([text])),
            metadata: Value(
              solo
                  ? null
                  : jsonEncode({
                      'povEvent': 'row-$i',
                      kGroupAudienceMeta: [
                        'member-Ada',
                        if (mode != 'missed' || i != 2) key,
                      ],
                    }),
            ),
          ),
        );
      }
      if (journal) {
        await db
            .into(db.journalMemories)
            .insert(
              JournalMemoriesCompanion.insert(
                id: 'covered',
                sessionId: sid,
                characterId: key,
                content: covered,
                pinned: const Value(true),
                sourceMessageIds: const Value('[2]'),
              ),
            );
      }
      Future<void> seed(int pos, int end, String content, List<double> v) =>
          db.insertEmbedding(
            MessageEmbeddingsCompanion(
              sessionId: const Value(sid),
              characterId: Value(solo ? key : 'group_presence-group'),
              positionStart: Value(pos),
              positionEnd: Value(end),
              content: Value(content),
              embedding: Value(Float32List.fromList(v).buffer.asUint8List()),
              dimensions: const Value(4),
            ),
          );
      await seed(2, 2, 'You: $first', [1, 1, 1, 1]);
      await seed(6, 7, solo ? 'You: $fact\nBea: $chatter' : 'STALE', [
        1,
        1,
        1,
        0,
      ]);
      await chat.loadSession(sid);
      await settle();
      storage.backendSettings.setEngineContextSize(4096);
      if (!solo) {
        chat.setGroupRAGEnabled(true);
        chat.setGroupRetrievalCount(question && !journal ? 2 : 1);
        chat.setNextCharacter(bea);
      }
      recorder.requests.clear();
      await chat.sendMessage(switch (mode) {
        'direction' => 'What was the west gate password?',
        'number' => 'What was the dispatch password for bay 7?',
        'unrelated' => 'What was the lighthouse password?',
        'compound' || 'second only' =>
          'Who signed the manifest? What was the dispatch password?',
        _ when question => 'What was the dispatch password?',
        _ => 'What did you say about the dispatch password?',
      });
      await settle();
      final prompt = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(
        chat.promptDroppedMessages,
        greaterThan(7 + MemoryService.kRagMinAgeMessages),
      );
      expect(prompt, isNot(contains(_secret)));
      expect(prompt, isNot(contains('STALE')));
      expect(prompt, isNot(contains('OLD-114')));
      final receipt = chat.lastRagReceipt!;
      expect(receipt['status'], 'ok');
      final injected = receipt['injected'] as List;
      if (const ['unrelated', 'number', 'direction'].contains(mode)) {
        expect(injected, isEmpty);
        expect(prompt, isNot(contains(fact)));
        return;
      }
      if (journal || mode == 'compound') {
        expect(prompt, contains(covered));
      }
      expect(prompt, contains('You: $fact'));
      expect(injected, hasLength(mode == 'compound' ? 2 : 1));
      final line = injected.last as Map;
      expect(line['pos'], 6);
      expect(line['preview'], question ? 'You: $fact' : contains(fact));
      expect(receipt['journal_deduped'], journal ? 1 : 0);
    }, timeout: const Timeout(Duration(minutes: 3)));
  }

  test('a mixed window can correct an old fact only from a witnessed active row', () async {
    const sid = 'mixed-observation';
    const beaId = 'member-Bea';
    const adaId = 'member-Ada';
    final bea = chat.groupCharacters.singleWhere((c) => c.name == 'Bea');
    final memory = MemoryService(FakeVectors(storage), storage, db);
    chat.setMemoryService(memory);
    addTearDown(() async {
      while (memory.isEmbedding) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      memory.dispose();
    });
    await storage.memorySettings.setRagEnabled(true);
    await db.insertSession(
      SessionsCompanion.insert(id: sid, groupId: const Value('presence-group')),
    );
    const correction = 'We moved the tide gauge to Lantern Rock.';
    const stale = 'The tide gauge is at Mill Pond.';
    const private = 'The tide gauge is at Private Dock.';
    const filler =
        'I will check the rigging again when the weather clears. '
        'The apprentices still have to finish painting the deck and return the tools to the workshop.';
    for (var i = 0; i < 110; i++) {
      final text = switch (i) {
        2 => stale,
        5 => 'The tide gauge is at Old Dock.',
        6 => 'The tide gauge is at Unknown Quay.',
        7 => 'The tide gauge is at Hidden Bay.',
        8 => 'The tide gauge is at Legacy Point.',
        9 => 'The tide gauge is at Inactive Pier.',
        10 => private,
        // A multi-swipe legacy envelope alone cannot prove take zero.
        11 => 'The tide gauge is at Envelope Beach.',
        _ => 'Log $i. $filler',
      };
      final meta = <String, dynamic>{
        if (i != 8) 'povEvent': 'event-$i',
        if (i != 6) kGroupAudienceMeta: [adaId, if (i != 10) beaId],
        if (i == 7)
          'povHidden': {
            beaId: ['manual'],
          },
      };
      final alternate = i == 5 || i == 9;
      await db.insertMessage(
        MessagesCompanion.insert(
          id: 'mixed-$i',
          sessionId: sid,
          position: i,
          sender: 'You',
          isUser: true,
          metadata: Value(jsonEncode(meta)),
          swipes: Value(
            jsonEncode([
              text,
              if (i == 5) '<think>PRIVATE-THOUGHT</think>$correction',
              if (i == 9) 'The tide gauge is at Unstamped Port.',
              if (i == 11) 'Another take.',
            ]),
          ),
          swipeIndex: Value(alternate ? 1 : 0),
          swipeMetadata: Value(
            alternate
                ? jsonEncode([
                    meta,
                    i == 5 ? {...meta, 'povEvent': 'replacement'} : null,
                  ])
                : null,
          ),
        ),
      );
    }
    Future<void> seed(int start, int end, String text, List<double> vector) =>
        db.insertEmbedding(
          MessageEmbeddingsCompanion(
            sessionId: const Value(sid),
            characterId: const Value('group_presence-group'),
            positionStart: Value(start),
            positionEnd: Value(end),
            content: Value(text),
            embedding: Value(Float32List.fromList(vector).buffer.asUint8List()),
            dimensions: const Value(4),
          ),
        );
    await seed(2, 2, stale, [1, 1, 1, 1]);
    await seed(4, 11, 'The tide gauge is at Cached Cove.\n$private', [
      1,
      1,
      1,
      0,
    ]);
    await chat.loadSession(sid);
    await settle();
    storage.backendSettings.setEngineContextSize(4096);
    chat.setGroupRAGEnabled(true);
    chat.setGroupRetrievalCount(2);
    chat.setNextCharacter(bea);
    await chat.sendMessage('Where is the tide gauge now?');
    await settle();
    final prompt = _content(
      recorder.requests.lastWhere((p) => p.kvChat != null),
    );
    expect(
      chat.promptDroppedMessages,
      greaterThan(11 + MemoryService.kRagMinAgeMessages),
    );
    expect(prompt, contains('You: $correction'));
    for (final wrong in [
      stale,
      private,
      'PRIVATE-THOUGHT',
      'Old Dock',
      'Unknown Quay',
      'Hidden Bay',
      'Legacy Point',
      'Unstamped Port',
      'Envelope Beach',
      'Inactive Pier',
      'Cached Cove',
    ]) {
      expect(prompt, isNot(contains(wrong)));
    }
    final evidence = (chat.lastRagReceipt!['injected'] as List).single;
    expect(evidence['pos'], 5);
    expect(evidence['preview'], 'You: $correction');

    // Repeat the locator against a non-zero history base. Only the active
    // correction and the ordinary work log have their own proof here.
    final view = SpeakerHistory(
      sessionId: sid,
      speakerId: beaId,
      messages: chat.messages.sublist(4, 12),
      visible: [true, true, true, false, true, true, false, true],
    );
    const source = 'group_presence-group';
    RetrievedMemory hit(String session, String bucket) => RetrievedMemory(
      characterId: bucket,
      sessionId: session,
      positionStart: 4,
      positionEnd: 11,
      content: private,
      score: 0.86,
    );
    final mixed = hit(sid, source);
    final visible = witnessedQuestionRows(mixed, view, 4, {source});
    expect(visible.map((m) => m.positionStart), [4, 5]);
    expect(visible.last.positionEnd, 5);
    expect(visible.last.content, 'You: $correction');
    expect(witnessedQuestionRows(mixed, view, 5, {source}), isEmpty);
    expect(
      witnessedQuestionRows(hit('elsewhere', source), view, 4, {source}),
      isEmpty,
    );
    expect(witnessedQuestionRows(hit(sid, adaId), view, 4, {source}), isEmpty);
    expect(
      witnessedQuestionRows(hit('databank', source), view, 4, {source}),
      isEmpty,
    );
    expect(
      await projectRecall(mixed, view, 4, 'presence-group', db, beaId),
      isNull,
    );
  }, timeout: const Timeout(Duration(minutes: 3)));

  for (final (question, recall) in [
    ('Hey how have you been since I last saw you?', true),
    ("*I wait by the door.* Hey, how've you been since I last saw you?", true),
    ('How was your shift?', true),
    ('How was work?', true),
    ('How was work today?', false),
    ('How did work go?', true),
    ('How did work go today?', true),
    ('How did your shift go?', true),
    ('You mentioned the projector. What held you up earlier today?', true),
    ('You mentioned the projector. What happened this afternoon?', false),
    ('The north projector. What happened this morning?', false),
    ('The projector 7. What happened this morning?', false),
    (
      'My old projector always jammed. *I shrug.* What gave you trouble this morning, before we opened?',
      true,
    ),
    ('What happened to the tension arm?', true),
    ('How are you?', false),
    ('How was your shift schedule decided?', false),
    (
      'The till jammed. *I point at the projector.* What gave you trouble this morning?',
      false,
    ),
    ('What went wrong with the projector yesterday?', false),
    ('How was your lunch?', false),
  ]) {
    test('private shift recall after overflow — $question', () async {
      const sid = 'cinema';
      const owner = 'member-Bea';
      const other = 'member-Ada';
      final alias = question == 'How did work go?';
      final key = alias ? 'library-bea' : owner;
      final safeOnly = question == 'How was work?';
      final decoyOnly = question == 'How was work today?';
      final decoy = decoyOnly || question == 'How was your shift?';
      final memory = MemoryService(FakeVectors(storage), storage, db);
      chat.setMemoryService(memory);
      addTearDown(() async {
        while (memory.isEmbedding) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        memory.dispose();
      });
      await storage.memorySettings.setRagEnabled(true);
      await storage.realismSettings.setPassageOfTimeDefault(true);
      await db.insertSession(
        SessionsCompanion.insert(
          id: sid,
          groupId: const Value('presence-group'),
        ),
      );
      const adjustment =
          'The projector’s gate catches. Bea adjusts the tension arm.';
      const hidden = 'The projector is missing a spare lens.';
      for (var i = 0; i < 110; i++) {
        final private = i < 5 || i == 109;
        final who = i == 0 ? other : owner;
        final meta = {
          if (i != 3) 'povEvent': 'event-$i',
          kGroupAudienceMeta: private ? [who] : [other, owner],
          if (private)
            'povCutaway': {
              'label': i == 109 ? 'Away' : 'At work',
              'phase': i == 109 ? 'away' : 'shift-2027-01-02',
              'sceneTime': i == 109
                  ? '2027-01-02T16:00:00Z'
                  : '2027-01-02T09:00:00Z',
              'action': 'takes a moment',
            },
          if (i == 4)
            'povHidden': {
              owner: ['manual'],
            },
        };
        final text = switch (i) {
          0 => hidden,
          1 => 'The projector caught fire.',
          2 => 'The projector fell over.',
          3 => 'The projector was sold.',
          4 => 'The projector was returned.',
          5 => 'The usher folds the spare tickets.',
          109 => 'Bea takes a moment to rest.',
          _ =>
            'Ticket $i. The hall is filling up. A family waits for seats while a volunteer checks the aisle lights and hands out programs.',
        };
        await db.insertMessage(
          MessagesCompanion.insert(
            id: 'scene-$i',
            sessionId: sid,
            position: i,
            sender: who == owner ? 'Bea' : 'Ada',
            characterId: Value(who),
            isUser: false,
            metadata: Value(jsonEncode(meta)),
            swipes: Value(
              jsonEncode([
                text,
                if (i == 1) adjustment,
                if (i == 2) 'Old take',
              ]),
            ),
            swipeIndex: Value(i == 1 ? 1 : 0),
            swipeMetadata: Value(
              i == 1
                  ? jsonEncode([
                      meta,
                      {...meta, 'povEvent': 'edited'},
                    ])
                  : null,
            ),
          ),
        );
      }
      Future<void> seed(int from, int to, List<double> vector) =>
          db.insertEmbedding(
            MessageEmbeddingsCompanion(
              sessionId: const Value(sid),
              characterId: Value(key),
              positionStart: Value(from),
              positionEnd: Value(to),
              content: const Value('The projector was stolen.\n$hidden'),
              embedding: Value(Float32List.fromList(vector).buffer.asUint8List()),
              dimensions: const Value(4),
            ),
          );
      if (decoy) await seed(5, 5, [1, 1, 1, 1]);
      if (!decoyOnly) {
        await seed(safeOnly ? 1 : 0, safeOnly ? 1 : 4, [1, 1, 1, 0]);
      }
      await chat.loadSession(sid);
      await settle();
      await chat.setStoryClock(DateTime.utc(2027, 1, 2, 16, 15));
      storage.backendSettings.setEngineContextSize(4096);
      chat.setGroupRAGEnabled(true);
      chat.setGroupRetrievalCount(1);
      final bea = chat.groupCharacters.singleWhere((c) => c.name == 'Bea');
      if (alias) bea.originStableId = key;
      chat.setNextCharacter(bea);
      await chat.sendMessage(question);
      await settle();
      final prompt = _content(
        recorder.requests.lastWhere((p) => p.kvChat != null),
      );
      expect(
        chat.promptDroppedMessages,
        greaterThan(5 + MemoryService.kRagMinAgeMessages),
      );
      for (final wrong in [
        hidden,
        'folds the spare tickets',
        'caught fire',
        'fell over',
        'was sold',
        'was returned',
        'was stolen',
      ]) {
        expect(prompt, isNot(contains(wrong)));
      }
      expect(prompt.contains(adjustment), recall);
      if (recall && !question.contains('tension arm')) {
        expect(prompt, contains('Bea: [Earlier today, 09:00] $adjustment'));
      }
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
