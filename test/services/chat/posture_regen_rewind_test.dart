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
      return Directory.systemTemp.createTempSync('fpai_posture_regen_').path;
    }
    return null;
  });
}

const _rooms = <String, String>{'armchair': 'curled in the armchair', 'porch': 'leaning on the porch rail'};

class _ScriptedLlm extends LLMService {
  _ScriptedLlm(this.chatReplies);

  final List<String> chatReplies;
  int _chatIndex = 0;

  final List<String> chatPrompts = [];

  final List<String> posturePrompts = [];

  static final _referenceRe = RegExp(r'Recent position reference:[^"]*"([^"]+)"');

  static List<String> _transcript(String prompt) {
    final at = prompt.indexOf('Recent conversation:\n');
    if (at < 0) return const [];
    final lines = prompt.substring(at + 'Recent conversation:\n'.length).split('\n');
    final out = <String>[];
    for (final l in lines) {
      if (l.trim().isEmpty) break;
      out.add(l);
    }
    return out;
  }

  static String? _roomIn(String text) {
    final lower = text.toLowerCase();
    String? best;
    var bestAt = -1;
    _rooms.forEach((word, posture) {
      final at = lower.lastIndexOf(word);
      if (at > bestAt) {
        bestAt = at;
        best = posture;
      }
    });
    return best;
  }

  String _posture(String prompt) {
    final lines = _transcript(prompt);
    if (lines.isNotEmpty) {
      final fromNewest = _roomIn(lines.last);
      if (fromNewest != null) return fromNewest;
    }
    final ref = _referenceRe.firstMatch(prompt);
    if (ref != null) return ref.group(1)!;
    return _roomIn(lines.join('\n')) ?? 'none';
  }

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
      yield jsonEncode({'posture': _posture(p)});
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

const _movesToThePorch = '*She wanders out to the porch.*';
const _staysPut1 = '*She shrugs, and does not get up.*';
const _staysPut2 = '*She shrugs again, still not getting up.*';

const _opening = 'curled in the armchair';
const _afterReply = 'leaning on the porch rail';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  late AppDatabase db;
  late StorageService storage;
  late ChatService chat;
  late _ScriptedLlm llm;

