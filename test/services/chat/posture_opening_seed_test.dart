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

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/utils.dart';
import '../../helpers/chat_db_teardown.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    MethodCall call,
  ) async {
    if (call.method == 'getApplicationDocumentsDirectory') {
      return Directory.systemTemp.createTempSync('fpai_posture_seed_').path;
    }
    return null;
  });
}

class _ScriptedLlm extends LLMService {
  _ScriptedLlm({required this.chatReplies, required this.postures});

  final List<String> chatReplies;
  int _chatIndex = 0;

  final Map<String, List<String>> postures;
  final Map<String, int> _postureCalls = {};

  final List<String> chatPrompts = [];

  final List<String> postureAsked = [];

  final List<String> posturePrompts = [];

  int postureCallsFor(String name) => _postureCalls[name] ?? 0;

  static final _who = RegExp(r"What is (.+?)'s current physical position and stance");

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    final p = params.prompt;

    if (params.systemPrompt != null) {
      chatPrompts.add('${params.systemPrompt}\n$p');
      final reply = chatReplies[_chatIndex < chatReplies.length ? _chatIndex : chatReplies.length - 1];
      _chatIndex++;
      yield reply;
      return;
    }

    if (p.contains('current physical position and stance')) {
      posturePrompts.add(p);
      final name = _who.firstMatch(p)?.group(1) ?? '<unnamed>';
      postureAsked.add(name);
      final answers = postures[name];
      if (answers == null || answers.isEmpty) {
        yield jsonEncode({'posture': 'none'});
        return;
      }
      final i = _postureCalls[name] ?? 0;
      _postureCalls[name] = i + 1;
      yield jsonEncode({'posture': answers[i < answers.length ? i : answers.length - 1]});
      return;
    }
    if (p.contains('minutes_elapsed') && p.contains('relationship_delta')) {
      yield '{"relationship_delta":0,"trust_delta":0,"bond_reason":"steady",'
          '"trust_reason":"steady","emotion":"neutral",'
          '"emotion_intensity":"mild","minutes_elapsed":5,"new_day":false,'
          '"proposed_objective":"none","fixation_topic":"none",'
          '"reason":"scene"}';
      return;
    }
    if (p.contains('minutes_elapsed')) {
      yield '{"minutes_elapsed": 5, "new_day": false}';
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
    yield '';
  }

  @override
  bool get isReady => true;

  @override
  String get backendName => 'ScriptedLlm';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  late AppDatabase db;
  late StorageService storage;
  late ChatService chat;
  late _ScriptedLlm llm;

