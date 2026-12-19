// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:front_porch_ai/database/character_voice_receipts.dart';

import 'package:front_porch_ai/services/tts/voice_creation/cast_voice_save.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_draft_pool.dart';
import 'package:front_porch_ai/services/tts/zonos_engine.dart';
import 'package:front_porch_ai/services/tts/zonos_voice_catalog.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/chat/scenario_speech.dart';
import 'package:front_porch_ai/services/chat/scenario_turn.dart';
import 'package:front_porch_ai/services/tts_playback/cast_playback.dart';

import 'package:front_porch_ai/models/zonos_accent.dart';

import '../../helpers/reprocess_needs_harness.dart';

class _SpeechLog extends TtsService {
  _SpeechLog(StorageService storage) : super(storage, VoiceManager(storage));
  final calls = <List<SpeechPart>>[];
  @override
  Future<void> speakCast(
    List<SpeechPart> parts, {
    required String messageId,
    String? narrator,
    ZonosAccent? accent,
    required bool Function() isCurrent,
  }) async {
    if (isCurrent()) calls.add(parts);
  }
}

const opening = 'The station clock strikes. “Last train,” calls Cap. “Wait!”';
const voices = ['af_bella', 'am_adam', 'af_heart'];
const cast = ScenarioCast(roles: [VoiceRole('a', 'Captain', 'Cap', 'af_bella'), VoiceRole('b', 'Owen', '', 'am_adam')]);