  Future<void> boot() async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({'update_auto_check': false, 'realism_default': true});
    db = AppDatabase.forTesting();
    storage = StorageService();
    llm = _ScriptedLlm([_movesToThePorch, _staysPut1, _staysPut2]);
    chat = ChatService(KoboldService(storage), UserPersonaService(db), storage, WorldRepository(storage, db))
      ..setDatabase(db)
      ..setCharacterRepository(CharacterRepository(db, storage))
      ..testLlmServiceOverride = llm;
    await storage.initialized;
  }

  Future<Session> row() async => (await db.getSessionById(chat.currentSessionId!))!;

  tearDown(() => disposeChatThenCloseDb(chat, db));

  Future<void> firstReplyRerollKeepsHerPut(CharacterCard card) async {
    await chat.setActiveCharacter(card);
    await chat.setRealismEnabled(true);
    expect(chat.messages, hasLength(1), reason: 'the greeting is the whole history — this IS turn one');

    await chat.sendMessage('Morning.');

    expect(
      llm.chatPrompts.first,
      contains('Position: $_opening'),
      reason:
          'the opening seed reads the greeting scene; without it there is no '
          'pre-reply position to rewind TO and this suite proves nothing',
    );
    expect(
      (await row()).spatialStance,
      _afterReply,
      reason: 'the reply moved her, and the turn stored where it left her',
    );

    await chat.regenerateLastMessage();
    final afterFirstReroll = (await row()).spatialStance;

    await chat.regenerateLastMessage();
    final afterSecondReroll = (await row()).spatialStance;

    expect(
      llm.chatPrompts[1],
      contains('Position: $_opening'),
      reason:
          'THE BUG. The replacement turn must be written from where she was '
          'before the rejected reply moved her. With nothing rewound the '
          'prompt still says "$_afterReply" — a position belonging to a reply '
          'that no longer exists.',
    );
    expect(
      llm.chatPrompts[1],
      isNot(contains('Position: $_afterReply')),
      reason: 'a rejected reply must never steer its own replacement',
    );
    expect(
      llm.chatPrompts[2],
      contains('Position: $_opening'),
      reason:
          'and the second reroll must start from the same place as the first '
          '— rerolls are meant to be alternatives to one moment, not a walk',
    );

    expect(
      afterFirstReroll,
      _opening,
      reason:
          'the stored position after a reroll whose reply does not move her '
          'is the position the reroll STARTED from. On disk, because that is '
          'what the reload and the next prompt read.',
    );
    expect(
      afterSecondReroll,
      afterFirstReroll,
      reason:
          'two rerolls from one point that disagree are a rewind bug by '
          'definition (CLAUDE.md) — the drift compounds one room per press',
    );
  }

  test('a Front Porch card: rerolling the FIRST reply twice starts from the '
      'opening position both times', () async {
    await boot();
    await firstReplyRerollKeepsHerPut(
      CharacterCard(
        name: 'Nia',
        description: 'Exists only inside the posture regen-rewind test.',
        firstMessage: 'She is rocking in the armchair when you walk in.',
        frontPorchExtensions: FrontPorchExtensions(
          realismEnabled: true,
          needsSimEnabled: false,
          chaosModeEnabled: false,
        ),
      )..dbId = 'char-regen-ext',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('an imported card with no Front Porch extensions: same journey, same result', () async {
    await boot();
    await firstReplyRerollKeepsHerPut(
      CharacterCard(
        name: 'Nia',
        description: 'No Front Porch extensions — the imported-card shape.',
        firstMessage: 'She is rocking in the armchair when you walk in.',
      )..dbId = 'char-regen-plain',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('group: rerolling a member\'s FIRST reply rewinds that member\'s own '
      'position in the persisted blob', () async {
    await boot();
    await db.insertGroup(GroupsCompanion.insert(id: 'grp-regen', name: 'The Cast'));
    await db.insertGroupMember(
      GroupMembersCompanion.insert(
        id: 'mem-nia',
        groupId: 'grp-regen',
        name: 'Nia',
        frontPorchExtensions: const Value('{"realism_engine":{"realism_enabled":true}}'),
      ),
    );
    await db.insertGroupMember(
      GroupMembersCompanion.insert(
        id: 'mem-rue',
        groupId: 'grp-regen',
        name: 'Rue',
        frontPorchExtensions: const Value('{"realism_engine":{"realism_enabled":true}}'),
      ),
    );
    await chat.setActiveGroup(
      GroupChat(id: 'grp-regen', name: 'The Cast'),
      groupRepo: GroupChatRepository(storage, db),
    );
    await chat.setRealismEnabled(true);

    await chat.sendMessage('I find you curled in the armchair. Morning.');
    expect(chat.messages.last.sender, 'Nia');

    Future<String?> stanceOf(String name) async {
      final card = chat.groupCharacters.firstWhere((c) => c.name == name);
      final blob = jsonDecode((await row()).groupRealismState) as Map<String, dynamic>;
      final perChar = blob['perChar'] as Map<String, dynamic>;
      final mine = perChar[groupMemberStoreId(card)] as Map<String, dynamic>?;
      return mine?['spatialStance'] as String?;
    }

    expect(await stanceOf('Nia'), _afterReply);

    await chat.regenerateLastMessage();
    final afterFirstReroll = await stanceOf('Nia');

    await chat.regenerateLastMessage();
    final afterSecondReroll = await stanceOf('Nia');

    expect(chat.messages.last.sender, 'Nia', reason: 'the reroll must replace the same speaker\'s turn');
    expect(
      afterFirstReroll,
      _opening,
      reason:
          'the rewind has to go through the rejected speaker\'s own '
          '_groupRealism entry and be persisted from there — a bare scalar '
          'restore is overwritten by the next per-speaker load',
    );
    expect(afterSecondReroll, afterFirstReroll, reason: '1:1 and group must reroll identically (parity is mandatory)');
    expect(
      await stanceOf('Rue'),
      anyOf(isNull, isEmpty),
      reason:
          'and rewinding Nia must not write a position onto a member who '
          'has not spoken',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
}