  Future<void> boot({required List<String> replies, required Map<String, List<String>> postures}) async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({'update_auto_check': false, 'realism_default': true});
    db = AppDatabase.forTesting();
    storage = StorageService();
    llm = _ScriptedLlm(chatReplies: replies, postures: postures);
    chat = ChatService(KoboldService(storage), UserPersonaService(db), storage, WorldRepository(storage, db))
      ..setDatabase(db)
      ..setCharacterRepository(CharacterRepository(db, storage))
      ..testLlmServiceOverride = llm;
    await storage.initialized;
  }

  Future<Session> row() async => (await db.getSessionById(chat.currentSessionId!))!;

  tearDown(() => disposeChatThenCloseDb(chat, db));

  test('authored card (frontPorchExtensions): the FIRST prompt is staged, and '
      'the post-reply pass still owns every turn after it', () async {
    await boot(
      replies: ['*She crosses to the window.*', '*She drifts back to the chair.*'],
      postures: {
        'Nia': [
          'rocking on the porch swing', // 0 — the opening seed
          'standing at the window', // 1 — after reply one
          'curled in the armchair', // 2 — after reply two
        ],
      },
    );
    await chat.setActiveCharacter(
      CharacterCard(
        name: 'Nia',
        description: 'Authored in Front Porch AI — carries realism setup.',
        firstMessage: 'She is rocking on the porch swing when you walk up.',
        frontPorchExtensions: FrontPorchExtensions(
          realismEnabled: true,
          needsSimEnabled: false,
          chaosModeEnabled: false,
        ),
      )..dbId = 'char-seed-ext',
    );
    expect(
      chat.activeCharacter!.frontPorchExtensions,
      isNotNull,
      reason: 'this guard is specifically about the authored-card shape',
    );

    await chat.sendMessage('Morning.');

    expect(
      llm.chatPrompts.first,
      contains('Position: rocking on the porch swing'),
      reason:
          'THE REGRESSION. Turn one must be staged before the first prompt '
          'is built — "the part that informs the character where they are '
          'when they start their turn". At HEAD the pre-generation eval did '
          'this for every card; the replacement seed reached almost none.',
    );
    expect(
      chat.relationshipService.spatialStance,
      'standing at the window',
      reason:
          'and the post-reply pass still runs and still wins — the seed is '
          'an opening baseline, not a return to pre-generation evaluation',
    );

    await chat.sendMessage('Stay a while.');

    expect(
      llm.chatPrompts[1],
      contains('Position: standing at the window'),
      reason: 'turn two is grounded in where the REPLY left her, not in the seed',
    );
    expect(
      (await row()).spatialStance,
      'curled in the armchair',
      reason:
          'and turn two\'s post-reply answer still reaches the database, '
          'which is where a reload and every later prompt read it from',
    );
    expect(
      llm.postureCallsFor('Nia'),
      3,
      reason:
          'exactly one seed for the conversation plus one pass per reply. A '
          'seed that re-fired every turn would be the pre-generation '
          'evaluation this design removed, and would overwrite the '
          'post-reply answer it just wrote.',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('plain imported card (no extensions): the FIRST prompt is staged, and the '
      'post-reply pass still owns every turn after it', () async {
    await boot(
      replies: ['*She keeps rocking.*', '*She stands up at last.*'],
      postures: {
        'Rue': [
          'rocking in the armchair', // 0 — the opening seed
          'still in the armchair', // 1 — after reply one
          'standing by the door', // 2 — after reply two
        ],
      },
    );
    await chat.setActiveCharacter(
      CharacterCard(
        name: 'Rue',
        description: 'A plain PNG — no Front Porch extensions at all.',
        firstMessage: 'She is rocking in the armchair when you walk in.',
      )..dbId = 'char-seed-plain',
    );
    expect(chat.activeCharacter!.frontPorchExtensions, isNull);
    expect(chat.realismEnabled, isTrue, reason: 'the global Realism default turns a plain card on');

    await chat.sendMessage('Morning.');

    expect(
      llm.chatPrompts.first,
      contains('Position: rocking in the armchair'),
      reason:
          'the opening scene is right there in the greeting; the first reply '
          'must be grounded in it',
    );

    await chat.sendMessage('Comfortable?');

    expect(
      llm.chatPrompts[1],
      contains('Position: still in the armchair'),
      reason: 'post-reply re-evaluation still drives every later turn',
    );
    expect((await row()).spatialStance, 'standing by the door');
    expect(llm.postureCallsFor('Rue'), 3, reason: 'one seed for the conversation, one pass per reply');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('group: EVERY member gets their own opening position in their own slot', () async {
    await boot(
      replies: ['*Nia moves to the window.*', '*Rue gets up off the floor.*', '*Nia sits back down.*'],
      postures: {
        'Nia': [
          'perched on the porch rail', // 0 — Nia's opening seed
          'standing at the window', // 1 — after Nia's reply
          'back on the porch rail', // 2 — after Nia's second reply
        ],
        'Rue': [
          'sprawled on the rug', // 0 — Rue's opening seed
          'leaning against the doorframe', // 1 — after Rue's reply
        ],
      },
    );
    await db.insertGroup(
      GroupsCompanion.insert(
        id: 'grp-seed',
        name: 'The Porch',
        firstMessage: const Value('Nia is perched on the porch rail; Rue is sprawled on the rug.'),
      ),
    );
    for (final m in const [('mem-nia', 'Nia'), ('mem-rue', 'Rue')]) {
      await db.insertGroupMember(
        GroupMembersCompanion.insert(
          id: m.$1,
          groupId: 'grp-seed',
          name: m.$2,
          frontPorchExtensions: const Value('{"realism_engine":{"realism_enabled":true}}'),
        ),
      );
    }
    await chat.setActiveGroup(
      GroupChat(id: 'grp-seed', name: 'The Porch'),
      groupRepo: GroupChatRepository(storage, db),
    );
    await chat.setRealismEnabled(true);

    await chat.sendMessage('Make yourselves comfortable.');
    expect(chat.messages.last.sender, 'Nia');

    expect(
      llm.chatPrompts.first,
      contains('Position: perched on the porch rail'),
      reason:
          'THE REGRESSION, group edition. Neither seed path could reach a '
          'group at all, so the first speaker in every group chat wrote '
          'their opening line with no staging.',
    );

    await chat.triggerNextCharacter();
    expect(chat.messages.last.sender, 'Rue');

    expect(
      llm.chatPrompts[1],
      contains('Position: sprawled on the rug'),
      reason:
          'the SECOND member needs their own opening too — their first line '
          'is just as unstaged as the first member\'s was',
    );
    expect(
      llm.chatPrompts[1],
      isNot(contains('Position: standing at the window')),
      reason:
          'and it must not be the first speaker\'s position. The seed runs '
          'after the per-speaker scalar load, so the stance it reads and '
          'writes is this member\'s own _groupRealism slot.',
    );
    expect(
      llm.postureAsked,
      containsAllInOrder(['Nia', 'Nia', 'Rue', 'Rue']),
      reason:
          'each pass names the member it is about — seed then post-reply for '
          'Nia, seed then post-reply for Rue',
    );

    final nia = chat.groupCharacters.firstWhere((c) => c.name == 'Nia');
    final rue = chat.groupCharacters.firstWhere((c) => c.name == 'Rue');
    String? liveStance(CharacterCard c) => chat.getRealismStateForGroupCharacter(c)?['spatialStance'] as String?;

    expect(liveStance(nia), 'standing at the window');
    expect(
      liveStance(rue),
      'leaning against the doorframe',
      reason: 'one slot per member, and the post-reply pass still owns both',
    );

    await chat.triggerNextCharacter();
    expect(chat.messages.last.sender, 'Nia');
    expect(
      llm.chatPrompts[2],
      contains('Position: standing at the window'),
      reason:
          'Nia\'s second turn is grounded in her own post-reply answer, not '
          're-seeded and not handed Rue\'s',
    );
    expect(llm.postureCallsFor('Nia'), 3, reason: 'one seed, then one pass per reply — the seed does not repeat');

    final blob = jsonDecode((await row()).groupRealismState) as Map<String, dynamic>;
    final perChar = blob['perChar'] as Map<String, dynamic>;
    String? storedStance(CharacterCard c) =>
        (perChar[groupMemberStoreId(c)] as Map<String, dynamic>?)?['spatialStance'] as String?;

    expect(storedStance(nia), 'back on the porch rail');
    expect(
      storedStance(rue),
      'leaning against the doorframe',
      reason:
          'post-reply re-evaluation still persists per member — the seed did '
          'not displace it, it only filled the opening',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
}