ScenarioCast preset() {
  final key = planScenarioSpeech(opening, cast, available: voices).dialogue.last.key;
  return ScenarioCast(roles: cast.roles, opening: {key: 'b'});
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupReprocessPathProviderMock();

  test('authored PNG round trip holds references, roles and opening choices', () async {
    final root = await Directory.systemTemp.createTemp('scenario_cast');
    addTearDown(() => root.delete(recursive: true));
    final card = CharacterCard(name: 'Platform', firstMessage: opening)
      ..setScenarioCard(true, 'Wait.')
      ..voiceCast = preset();
    final path = '${root.path}/station.png';
    final codec = V2CardService();
    await codec.saveCardAsPng(card, path, null);
    final copy = await codec.readCard(path);
    expect(copy!.voiceCast.toJson(), preset().toJson());
    expect(copy.firstMessage, opening);
    expect(copy.facilitationRules, 'Wait.');
  });

  test('invalid or oversized saved casts never partially load', () {
    for (final roles in [
      [null],
      List.filled(33, cast.roles.first.toJson()),
      [
        cast.roles.first.toJson(),
        {...cast.roles.last.toJson(), 'aliases': ' cap '},
      ],
    ]) {
      final data = {...cast.toJson(), 'roles': roles};
      expect(() => ScenarioCast.parse(data), throwsFormatException);
      expect(ScenarioCardSnapshot.fromJson({'version': 1, 'cast': data})!.cast.empty, isTrue);
    }
  });

  test('labels, names in narration, conflicting cues, missing and ambiguous voices', () {
    const line = 'Owen opened the door. “Yes.” Captain said, “Go,” said Owen.\nCap: Time to go.';
    final plan = planScenarioSpeech(line, cast, available: voices, narrator: 'host');
    expect(plan.parts, [
      (text: 'Owen opened the door. “Yes.” Captain said, “Go,” said Owen.\nCap: ', voice: 'host'),
      (text: 'Time to go.', voice: 'af_bella'),
    ]);
    expect(planScenarioSpeech(line, cast, available: []).parts.single.text, line);
    const guest = 'Mara: Hello!';
    final mara = CharacterCard(name: 'Mara', ttsVoice: 'af_heart');
    expect(planScenarioSpeech(guest, cast, available: voices, present: [mara]).parts.last.voice, 'af_heart');
    expect(planScenarioSpeech(guest, cast, available: voices, present: [mara, mara]).parts.single.voice, isNull);
    expect(planScenarioSpeech(guest, const ScenarioCast(), available: voices, present: [mara]).parts.single.text, guest);
  });

  test('the same new speaker in all discovery modes', () {
    const line = '“First,” said Mara.\nMara: Again.';
    ScenarioSpeech speech(String mode) => planScenarioSpeech(
      line,
      ScenarioCast(mode: mode),
      available: voices,
      narrator: 'af_heart',
    );
    expect(speech('narrator').parts.single, (text: line, voice: 'af_heart'));
    expect(speech('suggest').suggestions, ['Mara']);
    final automatic = speech('auto');
    expect(automatic.cast.roles.single.voice, 'af_bella');
    expect(automatic.parts.where((p) => p.voice == 'af_bella').map((p) => p.text), ['“First,”', 'Again.']);
  });

  group('chat storage', () {
    late ReprocessHarness h;
    late CharacterCard card;
    ScenarioTurn turn() => ScenarioTurn(h.chat.sessionStore, h.chat.messages.last, h.chat.sceneGuestCards);
    setUp(() async {
      h = ReprocessHarness();
      addTearDown(h.dispose);
      await h.boot();
      card = CharacterCard(name: 'Night Depot', firstMessage: opening, scenario: 'A station.')
        ..setScenarioCard(true, 'Keep the time.')
        ..voiceCast = preset();
      await h.repo.addCharacter(card);
      await h.chat.setActiveCharacter(card);
    });

    test('greeting playback matches browser. Independent same-card sessions pin defaults, correct and reset', () async {
      final first = turn(), session = h.chat.currentSessionId!;
      expect(first.plan(voices).parts, [
        (text: 'The station clock strikes. ', voice: null),
        (text: '“Last train,”', voice: 'af_bella'),
        (text: ' calls Cap. ', voice: null),
        (text: '“Wait!”', voice: 'am_adam'),
      ]);
      final key = first.plan(voices).dialogue.first.key;
      final baseline = first.baseline;
      await first.apply(baseline, first.cast, {key: 'b'}, voices);
      await expectLater(first.apply(baseline, null, {}, voices), throwsStateError);
      expect(first.plan(voices).parts[1].voice, 'am_adam');
      expect(first.snapshot!.guidance, 'Facilitation rules: Keep the time.');
      expect(first.message.text, opening);
      expect(card.voiceCast.toJson(), preset().toJson());
      card.voiceCast = const ScenarioCast(mode: 'narrator');
      await h.chat.startNewChat();
      final second = h.chat.currentSessionId!;
      expect(first.current, isFalse);
      expect(turn().cast.mode, 'narrator');
      await h.chat.loadSession(session);
      expect(turn().plan(voices).parts[1].voice, 'am_adam');
      await turn().apply(turn().baseline, null, {}, voices);
      expect(turn().plan(voices).parts[1].voice, 'af_bella');
      await h.chat.loadSession(second);
      expect(turn().cast.mode, 'narrator');
    });

    test('correct a saved reply, regenerate, reopen earlier swipe, Continue and edit', () async {
      final transport = RecordingLlm()..mouth = 'A bell. “Hurry!”';
      h.chat.testLlmServiceOverride = transport;
      await h.chat.sendMessage('Which train?');
      await h.settleTurn();
      final reply = turn(), session = h.chat.currentSessionId!, author = turn().message.sender;
      final key = reply.plan(voices).dialogue.single.key;
      await reply.apply(reply.baseline, reply.cast, {key: 'b'}, voices);
      expect(reply.message.sender, author);
      expect(reply.message.text, 'A bell. “Hurry!”');
      transport.mouth = 'A bell. “Again!”';
      await h.chat.regenerateLastMessage();
      await h.settleTurn();
      expect(reply.current, isFalse);
      expect(turn().plan(voices).parts.single.voice, isNull);
      await h.chat.startNewChat();
      await h.chat.loadSession(session);
      final index = h.chat.messages.length - 1;
      await h.chat.swipeMessage(index, -1);
      expect(turn().plan(voices).parts.last.voice, 'am_adam');
      transport.mouth = '“Run,” says Cap.';
      await h.chat.continueGeneration();
      await h.settleTurn();
      expect(turn().plan(voices).parts.where((p) => p.voice != null).map((p) => p.voice), ['am_adam', 'af_bella']);
      final before = turn();
      h.chat.editMessage(index, 'A bell. “Quiet!”');
      expect(before.current, isFalse);
      expect(turn().plan(voices).parts.single.voice, isNull);
      await h.chat.sessionStore.save();
      await h.chat.deleteMessage(index);
      expect(before.current, isFalse);
    });

    test('a cast voice is published once on acceptance, even on retry', () async {
      final pool = VoiceDraftPool();
      final renderer = ZonosEngine(
        h.storage,
        isVoiceReferenced: h.db.hasCommittedCharacterVoice,
        isVoiceCommitted: h.db.hasCommittedCharacterVoice,
        reserveVoiceActivation: h.db.reserveCharacterVoiceActivation,
        releaseVoiceActivation: h.db.releaseCharacterVoiceActivation,
      );
      var playing = true;
      final creator = VoiceCreation(
        modelDirectory: () => h.storage.modelsDir,
        renderer: renderer,
        liveSpeech: () => playing,
        onChanged: () {},
        drafts: pool,
        saveDatabase: () => h.db,
      );
      addTearDown(creator.shutdown);
      await creator.refresh();
      final wave = zonosWavHeader(48000, 24000, dataSize: 48000);
      for (var i = 44; i < wave.lengthInBytes; i += 2) {
        wave.setInt16(i, i % 4 == 0 ? 800 : -800, Endian.little);
      }
      final draft = pool.open('desktop', 'design', create: true);
      draft.takes['take'] = VoiceTake(VoiceDesigner.qwen, readZonosReference(wave.buffer.asUint8List()), 1)..embedding = Uint8List(768);
      final attempt = expectLater(
        creator.audition('desktop', 'design', 'take', null, preview: 'pending'),
        throwsA(isA<VoiceGenerationInterrupted>()),
      );
      expect(creator.operationStatus('desktop', 'design', 'pending'), 'queued');
      await creator.preempt();
      await attempt;
      playing = false;
      expect(await creator.library(), isEmpty);
      const choice = (draft: 'design', take: 'take', name: 'Stationmaster');
      final id = await creator.saveCastVoice('desktop', choice);
      expect(await creator.saveCastVoice('desktop', choice), id);
      expect((await creator.library()).single.id, id);
      expect(card.voiceCast.toJson(), preset().toJson());
    });

    test('corrupt choices fall back to visible narration and a deleted message cancels queued audio', () async {
      final first = turn();
      first.message.activeMetadata = {
        ...?first.message.activeMetadata,
        castChoicesKey: {'corrupt': 'a'},
      };
      expect(first.plan(voices).parts.single, (text: opening, voice: null));
      first.message.activeMetadata?.remove(castChoicesKey);
      final queue = CastPlayback();
      final started = Completer<void>(), stopped = Completer<void>();
      var spoken = 0;
      final run = queue.run(
        first.plan(voices).parts,
        current: () => first.current,
        stop: () async {
          if (started.isCompleted && !stopped.isCompleted) stopped.complete();
        },
        speak: (part, owned) async {
          spoken++;
          started.complete();
          await stopped.future;
        },
      );
      await started.future;
      await h.chat.deleteMessage(0);
      await run.timeout(const Duration(seconds: 3));
      expect(spoken, 1);
    });

    test('actual Scenario autoplay and replay share the visible plan', () async {
      final tts = _SpeechLog(h.storage);
      addTearDown(tts.dispose);
      h.chat.setTtsService(tts);
      await h.storage.ttsSettings.setTtsEnabled(true);
      await h.storage.ttsSettings.setTtsAutoPlay(true);
      h.chat.testLlmServiceOverride = RecordingLlm()..mouth = 'The bell rings. “Run!” said Cap.';
      await h.chat.sendMessage('What happens next?');
      await h.settleTurn();
      expect(tts.calls.single, [
        (text: 'The bell rings. ', voice: null),
        (text: '“Run!”', voice: 'af_bella'),
        (text: ' said Cap.', voice: null),
      ]);
      await turn().play(tts, 'replay');
      expect(tts.calls.last, tts.calls.first);
      expect(tts.calls, hasLength(2));
    });

    test('automatic speaker stays assigned even after voice order and chat change', () async {
      final auto = ScenarioCast(mode: 'auto', roles: cast.roles);
      await turn().apply(turn().baseline, auto, {}, voices);
      h.chat.testLlmServiceOverride = RecordingLlm()..mouth = 'Mara: Stay!';
      await h.chat.sendMessage('Who?');
      await h.settleTurn();
      final reply = turn();
      reply.rememberVoices(voices);
      await h.chat.sessionStore.save();
      final session = h.chat.currentSessionId!;
      await h.chat.startNewChat();
      await h.chat.loadSession(session);
      expect(turn().cast.roles.last.name, 'Mara');
      expect(turn().plan(['new', ...voices]).parts.last.voice, 'af_heart');
    });
  });

  test('speech waits for completion, preemption interrupts the second segment and ignores late completion', () async {
    final queue = CastPlayback();
    final calls = <String>[];
    final pending = <Completer<void>>[];
    Future<void> play(String name) => queue.run(
      [for (final v in voices) (text: name, voice: v)],
      current: () => true,
      stop: () async {},
      speak: (part, owned) {
        calls.add(part.text + part.voice!);
        final wait = Completer<void>();
        pending.add(wait);
        return wait.future;
      },
    );
    final first = play('old');
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['oldaf_bella']);
    pending.first.complete();
    await Future<void>.delayed(Duration.zero);
    expect(calls.last, 'oldam_adam');
    final next = play('new');
    await Future<void>.delayed(Duration.zero);
    pending[1].complete();
    await first;
    expect(calls, ['oldaf_bella', 'oldam_adam', 'newaf_bella']);
    queue.cancel();
    pending.last.complete();
    await next;
    expect(calls, hasLength(3));
  });
}
