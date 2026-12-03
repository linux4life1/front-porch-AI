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

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import '../../helpers/chat_db_teardown.dart';

void _setupPathProviderMock() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    MethodCall call,
  ) async {
    if (call.method == 'getApplicationDocumentsDirectory') {
      return Directory.systemTemp.createTempSync('fpai_replyfacts_').path;
    }
    return null;
  });
}

const _fusedMarker = 'independent bookkeeping questions';

Pockets _wornOnly() => Pockets.fromJson(Pockets.cardJsonFrom(worn: const ['sundress'], carrying: const []));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _setupPathProviderMock();

  group('the composed prompt carries exactly the live features', () {
    test('pockets-only asks the inventory question and nothing else', () {
      final p = ReplyFactsEval.buildPrompt(
        charName: 'Nia',
        reply: 'She pockets the key.',
        recentExchange: '',
        toolsMode: false,
        askClimax: false,
        pockets: _wornOnly(),
      );

      expect(p, contains('You are keeping track of what Nia is wearing'));
      expect(p, isNot(contains('CLIMAX DETECTION')));
      expect(p, isNot(contains('current physical position and stance')));
      expect(p, contains('"inventory_ops"'));
      expect(p, isNot(contains('"is_climax"')));
      expect(p, isNot(contains('"posture"')));
    });

    test('climax + posture compose without any wardrobe talk', () {
      final p = ReplyFactsEval.buildPrompt(
        charName: 'Nia',
        reply: 'She sighs.',
        recentExchange: 'User: hello',
        toolsMode: false,
        askClimax: true,
        askPosture: true,
        displayClock: '9:40 PM',
      );

      expect(p, contains('CLIMAX DETECTION'));
      expect(p, contains('current physical position and stance'));
      expect(p, contains('Current time: 9:40 PM.'));
      expect(p, isNot(contains('You are keeping track of')));
      expect(p, contains('Recent exchange for context:\nUser: hello'));
    });

    test('every section IS the standalone fragment, verbatim', () {
      final fused = ReplyFactsEval.buildPrompt(
        charName: 'Nia',
        reply: 'r',
        recentExchange: '',
        toolsMode: false,
        askClimax: true,
        pockets: _wornOnly(),
        askPosture: true,
        displayClock: '9:40 PM',
      );

      expect(fused, contains(ClimaxEval.rubric('Nia')));
      expect(fused, contains(PocketsEval.wardrobeContext('Nia', _wornOnly())));
      expect(fused, contains(PocketsEval.opsRubric()));
      expect(fused, contains(SceneTimeEvaluator.postureQuestion(charName: 'Nia', displayClock: '9:40 PM')));
    });

    test('the standalone prompts still build FROM those fragments', () {
      expect(
        ClimaxEval.buildPrompt(charName: 'Nia', reply: 'r', recentExchange: '', toolsMode: false),
        contains(ClimaxEval.rubric('Nia')),
      );
      expect(
        PocketsEval.buildPrompt(
          charName: 'Nia',
          current: _wornOnly(),
          reply: 'r',
          recentExchange: '',
          toolsMode: false,
        ),
        allOf(contains(PocketsEval.wardrobeContext('Nia', _wornOnly())), contains(PocketsEval.opsRubric())),
      );
    });

    test('the physiology slot stays identical across transports', () {
      const phys = 'Into: long slow mornings; insatiable, recovers fast';
      final fused = ReplyFactsEval.buildPrompt(
        charName: 'Nia',
        reply: 'r',
        recentExchange: '',
        toolsMode: false,
        askClimax: true,
        physiology: phys,
      );
      final standalone = ClimaxEval.buildPrompt(
        charName: 'Nia',
        reply: 'r',
        recentExchange: '',
        toolsMode: false,
        physiology: phys,
      );

      expect(fused, contains(ClimaxEval.rubric('Nia', phys)));
      expect(standalone, contains(ClimaxEval.rubric('Nia', phys)));
      expect(fused, contains(phys));

      final unfilled = ReplyFactsEval.buildPrompt(
        charName: 'Nia',
        reply: 'r',
        recentExchange: '',
        toolsMode: false,
        askClimax: true,
      );
      expect(unfilled, isNot(contains(phys)), reason: 'an absent slot is omitted, never invented');
    });
  });

  group('the composed schema demands exactly the live features', () {
    Map<String, dynamic> params(List<Map<String, dynamic>> tools) =>
        tools.single['function']['parameters'] as Map<String, dynamic>;

    test('required follows the gates', () {
      final all = params(kReplyFactsToolsFor(askClimax: true, askPockets: true, askPosture: true));
      expect(all['required'], containsAll(['is_climax', 'refractory_turns', 'inventory_ops', 'posture']));

      final pocketsOnly = params(kReplyFactsToolsFor(askClimax: false, askPockets: true, askPosture: false));
      expect(pocketsOnly['required'], ['inventory_ops']);
      expect(
        pocketsOnly['required'],
        isNot(contains('is_climax')),
        reason: 'a disabled feature must never be demanded of the model',
      );
    });

    test('every field stays DEFINED regardless of gates', () {
      final props =
          params(kReplyFactsToolsFor(askClimax: false, askPockets: false, askPosture: true))['properties'] as Map;
      expect(props.keys, containsAll(['is_climax', 'refractory_turns', 'inventory_ops', 'posture']));
    });

    test('the tool is registered in the converter', () {
      expect(
        toolIsRegistered(kReplyFactsToolName),
        isTrue,
        reason:
            'unregistered means realismToolCallToJson returns null on '
            'every call, silently using the text transport forever — the '
            'Pockets day-one bug',
      );
    });
  });

  group('one fused answer feeds all three parsers', () {
    final raw = jsonEncode({
      'is_climax': true,
      'refractory_turns': 6,
      'inventory_ops': [
        {'op': 'pickup', 'item': 'brass key'},
        {'op': 'update', 'item': 'sundress', 'state': 'rain-soaked'},
      ],
      'posture': 'sitting on the windowsill',
    });

    test('text lane: each parser reads its slice of the same text', () {
      expect(ClimaxEval.parseRefractory(raw), 6);
      expect(PocketsEval.parseOps(raw), hasLength(2));
      expect(SceneTimeEvaluator.parsePosture(raw), 'sitting on the windowsill');
    });

    test('tools lane: the converted call round-trips the same way', () {
      final json = realismToolCallToJson(kReplyFactsToolName, [
        LlmToolCall(name: kReplyFactsToolName, arguments: jsonDecode(raw) as Map<String, dynamic>),
      ]);

      expect(json, isNotNull);
      expect(ClimaxEval.parseRefractory(json), 6);
      expect(PocketsEval.parseOps(json), hasLength(2));
      expect(SceneTimeEvaluator.parsePosture(json!), 'sitting on the windowsill');
    });

    test('a fired-and-failed fused call reads as skip for every pass', () {
      expect(ClimaxEval.parseRefractory(''), isNull);
      expect(PocketsEval.parseOps(''), isEmpty);
      expect(SceneTimeEvaluator.parsePosture(''), isNull);
    });
  });

  group('a real turn fuses at two features and not at one', () {
    late AppDatabase db;
    late StorageService storage;
    late ChatService chat;
    late _ScriptedLlm llm;

    Future<void> boot({required bool realismOn}) async {
      HttpOverrides.global = null;
      SharedPreferences.setMockInitialValues({'update_auto_check': false, 'realism_default': realismOn});
      db = AppDatabase.forTesting();
      storage = StorageService();
      llm = _ScriptedLlm();
      chat = ChatService(KoboldService(storage), UserPersonaService(db), storage, WorldRepository(storage, db))
        ..setDatabase(db)
        ..setCharacterRepository(CharacterRepository(db, storage))
        ..testLlmServiceOverride = llm;
      await storage.initialized;
      await storage.realismSettings.setPocketsEnabled(true);
    }

    CharacterCard card(String id, {required bool realism}) => CharacterCard(
      name: 'Nia',
      description: 'Exists only inside the reply-facts fusion test.',
      firstMessage: 'The screen door bangs shut behind you.',
      frontPorchExtensions: FrontPorchExtensions(
        realismEnabled: realism,
        needsSimEnabled: false,
        chaosModeEnabled: false,
      ),
    )..dbId = id;

    tearDown(() => disposeChatThenCloseDb(chat, db));

    test('pockets + posture live -> ONE fused call answers both', () async {
      await boot(realismOn: true);
      await chat.setActiveCharacter(card('char-fused-1', realism: true));

      await chat.sendMessage('What did you find?');

      expect(
        llm.fusedPrompts,
        hasLength(1),
        reason:
            'two bookkeeping passes were live, so exactly one fused '
            'call must replace their two standalone calls',
      );
      final fused = llm.fusedPrompts.single;
      expect(fused, contains('scoops up the brass key'));
      expect(fused, contains('You are keeping track of what Nia is wearing'));
      expect(fused, contains('current physical position and stance'));
      expect(
        fused,
        isNot(contains('CLIMAX DETECTION')),
        reason:
            'Afterglow is off — its question must not be smuggled into '
            'a call another feature paid for',
      );

      expect(llm.standalonePocketsPrompts, isEmpty, reason: 'the standalone pockets call is what the fusion replaced');
      expect(
        llm.standalonePosturePrompts,
        hasLength(1),
        reason:
            'only the pre-generation opening SEED fires standalone; '
            'the post-reply pass rode the fused call',
      );

      expect(chat.relationshipService.spatialStance, 'sitting on the windowsill');
      final record = chat.pocketsFor(chat.characterIdFor(chat.activeCharacter!));
      expect(record, isNotNull);
      expect(
        record!.carrying.map((i) => i.name),
        contains('brass key'),
        reason:
            'the pockets slice of the fused answer must apply through '
            'the same applier the standalone call feeds',
      );
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('pockets alone -> the standalone call, byte-for-byte, and no fusion', () async {
      await boot(realismOn: false);
      await chat.setActiveCharacter(card('char-fused-2', realism: false));

      await chat.sendMessage('What did you find?');

      expect(
        llm.fusedPrompts,
        isEmpty,
        reason:
            'one live feature means fusion saves nothing — the '
            'standalone path must keep firing unchanged',
      );
      expect(llm.standalonePocketsPrompts, hasLength(1));
      final record = chat.pocketsFor(chat.characterIdFor(chat.activeCharacter!));
      expect(record, isNotNull);
      expect(record!.carrying.map((i) => i.name), contains('brass key'));
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}

class _ScriptedLlm extends LLMService {
  final List<String> fusedPrompts = [];
  final List<String> standalonePocketsPrompts = [];
  final List<String> standalonePosturePrompts = [];

  @override
  Stream<String> generateStream(GenerationParams params) async* {
    final p = params.prompt;

    if (params.systemPrompt != null) {
      yield '*She scoops up the brass key and settles on the windowsill.*';
      return;
    }
    if (p.contains(_fusedMarker)) {
      fusedPrompts.add(p);
      yield jsonEncode({
        'inventory_ops': [
          {'op': 'pickup', 'item': 'brass key'},
        ],
        'posture': 'sitting on the windowsill',
      });
      return;
    }
    if (p.contains('You are keeping track of')) {
      standalonePocketsPrompts.add(p);
      yield jsonEncode({
        'inventory_ops': [
          {'op': 'pickup', 'item': 'brass key'},
        ],
      });
      return;
    }
    if (p.contains('current physical position and stance')) {
      standalonePosturePrompts.add(p);
      yield '{"posture": "none"}';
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
