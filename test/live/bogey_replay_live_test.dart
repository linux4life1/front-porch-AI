// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Replays a real chat's bogey turns against a COPY of the live library, with
// a real model, and prints what each turn wrote. Local proof, never CI: the
// data is the maintainer's own chat. Skips unless the paths and key are set.
//
//   $env:FPAI_LIVE_DB="C:\Users\...\front_porch.db"
//   $env:FPAI_LIVE_API_URL="https://nano-gpt.com/api/v1"
//   $env:FPAI_LIVE_API_KEY="<key>"
//   $env:FPAI_LIVE_MODEL="z-ai/glm-5.3:thinking"
//   flutter test --tags live test/live/bogey_replay_live_test.dart
//
// The live file is only read; every write lands in a temp copy. The bogey row
// itself is restored from the 22:11 backup's state, because the live row was
// deleted (2026-11-29).

@Tags(['live'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/growth_boons_bogies.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The real chat this replay is about.
const _sessionId = '1780358819523';
const _ownerId = 'Nora_1780304424982';
const _cardId = '9d1d34e5-eea7-4513-bf96-ee7c75af267b';
const _bogeyId = 'replay-bogey';
const _flaw = 'is very inexperienced in sexual acts';
const _boon = 'Knows all sexual positions and activites';

/// How many of the chat's user turns to replay, newest first.
const _turns = 6;

String? _env(String key) {
  final v = Platform.environment[key]?.trim();
  return (v == null || v.isEmpty) ? null : v;
}

/// flutter_test stubs HttpClient to 400; this restores the real client.
class _RealHttpOverrides extends HttpOverrides {}

void _mockPathProvider() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return Directory.systemTemp.createTempSync('fpai_replay_').path;
        }
        return null;
      });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _mockPathProvider();
  final saved = HttpOverrides.current;
  setUp(() => HttpOverrides.global = _RealHttpOverrides());
  tearDown(() => HttpOverrides.global = saved);

  final liveDb = _env('FPAI_LIVE_DB');
  final apiUrl = _env('FPAI_LIVE_API_URL');
  final model = _env('FPAI_LIVE_MODEL');
  final key = _env('FPAI_LIVE_API_KEY') ?? '';
  final ready = liveDb != null && apiUrl != null && model != null;

  test('replay the live turns and print every write', () async {
    if (!ready) {
      markTestSkipped('FPAI_LIVE_DB / FPAI_LIVE_API_URL / FPAI_LIVE_MODEL');
      return;
    }
    SharedPreferences.setMockInitialValues({
      'update_auto_check': false,
      'realism_default': true,
    });

    final dir = Directory.systemTemp.createTempSync('fpai_replay_');
    final copy = File('${dir.path}/replay.db');
    File(liveDb).copySync(copy.path);

    // Probe: the eval lane's exact GenerationParams against the live model,
    // so a transport rejection is caught here instead of looking like a
    // silent judge miss.
    final probe = OpenRouterService(
      apiUrl: apiUrl,
      apiKey: key,
      modelName: model,
    );
    Future<String> probeWith(String name, GenerationParams p) async {
      try {
        final text = await probe.generateStream(p).join();
        // ignore: avoid_print
        print('probe $name → ok (${text.length} chars)');
        return 'ok';
      } catch (e) {
        // ignore: avoid_print
        print('probe $name → $e');
        return '$e';
      }
    }

    await probeWith(
      '1-minimal',
      GenerationParams(prompt: 'Reply with ONLY {"ok":true}', maxLength: 200),
    );
    await probeWith(
      '2-reasoning-off',
      GenerationParams(
        prompt: 'Reply with ONLY {"ok":true}',
        maxLength: 200,
        reasoningEnabled: false,
        reasoningMaxTokens: 0,
        salvageReasoning: true,
      ),
    );
    await probeWith(
      '3-samplers',
      GenerationParams(
        prompt: 'Reply with ONLY {"ok":true}',
        maxLength: 200,
        temperature: 0.1,
        repeatPenalty: 1.0,
        topP: 0.5,
      ),
    );
    await probeWith(
      '4-full',
      GenerationParams(
        prompt: 'Reply with ONLY {"ok":true}',
        maxLength: 200,
        minLength: 0,
        temperature: 0.1,
        repeatPenalty: 1.0,
        topP: 0.5,
        xtcProbability: 0.0,
        reasoningEnabled: false,
        reasoningMaxTokens: 0,
        salvageReasoning: true,
        stopSequences: const [],
      ),
    );
    await probeWith(
      '5-maxlen',
      GenerationParams(
        prompt: 'Reply with ONLY {"ok":true}',
        maxLength: 20000,
        minLength: 0,
        temperature: 0.1,
        repeatPenalty: 1.0,
        topP: 0.5,
        xtcProbability: 0.0,
        reasoningEnabled: false,
        reasoningMaxTokens: 0,
        salvageReasoning: true,
        stopSequences: const [],
      ),
    );
    // ignore: avoid_print
    print('copy: ${copy.path} (${(copy.lengthSync() / 1e9).toStringAsFixed(2)} GB)');

    final db = AppDatabase.forReunification(copy);
    final storage = StorageService();
    await storage.initialized;
    await storage.memorySettings.setCharacterEvolutionEnabled(true);
    await storage.memorySettings.setBoonsBogiesEnabled(true);
    await storage.memorySettings.setBogeyRollsEnabled(true);
    await storage.realismSettings.setOneShotMode(OneShotMode.off);

    // Restore the deleted row at the state the 22:11 backup recorded.
    final stamp = DateTime(2026, 11, 28, 21, 43, 31);
    await db.insertGrowthRing(
      GrowthRingsCompanion.insert(
        id: _bogeyId,
        sessionId: _sessionId,
        characterId: _ownerId,
        content: _flaw,
        category: const Value('bogey'),
        strength: const Value(0.6),
        pinned: const Value(true),
        createdAt: Value(stamp),
        lastReinforcedAt: Value(stamp),
        updatedAt: Value(DateTime(2026, 11, 28, 22, 8, 27)),
        metadata: Value(
          jsonEncode({
            'bb': {
              'kind': 'bogey',
              'seeded': true,
              'linkedBoon': _boon,
            },
          }),
        ),
        advanceCount: const Value(6),
        bogeyPressure: const Value(25),
        bogeyCooldown: const Value(2),
      ),
    );

    final repo = CharacterRepository(db, storage);
    await repo.whenLoaded;
    final chat = ChatService(
      KoboldService(storage),
      UserPersonaService(db),
      storage,
      WorldRepository(storage, db),
    )
      ..setDatabase(db)
      ..setCharacterRepository(repo)
      ..testLlmServiceOverride = OpenRouterService(
        apiUrl: apiUrl,
        apiKey: key,
        modelName: model,
      );

    final card = await repo.getCharacterCardById(_cardId);
    expect(card, isNotNull, reason: 'Nora must be in the copied library');
    await chat.setActiveCharacter(card!);
    await chat.sessionStore.loader.loadSession(_sessionId);
    for (var i = 0; i < 60 && chat.isLoadingSession; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await chat.realism.growthDesk.refreshCache();

    // The live message list is the object the judges read; truncate it per
    // turn so each beat sees the window the turn really had.
    final live = chat.realism.growthDesk.messages;
    final all = List<ChatMessage>.of(live);
    final userAt = [
      for (var i = 0; i < all.length; i++)
        if (all[i].isUser) i,
    ];
    final replay = userAt.length <= _turns
        ? userAt
        : userAt.sublist(userAt.length - _turns);

    Future<GrowthRingData?> bogey() async {
      final rings = await db.getGrowthRings(_sessionId, _ownerId);
      for (final r in rings) {
        if (r.id == _bogeyId) return r;
      }
      return null;
    }

    Future<int> moments() async => (await (db.select(
      db.growthMoments,
    )..where((g) => g.sessionId.equals(_sessionId))).get()).length;

    // ignore: avoid_print
    print(
      '\n turn  scene                                      staged  carried  '
      'adv  press  run  quiet',
    );

    for (final idx in replay) {
      live
        ..clear()
        ..addAll(all.sublist(0, idx + 1));
      final text = all[idx].text.replaceAll('\n', ' ');
      // The send path's order: owe the roll first, then the judge writes the
      // scene read. oweRoll clears it, so the reverse order gates everything.
      chat.controlsDoor.bogeys
        ..oweRoll(_ownerId)
        ..noteSceneRead('moderate');
      final staged = await chat.controlsDoor.bogeys.settleOwed(_ownerId);
      // Build the reply's growth block exactly as the prompt does: that is
      // what marks the parked beat delivered, and the next turn's judge
      // reads `delivered` to know the previous reply carried it.
      final injected = chat.realism.growthDesk.effectivePersonality(card);
      final ring = await bogey();
      if (ring == null) {
        // ignore: avoid_print
        print('${(idx + 1).toString().padLeft(5)}  '
            '${text.substring(0, text.length.clamp(0, 40)).padRight(40)}  '
            'ROW GONE');
        continue;
      }
      // ignore: avoid_print
      print(
        '${(idx + 1).toString().padLeft(5)}  '
        '${text.substring(0, text.length.clamp(0, 40)).padRight(40)}  '
        '${(staged == null ? '—' : 'yes').padLeft(6)}  '
        '${(injected.contains('[SCENE NOTE') ? 'carried' : '—').padLeft(7)}  '
        '${'${ring.advanceCount}'.padLeft(3)}  '
        '${'${ring.bogeyPressure}'.padLeft(5)}  '
        '${'${BoonsBogies.falterRunOf(ring)}'.padLeft(3)}  '
        '${BoonsBogies.isQuietOf(ring)}',
      );
    }

    final finalRing = await bogey();
    expect(finalRing, isNotNull, reason: 'the replay must never lose the row');
    // ignore: avoid_print
    print(
      '\nafter ${replay.length} turns: advance ${finalRing!.advanceCount}, '
      'pressure ${finalRing.bogeyPressure}, '
      'run ${BoonsBogies.falterRunOf(finalRing)}, '
      'quiet ${BoonsBogies.isQuietOf(finalRing)}, '
      'moments ${await moments()}\n',
    );

    // Removal now asks first: a delete must leave a moment and keep the row.
    live
      ..clear()
      ..addAll(all);
    await chat.deleteGrowthRing(_bogeyId, caller: 'replay-proof');
    final afterDelete = await bogey();
    final momentCount = await moments();
    final rows = await (db.select(
      db.growthMoments,
    )..where((g) => g.sessionId.equals(_sessionId))).get();
    // ignore: avoid_print
    print(
      'delete routed through a moment: row kept=${afterDelete != null}, '
      'moments=$momentCount '
      '${rows.map((m) => '${m.kind}/${m.status}').join(', ')}\n',
    );
    expect(afterDelete, isNotNull);
    expect(momentCount, greaterThan(0));

    chat.dispose();
    await db.close();
  }, timeout: const Timeout(Duration(minutes: 20)));
}
