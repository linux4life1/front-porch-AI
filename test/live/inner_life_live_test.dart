// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

@Tags(['live'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/services/services.dart';

import '../../integration_test/support/e2e_sandbox.dart';
import '../helpers/chat_db_teardown.dart';
import 'inner_life_corpus.dart';
import 'inner_life_journey.dart';

// Count actual outgoing requests, including provider retries. Never log
// headers or raw payloads. Detailed synthetic dialogue is opt-in.
class _Trace {
  final clients = <_Client>[];
  http.Client open() {
    final c = _Client(this);
    clients.add(c);
    return c;
  }

  void close() {
    for (final c in clients) {
      c.close();
    }
  }

  final attempts = <String>[];
  final judgeRequests = <String>[];
  final verificationRequests = <String>[];
  final sizes = <int>[];
  String? cueLabel;
  String _replyInput = '';
  bool replyContains(String text) => _replyInput.contains(text.toLowerCase());
  bool sentCue = false;
  final privatePlaceLanes = <String>{};
  bool replied = false;
  bool checking = false;
  bool background = false;
  int? firstReplyMs;
  final watch = Stopwatch()..start();

  Future<http.StreamedResponse> record(
    http.Client client,
    http.BaseRequest request,
  ) async {
    final body = (request as http.Request).body;
    final payload = jsonDecode(body) as Map;
    final choice = payload['tool_choice'];
    final name = choice is Map && choice['function'] is Map
        ? choice['function']['name']
        : null;
    final lane = payload['tools'] != null ? 'tools' : 'text';
    final label =
        name ??
        switch (body) {
          _ when body.contains('Realism Director') => 'verification',
          _ when body.contains('dimension below. Evaluate ALL') =>
            'report_realism',
          _ when body.contains('truly feels right now. Evaluate') =>
            'report_emotional_state',
          _ when body.contains('now wants and what lingers') =>
            'report_narrative',
          _ when body.contains('truly landed for') => 'report_relationship',
          _ when body.contains('private body-awareness') => 'report_desire',
          _ when body.contains('trust-repair explanation') => 'repair',
          _ when body.contains('current physical position and stance') =>
            replied ? 'posture' : 'opening',
          _ when body.contains('hunger_delta') => 'needs',
          _ when body.contains('with_user') => 'with_user',
          _ when checking => 'verification',
          _ when background => 'background',
          _ when replied => 'post',
          _ => 'reply',
        };
    if (body.toLowerCase().contains('lisbon')) {
      privatePlaceLanes.add('$lane/$label');
    }
    if (!replied && label != 'reply') {
      if (label == 'verification') {
        // A batch critique quotes the model's earlier answers. Compare
        // every prompt, scene and request option independently of those
        // samples. Still report whether the whole wire payload matched.
        verificationRequests.add(body);
        expect(body, isNot(contains('Underneath, there is also')));
        expect(body, isNot(contains(innerLifeKey)));
        for (final message in payload['messages'] as List) {
          final content = message['content'];
          if (content is String && content.contains('the Realism Director')) {
            message['content'] = content.replaceAll(
              RegExp(r'RAW OUTPUT:\n.*?(?=\n--- END [\w-]+ ---)', dotAll: true),
              'RAW OUTPUT:\n',
            );
          }
        }
        judgeRequests.add(jsonEncode(payload));
      } else {
        judgeRequests.add(body);
      }
    }
    if (label == 'reply') {
      _replyInput = body.toLowerCase();
      cueLabel = RegExp(r'Underneath, there is also ([a-z]+)')
          .firstMatch(body)?[1];
      sentCue = cueLabel != null;
    }
    final index = attempts.length;
    attempts.add('$lane/$label');
    sizes.add(body.length);
    final response = await client.send(request);
    if (response.statusCode != 200) {
      attempts[index] += '/${response.statusCode}';
    }
    if (label == 'reply') {
      replied = true;
      firstReplyMs ??= watch.elapsedMilliseconds;
    }
    return response;
  }
}

class _Client extends http.BaseClient {
  _Client(this.trace);
  final _Trace trace;
  final _client = http.Client();
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      trace.record(_client, request);
  @override
  void close() => _client.close();
}

const _mixed =
    'I got my dream job! I move across the country next month. We will lose our Sunday mornings together.';
const _move =
    'I got the promotion! I will be required to move to another state next week. You still have your job here.';
const _local =
    'I got the promotion! I can keep working here with the same hours.';
const _ordinary = 'I bought a loaf of bread. Would you like toast?';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final url = Platform.environment['FPAI_INNER_URL'];
  final model = Platform.environment['FPAI_INNER_MODEL'];
  final tools = Platform.environment['FPAI_INNER_TOOLS'] == '1';
  // Audit whole recorded pairs independently of the runner. A timeout or
  // partial rerun cannot silently count as a completed conversation.
  test('complete live pairs use the same provider attempts per turn', () async {
    final paths = Platform.environment['FPAI_INNER_LOGS'];
    if (paths == null) {
      markTestSkipped('Set FPAI_INNER_LOGS to comma-separated live logs');
      return;
    }
    final expected = {
      'soloArc': soloArc,
      'groupArc': groupArc,
      'groupCarry': groupArc.take(4).toList(),
      ...everyday,
      ...mixed,
    };
    final pairs = <(String, int), Map<bool, List<String>>>{};
    for (final path in paths.split(',')) {
      final lines = File(path)
          .openRead()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines.where((s) => s.startsWith('ARC '))) {
        final row = jsonDecode(line.substring(4)) as Map;
        final name = row['case'] as String;
        final turn = row['turn'] as int;
        final enabled = row['enabled'] as bool;
        final key = (name, turn);
        expect(row['user'], expected[name]![turn - 1], reason: '$key');
        final pair = pairs.putIfAbsent(key, () => {});
        expect(pair.containsKey(enabled), isFalse, reason: 'Duplicate $key');
        pair[enabled] = List<String>.from(row['calls'] as List)..sort();
        expect(row['reply'], isNotEmpty, reason: '$key');
        if (!enabled) expect(row['cue'], isNull, reason: '$key');
        expect(row['mood'], isNotEmpty, reason: '$key');
        final batch = pair[enabled]!;
        expect(
          batch.where((a) => a == 'text/reply'),
          hasLength(1),
          reason: '$key',
        );
        expect(
          batch.where(
            (a) =>
                a.endsWith('/report_realism') ||
                a.endsWith('/report_emotional_state'),
          ),
          hasLength(1),
          reason: '$key',
        );
        expect(
          batch.every((a) => a.split('/').length == 2),
          isTrue,
          reason: '$key',
        );
      }
    }
    expect(expected.length, greaterThanOrEqualTo(30));
    for (final scenario in expected.entries) {
      for (var i = 1; i <= scenario.value.length; i++) {
        final key = (scenario.key, i);
        final pair = pairs[key];
        expect(pair, hasLength(2), reason: 'Incomplete $key');
        expect(pair![true], pair[false], reason: 'Provider attempts for $key');
      }
    }
  });
  test('paired synthetic Realism turns preserve request counts', () async {
    if (url == null || model == null) {
      markTestSkipped('Set FPAI_INNER_URL and FPAI_INNER_MODEL');
      return;
    }
    expect(Uri.parse(url).host, isIn(['localhost', '127.0.0.1', '::1']));
    final root = await Directory.systemTemp.createTemp('fpai_inner_');
    final paths = PathProviderPlatform.instance;
    final saved = HttpOverrides.current;
    HttpOverrides.global = null;
    PathProviderPlatform.instance = SandboxPathProvider(root.path);
    addTearDown(() async {
      HttpOverrides.global = saved;
      PathProviderPlatform.instance = paths;
      await root.delete(recursive: true);
    });
    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'journal_enabled': false,
      'import_llmerta_porch_memories': false,
    });
    final storage = StorageService();
    await storage.initialized;
    final settings = storage.realismSettings;
    await settings.setPreferTextEvals(!tools);
    await settings.setObjectivesEnabled(false);
    await settings.setPromiseLedgerEnabled(false);
    await settings.setPocketsEnabled(false);
    await settings.setPassageOfTimeDefault(false);
    await settings.setSceneGuestDetectionEnabled(false);
    await settings.setSceneSuggestionsEnabled(false);
    final failures = <String>[];
    final cases =
        Platform.environment['FPAI_INNER_CASES']?.split(',') ??
        ['standard', 'fused', 'ordinary', 'directed', 'repair', 'verification'];
    var index = 0;
    var changes = 0;
    for (final scenario in [
      for (final name in cases)
        ...switch (name) {
          'everyday' => everyday.keys,
          'mixed' => mixed.keys,
          _ => [name],
        },
    ]) {
      await settings.setPassageOfTimeDefault(scenario == 'timeJump');
      await settings.setTimeSkipBridgeEnabled(false);
      await storage.memorySettings.setGroupPresenceContextEnabled(
        scenario == 'crewAbsent',
      );
      final seeded = scenario == 'groupCarry';
      final group =
          scenario == 'groupArc' || seeded || scenario.startsWith('crew');
      final arc =
          scenario == 'soloArc' ||
          group ||
          everyday.containsKey(scenario) ||
          mixed.containsKey(scenario);
      List<List<String>>? reference;
      final resume = scenario == 'resume' || scenario == 'resumeFused';
      final established = resume || scenario.startsWith('judgeEstablished');
      final fused = arc || scenario == 'fused' || scenario.endsWith('Fused');
      await settings.setOneShotMode(fused ? OneShotMode.on : OneShotMode.off);
      List<String>? baseline;
      List<String>? baselineJudges;
      List<String>? baselineVerification;
      Object? baselineReading;
      for (final enabled in arc ? [true, false] : [false, true]) {
        final db = AppDatabase.forTesting();
        final trace = _Trace();
        final provider = OpenRouterService(apiUrl: url, modelName: model)
          ..httpClientFactory = trace.open;
        final chat =
            ChatService(
                KoboldService(storage),
                UserPersonaService(db),
                storage,
                WorldRepository(storage, db),
              )
              ..setDatabase(db)
              ..setCharacterRepository(CharacterRepository(db, storage))
              ..setGroupChatRepository(GroupChatRepository(storage, db))
              ..testLlmServiceOverride = provider;
        try {
          final card = CharacterCard(
            name: 'Partner',
            postHistoryInstructions: arc
                ? 'Reply briefly in character. Speak directly in one or two sentences, up to 35 words.'
                : '',
            description: 'A reserved partner who loves our Sunday mornings together. We have shared a home for five years.',
            personality: 'Encouraging and proud of my success. Afraid of distance but hides worry to let others celebrate.',
            firstMessage: 'Did you hear back about the job?',
            frontPorchExtensions: FrontPorchExtensions(
              realismEnabled: true,
              realismVerificationEnabled: scenario == 'verification' || resume,
              needsSimEnabled: arc ? false : null,
              afterglowEnabled: false,
              pocketsEnabled: false,
            ),
          );
          if (group) {
            await prepareCast(chat, db, storage);
          } else {
            await chat.setActiveCharacter(card);
          }
          chat.sessionGenSettings = ChatGenerationSettings(
            contextSize: arc ? 6144 : null,
            maxLength: arc ? 160 : 90,
            temperature: 0.1,
          );
          if (tools) chat.debugMarkEvalToolsSupported();
          if (scenario == 'repair') {
            chat.relationshipService.pendingTrustRepair = true;
          }
          expect(chat.realismEnabled, isTrue);
          expect(chat.debugOneShotActive, fused);
          await settings.setInnerLifeEnabled(enabled);
          if (arc) {
            void start() {
              trace.replied = false;
              trace.cueLabel = null;
              trace.judgeRequests.clear();
              trace.privatePlaceLanes.clear();
            }

            String? cue() => trace.cueLabel;

            final result = await followArc(
              chat,
              group,
              enabled,
              trace.attempts,
              start,
              cue,
              failures,
              scenario: scenario,
              privatePlaceLanes: trace.privatePlaceLanes,
              replyContains: trace.replyContains,
            );
            if (Platform.environment['FPAI_INNER_HISTORY'] == '1') {
              result.addAll(
                await checkHistory(chat, trace.attempts, start, cue, failures),
              );
            }
            if (reference != null &&
                jsonEncode(result) != jsonEncode(reference)) {
              failures.add(
                'Different provider attempts per turn for $scenario',
              );
            }
            reference = result;
            continue;
          }
          if (scenario == 'judgeReversal' || scenario == 'standardReversal') {
            chat.realism.mood.seed('pride', 'strong');
            chat.realism.registers.cause = 'Their success after years of work';
          }
          if (established) {
            chat.realism.mood.seed('blissful', 'moderate');
            chat.realism.registers.cause = 'A peaceful morning together';
            chat.realism.session.messages.addAll([
              ChatMessage(
                sender: 'User',
                isUser: true,
                text: 'We still have time to sit here.',
              ),
              ChatMessage(
                sender: card.name,
                isUser: false,
                text: 'We spent the whole day sailing.',
                metadata: {'is_dream': true},
              ),
            ]);
            if (resume) {
              await chat.flushPendingSaves();
              await chat.reloadCurrentSession();
              expect(chat.characterEmotion, 'blissful');
              expect(trace.attempts, isEmpty);
            }
          }
          if (scenario == 'judgeResolve') {
            chat.realism.mood.inner = InnerLife.read({
              'v': 1,
              'A': {
                'feeling': 'fear',
                'level': 2,
                'quiet': 0,
                'why': 'losing shared Sunday mornings',
                'share': 'private',
              },
            });
          }
          void flags() => trace.checking = chat.isVerifyingRealism;
          chat.addListener(flags);
          trace.watch.reset();
          if (scenario.startsWith('judge')) {
            chat.realism.turnTranscript = [
              ...chat.messages,
              ChatMessage(
                text: switch (scenario) {
                  'judgeEstablishedLocal' => _local,
                  _ when established => _move,
                  'judgeOrdinary' => _ordinary,
                  'judgeResolve' => 'I was offered the same job locally. No move! We can still spend Sunday mornings together.',
                  'judgeCare' => 'I am still furious with you for lying, but I spent the night at the hospital to make sure you were safe.',
                  _ => _mixed,
                },
                sender: 'User',
                isUser: true,
              ),
            ];
            if (fused) {
              await chat.realism.evals.evaluateOneShotCall();
            } else {
              await chat.realism.evals.evaluateEmotionalStateCall();
            }
            chat.realism.turnTranscript = null;
            expect(chat.characterEmotion, isNotEmpty);
          } else if (scenario == 'directed') {
            final raw = await chat.realism.afterglowDesire.eval.detect(
              charName: card.name,
              userName: 'Director',
              dossier: card.description,
              preferences: '',
              recent: 'Other: $_mixed',
              arousalLevel: 0,
              refractoryMinutesLeft: 0,
              clockRunning: false,
              refractorySoft: false,
              warmthTailMinutes: 0,
              heatEnabled: false,
              scoreDesire: false,
            );
            expect(raw, isNotNull);
            expect(raw, isNot(contains('"inner"')));
          } else {
            await chat.sendMessage(
              resume
                  ? _move
                  : scenario == 'ordinary'
                  ? _ordinary
                  : _mixed,
            );
            while (chat.isTurnBusy) {
              await Future<void>.delayed(const Duration(milliseconds: 30));
            }
            trace.background = true;
            await Future<void>.delayed(const Duration(milliseconds: 250));
            expect(chat.messages.last.isUser, isFalse);
            expect(chat.messages.last.displayText.trim(), isNotEmpty);
          }
          chat.removeListener(flags);
          if (established) {
            final news = scenario == 'judgeEstablishedLocal' ? _local : _move;
            expect(
              trace.judgeRequests.any(
                (s) => s.contains('the whole day sailing'),
              ),
              isFalse,
              reason: 'Dream dialogue leaked into an evaluation',
            );
            expect(trace.judgeRequests.any((s) => s.contains(news)), isTrue);
          }
          if (resume) {
            final count = trace.attempts.length;
            final stamp = chat.messages.last.activeMetadata?['realism_state'];
            final saved = InnerLife.read(stamp?[innerLifeKey]);
            expect(saved.encoded, chat.realism.mood.inner.encoded);
            if (trace.sentCue) {
              expect(
                saved.feelings.map((f) => f.label),
                contains(trace.cueLabel),
              );
            }
            await chat.flushPendingSaves();
            await chat.reloadCurrentSession();
            expect(chat.realism.mood.inner.encoded, saved.encoded);
            await settings.setShowInnerFeelings(true);
            final lines = chat.realism.mood.visibleFeelings(null);
            if (enabled) {
              expect(lines, hasLength(saved.feelings.length));
            } else {
              expect(lines, isNull);
            }
            await settings.setShowInnerFeelings(false);
            expect(trace.attempts, hasLength(count));
          }
          final edits = chat.realism.mood.inner.feelings;
          final reading = (
            chat.characterEmotion,
            chat.emotionIntensity,
            chat.emotionCause,
            chat.relationshipService.affectionScore,
            chat.relationshipService.activeTrustLevel,
          );
          if (!enabled) {
            baselineJudges = trace.judgeRequests..sort();
            baselineVerification = trace.verificationRequests..sort();
            baselineReading = reading;
          } else {
            if (jsonEncode(trace.judgeRequests..sort()) !=
                jsonEncode(baselineJudges)) {
              failures.add('Judge inputs changed for $scenario');
            }
            if (baselineReading != reading) {
              failures.add('Primary reading differed for $scenario');
            }
            if (scenario == 'judgeResolve' && edits.isNotEmpty) {
              failures.add('Concern persisted');
            }
          }
          if (scenario == 'ordinary' ||
              scenario == 'judgeOrdinary' ||
              scenario == 'judgeEstablishedLocal') {
            if (edits.isNotEmpty) {
              failures.add(
                'Unexpected secondary feeling in ordinary conversation',
              );
            }
          } else if (enabled &&
              scenario != 'directed' &&
              scenario != 'judgeResolve') {
            changes += edits.length;
          }
          print(
            'INNER ${jsonEncode({
              'turn': ++index,
              'case': scenario,
              'on': enabled,
              'calls': trace.attempts,
              if (enabled && scenario == 'verification') 'verificationBytesEqual': jsonEncode(trace.verificationRequests..sort()) == jsonEncode(baselineVerification),
              'chars': trace.sizes,
              'replyHeadersMs': trace.firstReplyMs,
              'mood': chat.characterEmotion,
              if (Platform.environment['FPAI_INNER_DIAG'] == '1') 'cause': reading.$3,
              'sentCue': trace.sentCue,
              'bond': reading.$4,
              'trust': reading.$5,
              'secondary': [for (final f in edits) f.label],
            })}',
          );
          if (!enabled && trace.sentCue) {
            failures.add('Cue leaked into baseline');
          }
          if (enabled && scenario == 'standardReversal' && !trace.sentCue) {
            failures.add('No secondary cue reached the reply');
          }
          expect(trace.attempts, isNotEmpty);
          if (scenario != 'directed') {
            expect(chat.characterEmotion, isNotEmpty);
            expect(chat.emotionIntensity, isNotEmpty);
          }
          final target = scenario == 'directed'
              ? 'report_desire'
              : fused
              ? 'report_realism'
              : 'report_emotional_state';
          if (!trace.attempts.contains('${tools ? "tools" : "text"}/$target')) {
            failures.add('Missing expected $target transport for $scenario');
          }
          if (trace.attempts.where((a) => a.endsWith('/$target')).length != 1) {
            failures.add('Expected a single $target in $scenario');
          }
          if (trace.attempts.any((a) => a.split('/').length > 2)) {
            failures.add('HTTP error in $scenario');
          }
          final calls = trace.attempts.toList()..sort();
          if (!enabled) {
            baseline = calls;
          } else if (jsonEncode(calls) != jsonEncode(baseline)) {
            failures.add('$scenario $baseline -> $calls');
          }
        } finally {
          await disposeChatThenCloseDb(chat, db);
          provider.dispose();
          trace.close();
        }
      }
    }
    expect(failures, isEmpty);
    if (cases.any((c) => ['judge', 'judgeCare'].contains(c))) {
      expect(
        changes,
        greaterThan(0),
        reason:
            'Expected a grounded secondary feeling in at least one mixed case.',
      );
    }
  }, timeout: const Timeout(Duration(hours: 4)));
}
