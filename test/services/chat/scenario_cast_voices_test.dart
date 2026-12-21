// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:shelf/shelf.dart' as shelf;
import 'package:front_porch_ai/services/web/routes/voice_creation_routes.dart' show saveWithVoiceCreation;
import 'package:front_porch_ai/ui/dialogs/desktop_voice_selection.dart' show DesktopVoiceSelection;
import 'package:front_porch_ai/database/database.dart' show GroupsCompanion, GroupMembersCompanion;
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/services/tts_engine.dart';

import 'dart:io';
import 'dart:typed_data';

import 'package:front_porch_ai/services/web/facade/character/character_card_edits.dart';
import 'package:front_porch_ai/services/chat/cast_handoff.dart';
import 'package:front_porch_ai/services/web/facade/voice/cast_wire.dart';
import 'package:front_porch_ai/services/web/facade/chat/message_speech_ref.dart';
import 'package:front_porch_ai/services/chat/scenario_opening.dart';
import 'package:front_porch_ai/services/character_store/character_editor_write.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page/edit_character_draft.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page/edit_character_save.dart';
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
import 'package:front_porch_ai/services/tts_playback/tts_replay_cache.dart';
import 'package:front_porch_ai/services/tts_playback/tts_text.dart';

import 'package:front_porch_ai/models/zonos_accent.dart';

import '../../helpers/reprocess_needs_harness.dart';

// Exercise the production service and speaker up to the engine boundary.
// Returning no file keeps this deterministic on hosts without audio devices.
class _HeldEngine extends Fake implements TtsEngine {
  final calls = <SpeechPart>[];
  final started = Completer<void>();
  final release = Completer<void>();
  @override
  List<TtsVoiceInfo> get availableVoices => const [];
  @override
  Future<File?> generateAudio(String text, String voice, double speed, {void Function(double)? onProgress}) async {
    calls.add((text: text, voice: voice));
    if (calls.length == 2) {
      started.complete();
      await release.future;
    }
    return null;
  }
}

class _HeldService extends TtsService {
  _HeldService(StorageService storage) : super(storage, VoiceManager(storage));
  @override
  final _HeldEngine activeEngine = _HeldEngine();
}

class _SpeechLog extends TtsService {
  _SpeechLog(StorageService storage) : super(storage, VoiceManager(storage));
  List<TtsVoiceInfo>? catalog;
  @override
  List<TtsVoiceInfo> get activeVoices => catalog ?? super.activeVoices;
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

  test('Automatic advertises an available new voice without allocating it over a correction', () {
    const text = 'Mara: Hello!';
    final auto = ScenarioCast(mode: 'auto', roles: cast.roles);
    final actual = planScenarioSpeech(text, auto, available: voices);
    final key = actual.dialogue.single.key;
    final result = planScenarioSpeech(text, auto, available: voices, picks: {key: 'b'});
    expect(result.dialogue.single.automatic, 'Mara');
    expect(result.dialogue.single.automatic, actual.dialogue.single.automatic);
    expect(result.cast.roles, hasLength(2));
    expect(result.parts.last.voice, 'am_adam');
    expect(planScenarioSpeech(text, auto, available: voices.take(2), picks: {key: 'b'}).dialogue.single.automatic, isNull);
  });

  test('Automatic shows narration for filtered, unavailable and inactive voices', () async {
    final filters = TtsSettings();
    await filters.setTtsIgnoreAsterisks(true);
    for (final line in ['(OOC: “Wait!” said Cap.)', '*“Wait!” said Cap.*', '[OOC: “Wait!” said Cap.]']) {
      final plan = planScenarioSpeech(line, cast, available: voices, filters: filters);
      expect(plan.dialogue.single.automatic, isNull);
      expect(plan.parts.single, (text: line, voice: null));
    }
    expect(planScenarioSpeech('Cap: Wait!', cast, available: []).dialogue.single.automatic, isNull);
    final guest = CharacterCard(name: 'Mara', ttsVoice: 'af_heart');
    ScenarioSpeech read(ScenarioCast setup) => planScenarioSpeech('Mara: Hello!', setup, available: voices, present: [guest]);
    expect(read(const ScenarioCast()).dialogue.single.automatic, isNull);
    expect(read(cast).dialogue.single.automatic, 'Mara');
  });

  test('only audible dialogue can reserve a voice or suggest its speaker', () async {
    final filters = TtsSettings();
    await filters.setTtsIgnoreAsterisks(true);
    for (final skipped in ['*waves*', '[OOC: Stand by]', '(OOC: “Wait!”)', '🙂']) {
      final text = 'Mara: $skipped\nOwen: Hello!';
      final plan = planScenarioSpeech(
        text,
        const ScenarioCast(mode: 'auto'),
        available: ['one'],
        filters: filters,
      );
      expect(plan.parts.map((p) => p.text).join(), text);
      expect(plan.dialogue.first.automatic, isNull, reason: skipped);
      expect(plan.cast.roles.single.name, 'Owen');
      expect(plan.parts.last.voice, 'one');
      expect(
        planScenarioSpeech(
          text,
          const ScenarioCast(mode: 'suggest'),
          available: [],
          filters: filters,
        ).suggestions,
        ['Owen'],
      );
    }
  });

  test('a title is part of the speaker name and cannot hide a competing list', () {
    const titled = ScenarioCast(mode: 'auto', roles: [VoiceRole('doctor', 'Dr. Vale', '', 'af_bella')]);
    for (final cue in ['Dr. Vale, Cap and Owen.', 'Mr. Owen, Mara.', 'J. Vale and Owen.', 'Dr. Cap, Owen and Mara.']) {
      final result = planScenarioSpeech('“Wait,” said $cue', titled, available: voices);
      expect(result.parts.single.voice, isNull, reason: cue);
      expect(result.cast.roles, hasLength(1));
    }
    expect(planScenarioSpeech('“Wait,” said Dr. Vale.', const ScenarioCast(mode: 'suggest'), available: voices).suggestions, ['Dr. Vale']);
    expect(planScenarioSpeech('“Wait,” said Dr. Vale.', titled, available: voices).parts.first.voice, 'af_bella');
    expect(planScenarioSpeech('“Wait,” said Dr. Vale. Owen laughed.', titled, available: voices).parts.first.voice, 'af_bella');
  });

  test('leading cues start at sentence boundaries and never inside a title or list', () {
    for (final mode in ['fixed', 'suggest', 'auto']) {
      final setup = ScenarioCast(mode: mode, roles: cast.roles);
      for (final subject in [
        'Mara, Cap and Dr. Owen',
        'Mara, Cap and Mr. Owen',
        'Cap & J. Owen',
        'Mara and I. Owen',
        'Mara, Dr. Owen',
        'Mara or Dr. Owen',
      ]) {
        final text = '$subject said, “Wait.”';
        final spoken = planScenarioSpeech(text, setup, available: voices);
        expect(spoken.parts, [(text: text, voice: null)], reason: text);
        expect(spoken.cast.roles, hasLength(2));
        expect(spoken.suggestions, isEmpty);
      }
      for (final prior in ['The door opened.', 'So did I.', 'The clock struck twelve.', 'Night fell!', 'Who was there?', '“Yes.”']) {
        final text = '$prior Owen said, “Go.”';
        final spoken = planScenarioSpeech(text, setup, available: voices);
        expect(spoken.parts.last, (text: '“Go.”', voice: 'am_adam'), reason: text);
        expect(spoken.dialogue.last.name, 'Owen');
      }
      const titled = ScenarioCast(roles: [VoiceRole('dr', 'Dr. Owen', '', 'af_bella')]);
      for (final text in ['The door opened. Dr. Owen said, “Go.”', '“Go,” Dr. Owen said.', '“Go,” said Dr. Owen.']) {
        final result = planScenarioSpeech(text, titled, available: voices);
        expect(result.dialogue.single.name, 'Dr. Owen', reason: text);
        expect(result.parts.any((part) => part.voice == 'af_bella'), isTrue);
      }
    }
  });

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

    for (final member in [false, true]) {
      test('desktop cast corrections preserve concurrent prose and reject conflicting casts (private member: $member)', () async {
        final seed = detachedCharacterForEditorSave(card)..dbId = null;
        if (member) {
          await h.db.into(h.db.groups).insert(GroupsCompanion.insert(id: 'group', name: 'Harbor'));
          await h.db.into(h.db.groupMembers).insert(GroupMembersCompanion.insert(id: 'member', groupId: 'group', name: seed.name));
          await saveGroupMemberCard(h.db, seed..dbId = 'member');
        } else {
          seed.imagePath = '${h.storage.charactersDir.path}/scenario.png';
          await h.repo.saveNewCharacter(seed, null);
        }
        Future<CharacterCard> read() async {
          if (!member) return (await h.repo.getActiveCharacterCardById(seed.dbId!))!;
          return GroupMember.fromRow(await h.db.select(h.db.groupMembers).getSingle()).toCharacterCard(resolvedImagePath: '');
        }

        Future<void> save(CharacterCard changed, CharacterCard latest) =>
            member ? saveGroupMemberCard(h.db, changed, expected: latest.toJson()) : h.repo.updateCharacter(changed, expectedCard: latest);

        final opened = await read();
        final form = EditCharacterDraft(detachedCharacterForEditorSave(opened), porchLifeNeedsDefault: () => false);
        addTearDown(form.dispose);
        final key = opened.voiceCast.opening.keys.single;
        form.voiceCast = ScenarioCast(roles: cast.roles, opening: {key: 'a'});
        CharacterCard merged(CharacterCard current) {
          final local = detachedCharacterForEditorSave(opened);
          EditCharacterCardWriter(character: local, draft: form)
            ..writeFields()
            ..writeLorebook();
          mergeConcurrentCardEdits(opened, local, current);
          return local;
        }

        await save(detachedCharacterForEditorSave(opened)..description = 'Revised from the web.', opened);
        final latest = await read();
        final corrected = merged(latest);
        await save(corrected, latest);
        final saved = await read();
        expect(saved.description, 'Revised from the web.');
        expect(saved.voiceCast.opening[key], 'a');
        expect(opened.voiceCast.opening[key], 'b');
        expect(() => merged(detachedCharacterForEditorSave(latest)..voiceCast = ScenarioCast(roles: [cast.roles.last])), throwsStateError);
        expect(() => merged(detachedCharacterForEditorSave(latest)..firstMessage = 'A new greeting.'), throwsStateError);
        await expectLater(save(merged(latest), latest), throwsStateError);
        expect((await read()).voiceCast.opening[key], 'a');
      });
    }

    test('quoted-only discovery respects settings in chat, suggestions and the browser editor', () async {
      final tts = _SpeechLog(h.storage);
      addTearDown(tts.dispose);
      await h.storage.ttsSettings.setTtsNarrateQuotedOnly(true);
      const body = 'Mara: A silent aside.\nOwen: “Goodbye!”';
      h.chat.editMessage(0, body);
      const auto = ScenarioCast(mode: 'auto');
      final speaker = turn().plan(['one'], draft: auto);
      expect(speaker.cast.roles.single.name, 'Owen');
      expect(speaker.dialogue.first.automatic, isNull);
      await turn().apply(turn().baseline, const ScenarioCast(mode: 'suggest'), {}, []);
      expect(turn().suggestedName, 'Owen');
      final web = await castWire(h.chat, tts, {'text': body, 'cast': auto.toJson()});
      expect(ScenarioCast.read(web['cast']).roles.single.name, 'Owen');
    });

    test('whole-passage filters hold across voices on desktop and browser while the raw plan stays intact', () async {
      const text = 'Start. [OOC: “Secret!” said Cap.] (OOC: “Private!” said Owen.) *“Soft!” said Cap.* “Go!” said Owen. End.';
      final tts = _SpeechLog(h.storage);
      addTearDown(tts.dispose);
      h.chat.editMessage(0, text);
      await h.chat.sessionStore.save();
      final saved = turn();
      for (final engine in ['kokoro', 'zonos3']) {
        await h.storage.ttsSettings.setTtsEngine(engine);
        final roles = engine == 'kokoro' ? cast.roles : [const VoiceRole('a', 'Captain', 'Cap', 'wyatt'), const VoiceRole('b', 'Owen', '', 'savannah')];
        await saved.apply(saved.baseline, ScenarioCast(roles: roles), {}, tts.activeVoices.map((v) => v.id), tts: tts);
        for (final ignore in [true, false]) {
          await h.storage.ttsSettings.setTtsIgnoreAsterisks(ignore);
          await saved.play(tts, 'saved');
          final web = await castWire(h.chat, tts, {
            'speechRef': messageSpeechRef(h.chat.currentSessionId, saved.message),
            'action': 'play',
            'text': text,
          });
          final parts = tts.calls.last;
          expect(parts.map((p) => p.text).join(), text);
          expect(web['parts'], [
            for (final p in parts) {'text': p.text, 'voiceKey': p.voice},
          ]);
          final spoken = parts
              .map((p) => sanitizeTtsText(p.text, replaceCurlyQuotes: false, ignoreAsterisks: ignore, narrateQuotedOnly: false))
              .join(' ');
          expect(spoken, isNot(contains('Secret')));
          expect(spoken, isNot(contains('Private')));
          expect(spoken.contains('Soft'), !ignore);
          expect(spoken, contains('Go!'));
          if (ignore) {
            final quotes = parts.map((p) => sanitizeTtsText(p.text, replaceCurlyQuotes: true, ignoreAsterisks: true, narrateQuotedOnly: true));
            expect(quotes.where((s) => s.isNotEmpty), ['Go!']);
          }
          expect(parts.any((p) => p.text == '“Go!”' && p.voice == roles.last.voice), isTrue);
        }
      }
    });

    test('Continue respects corrected final labels across multiple appends, playback and reload', () async {
      final transport = RecordingLlm()..mouth = 'Cap: Wait!';
      h.chat.testLlmServiceOverride = transport;
      await h.chat.sendMessage('Which train?');
      await h.settleTurn();
      final message = turn();
      final key = message.plan(voices).dialogue.single.key;
      await message.apply(message.baseline, message.cast, {key: 'b'}, voices);
      final session = h.chat.currentSessionId!;
      transport.mouth = '“Run!” said Cap.';
      await h.chat.continueGeneration();
      await h.settleTurn();
      expect(turn().plan(voices).dialogue.map((d) => d.role), ['b', 'a']);
      transport.mouth = 'Owen: Here!';
      await h.chat.continueGeneration();
      await h.settleTurn();
      await h.chat.startNewChat();
      await h.chat.loadSession(session);
      final saved = turn(), plan = saved.plan(voices);
      expect(plan.dialogue.map((d) => d.role), ['b', 'a', 'b']);
      expect(plan.parts.map((p) => p.text).join(), saved.text);
      expect(saved.picks, {key: 'b'});
      final tts = _SpeechLog(h.storage);
      addTearDown(tts.dispose);
      await saved.play(tts, 'saved');
      expect(tts.calls.single.where((p) => voices.take(2).contains(p.voice)).map((p) => p.voice), ['am_adam', 'af_bella', 'am_adam']);
      final web = await castWire(h.chat, tts, {'speechRef': messageSpeechRef(session, saved.message), 'action': 'play', 'text': saved.text});
      expect(web['parts'], saved.plan(voices, tts: tts).toJson()['parts']);
      final cuts = saved.message.activeMetadata![castBreaksKey] as List;
      expect(cuts, hasLength(2));
      final malformed = planScenarioSpeech(saved.text, saved.cast, available: voices, breaks: cuts.reversed.toList(), narrator: 'host');
      expect(malformed.parts.single, (text: saved.text, voice: 'host'));
      expect(malformed.dialogue, isEmpty);
      h.chat.editMessage(h.chat.messages.length - 1, 'Owen: Wait!');
      await h.chat.sessionStore.save();
      expect(turn().plan(voices).dialogue.single.name, 'Owen');
      expect(turn().picks, isEmpty);
    });

    test('Kokoro narration uses the same configured or default voice in editor, browser and desktop cast plans', () async {
      final tts = _SpeechLog(h.storage);
      addTearDown(tts.dispose);
      final current = turn();
      for (final setting in ['', 'af_sarah']) {
        await h.storage.ttsSettings.setTtsVoiceModel(setting);
        final expected = setting.isEmpty ? 'af_heart' : setting;
        final wire = await castWire(h.chat, tts, {'text': opening, 'cast': preset().toJson()});
        expect((wire['parts'] as List).first['voiceKey'], expected);
        await current.play(tts, 'cast');
        expect(tts.calls.last.first.voice, expected);
        expect(tts.calls.last[1].voice, 'af_bella');
        final web = await castWire(h.chat, tts, {
          'speechRef': messageSpeechRef(h.chat.currentSessionId, current.message),
          'action': 'play',
          'text': opening,
        });
        expect((web['parts'] as List).first['voiceKey'], expected);
        expect(web['parts'], [
          {'text': 'The station clock strikes. ', 'voiceKey': expected},
          {'text': '“Last train,”', 'voiceKey': 'af_bella'},
          {'text': ' calls Cap. ', 'voiceKey': expected},
          {'text': '“Wait!”', 'voiceKey': 'am_adam'},
        ]);
        expect(web['parts'], [
          for (final part in tts.calls.last) {'text': part.text, 'voiceKey': part.voice},
        ]);
      }
    });

    test('cache replaces a completed segment even on the same message and leaves only the current file', () async {
      final dir = await Directory.systemTemp.createTemp('cast_wavs_');
      addTearDown(() => dir.delete(recursive: true));
      final cache = TtsReplayCache();
      final first = await File('${dir.path}/one.wav').create();
      final next = await File('${dir.path}/two.wav').create();
      Future<void> store(File file) => cache.store(file, messageId: 'same', textHash: file.path.hashCode, voice: 'one', engine: 'kokoro', speed: 1);
      await store(first);
      await store(next);
      await store(File(next.path));
      expect(await first.exists(), isFalse);
      expect(await next.exists(), isTrue);
      expect(cache.hit(messageId: 'same', textHash: next.path.hashCode, voice: 'one', engine: 'kokoro', speed: 1)?.path, next.path);
      cache.clear();
      expect(await next.exists(), isFalse);
    });

    test('opening corrections survive macro labels, inserted speech and repeated lines', () async {
      card.firstMessage = '{{char}}: Hello!\n{{description}}\n“Wait, {{user}}!”\n“Wait, {{user}}!”';
      card.description = '“Hurry!”';
      final scenario = ScenarioCardSnapshot.fromCard(card)!;
      ScenarioOpening expanded(String name) => ScenarioOpening(card.firstMessage, scenario, card.name, name);
      final author = expanded('Jo');
      final lines = planScenarioSpeech(author.text, cast, available: voices).dialogue;
      expect(lines, hasLength(4));
      final picks = {lines.first.key: 'a', lines[1].key: 'b', lines.last.key: 'b'};
      card.voiceCast = author.forCard(ScenarioCast(roles: cast.roles, opening: picks));
      pruneCastOpening(card);
      expect(expanded('Jo').forChat(card.voiceCast).opening, picks);
      final tts = _SpeechLog(h.storage);
      addTearDown(tts.dispose);
      final preview = await castWire(h.chat, tts, {
        'text': card.firstMessage,
        'name': card.name,
        'description': card.description,
        'cast': card.voiceCast.toJson(),
      });
      final webLines = preview['dialogue'] as List;
      expect(webLines.map((line) => line['role']), ['a', 'b', '', 'b']);
      expect(webLines.last['key'], card.voiceCast.opening.keys.last);
      final reader = expanded('Constance Winter');
      final reply = planScenarioSpeech(reader.text, cast, available: voices, picks: reader.forChat(card.voiceCast).opening);
      expect(reply.dialogue.map((q) => q.role), ['a', 'b', '', 'b']);
      await h.chat.startNewChat();
      expect(turn().plan(voices).dialogue.map((q) => q.role), ['a', 'b', '', 'b']);
    });

    test('competing speakers stay with the narrator in every mode', () {
      for (final mode in ['auto', 'suggest', 'fixed']) {
        for (final text in [
          '“Wait,” said Cap or Owen.',
          '“Wait,” said Mara or Owen.',
          '“Wait,” said Mara and Owen.',
          '“Wait,” said Mara / Owen.',
          '“Wait,” said Cap, or Owen.',
          '“Wait,” said Cap, Owen and Mara.',
          '“Wait,” said Mara, Owen, and Cap.',
          '“Wait,” said Mara, Owen.',
          '“Wait,” said Cap & Owen.',
          '“Wait,” said Cap + Owen.',
          '“Wait,” said Cap, Owen, or someone else.',
          'Mara Or Owen said, “Wait.”',
          'Mara Or Owen: Wait!',
          'Mara or Owen said, “Wait.”',
        ]) {
          final speech = planScenarioSpeech(
            text,
            ScenarioCast(roles: cast.roles, mode: mode),
            available: voices,
          );
          expect(speech.parts.single, (text: text, voice: null), reason: text);
          expect(speech.suggestions, isEmpty);
          expect(speech.cast.roles, hasLength(2));
        }
      }
    });

    test('auto reserves the effective ZONOS3 narrator in previews, post-generation and after reload', () async {
      await h.storage.ttsSettings.setTtsEngine('zonos3');
      await h.storage.ttsSettings.setTtsVoiceModel('');
      final tts = _SpeechLog(h.storage);
      addTearDown(tts.dispose);
      h.chat.setTtsService(tts);
      const auto = ScenarioCast(mode: 'auto');
      Future<String?> preview() async {
        final result = await castWire(h.chat, tts, {'text': 'Mara: Stay!', 'cast': auto.toJson()});
        return (result['parts'] as List).last['voiceKey'];
      }

      expect(await preview(), 'wyatt');
      await h.storage.ttsSettings.setTtsVoiceModel('wyatt');
      expect(await preview(), 'savannah');
      await h.storage.ttsSettings.setTtsVoiceModel('');
      card.firstMessage = 'A bell rings.';
      card.voiceCast = auto;
      await h.chat.startNewChat();
      h.chat.testLlmServiceOverride = RecordingLlm()..mouth = 'Mara: Stay!';
      await h.chat.sendMessage('Who?');
      await h.settleTurn();
      expect(turn().cast.roles.single.voice, 'wyatt');
      final session = h.chat.currentSessionId!;
      await h.chat.startNewChat();
      await h.chat.loadSession(session);
      expect(turn().cast.roles.single.voice, 'wyatt');
    });

    test('auto discovery never borrows a personal recording on generation, replay or reload', () async {
      await h.storage.ttsSettings.setTtsEngine('zonos3');
      await h.storage.ttsSettings.setTtsVoiceModel('savannah');
      final tts = _SpeechLog(h.storage);
      addTearDown(tts.dispose);
      h.chat.setTtsService(tts);
      const personal = TtsVoiceInfo(id: 'zonos-ref-local', name: 'Personal', gender: '', language: 'English', engine: 'zonos3');
      final stock = tts.activeVoices;
      tts.catalog = [personal, ...stock];
      const auto = ScenarioCast(mode: 'auto', roles: [VoiceRole('a', 'Captain', 'Cap', 'wyatt')]);
      card.firstMessage = 'A bell rings.';
      card.voiceCast = auto;
      await h.chat.startNewChat();
      h.chat.testLlmServiceOverride = RecordingLlm()..mouth = 'Mara: Stay!';
      await h.chat.sendMessage('Who?');
      await h.settleTurn();
      final session = h.chat.currentSessionId!;
      expect(turn().cast.toJson(), auto.toJson());
      // A deletion may be visible before replay or only after the next catalog refresh.
      for (final catalog in [
        stock,
        [personal, ...stock],
      ]) {
        tts.catalog = catalog;
        await turn().play(tts, 'replay');
        expect(tts.calls.last.single.voice, isNot(personal.id));
        final web = await castWire(h.chat, tts, {'speechRef': messageSpeechRef(session, turn().message), 'action': 'play', 'text': turn().text});
        expect((web['parts'] as List).single['voiceKey'], isNot(personal.id));
        expect(turn().plan(catalog.map((v) => v.id), tts: tts).suggestions, ['Mara']);
        await h.chat.startNewChat();
        await h.chat.loadSession(session);
        expect(turn().cast.toJson(), auto.toJson());
      }
      const chosen = ScenarioCast(mode: 'auto', roles: [VoiceRole('m', 'Mara', '', 'zonos-ref-local')]);
      expect(turn().plan([personal.id], draft: chosen).parts.last.voice, personal.id);
    });

    test('editing a legacy swipe with no metadata leaves the main opening and its corrections intact', () async {
      final message = turn().message;
      final saved = turn().picks;
      expect(saved, isNotEmpty);
      message.metadata = message.activeMetadata;
      message.swipes.add('Another reply.');
      message.swipeMetadata.add(null);
      message.swipeIndex = 1;
      h.chat.editMessage(0, 'Changed reply.');
      await h.chat.sessionStore.save();
      expect(message.activeMetadata, isNot(contains(openingChoicesKey)));
      message.swipeIndex = 0;
      expect(turn().picks, saved);
      expect(turn().plan(voices).parts.last.voice, 'am_adam');
    });

    test('pause the cast without losing a corrected speaker, including after reopening', () async {
      final first = turn();
      final key = first.plan(voices).dialogue.first.key;
      await first.apply(first.baseline, first.cast, {...first.picks, key: 'b'}, voices);
      final paused = ScenarioCast(mode: 'narrator', roles: first.cast.roles, opening: first.cast.opening);
      await first.apply(first.baseline, paused, first.picks, voices);
      expect(first.plan(voices).parts.single.text, opening);
      final id = h.chat.currentSessionId!;
      await h.chat.startNewChat();
      await h.chat.loadSession(id);
      expect(turn().picks[key], 'b');
      await turn().apply(turn().baseline, preset(), turn().picks, voices);
      expect(turn().plan(voices).parts[1].voice, 'am_adam');
    });

    test('each alternate greeting owns its corrections, independently of the main opening', () async {
      card.alternateGreetings = ['The station clock strikes. “Last train,” calls Cap. “Wait!” Tonight.'];
      final first = turn();
      final key = first.plan(voices).dialogue.first.key;
      await first.apply(first.baseline, first.cast, {...first.picks, key: 'b'}, voices);
      await h.chat.selectGreeting(1);
      expect(turn().message.text, endsWith('Tonight.'));
      expect(turn().plan(voices).parts.last.voice, isNull);
      expect(turn().picks, isEmpty);
      final other = turn().plan(voices).dialogue.last.key;
      await turn().apply(turn().baseline, turn().cast, {other: 'a'}, voices);
      await h.chat.selectGreeting(0);
      expect(turn().picks, {...preset().opening, key: 'b'});
      expect(turn().plan(voices).parts.last.voice, 'am_adam');
      await h.chat.selectGreeting(1);
      expect(turn().picks, {other: 'a'});
      expect(turn().plan(voices).parts[3].voice, 'af_bella');
    });

    test('removing Owen on an alternate greeting preserves Captain on the original after reopening', () async {
      card.alternateGreetings = ['A different arrival.'];
      final session = h.chat.currentSessionId!;
      await h.chat.selectGreeting(1);
      final alternate = turn();
      await alternate.apply(alternate.baseline, ScenarioCast(roles: [cast.roles.first]), {}, voices);
      await h.chat.selectGreeting(0);

      void checkOpening() {
        final plan = turn().plan(voices);
        expect(plan.parts.map((p) => p.text).join(), opening);
        expect(plan.parts.where((p) => p.voice != null).toList(), [(text: '“Last train,”', voice: 'af_bella')]);
        expect(plan.parts.last.voice, isNull);
        expect(turn().picks[plan.dialogue.last.key], '');
      }

      checkOpening();
      await h.chat.startNewChat();
      await h.chat.loadSession(session);
      checkOpening();
    });

    test('earlier replies and swipes keep corrections without rediscovering a removed role', () async {
      final transport = RecordingLlm()..mouth = '“Go!” said Owen. “Stay!”';
      h.chat.testLlmServiceOverride = transport;
      await h.chat.sendMessage('Which train?');
      await h.settleTurn();
      final session = h.chat.currentSessionId!;
      final reply = turn();
      final index = h.chat.messages.length - 1;
      final lines = reply.plan(voices).dialogue;
      await reply.apply(reply.baseline, reply.cast, {lines.first.key: 'b', lines.last.key: 'a'}, voices);
      transport.mouth = 'A different reply.';
      await h.chat.regenerateLastMessage();
      await h.settleTurn();
      final other = turn();
      await other.apply(other.baseline, ScenarioCast(mode: 'auto', roles: [cast.roles.first]), {}, voices);
      await h.chat.startNewChat();
      await h.chat.loadSession(session);
      await h.chat.swipeMessage(index, -1);
      await h.chat.sendMessage('And then?');
      await h.settleTurn();
      final earlier = ScenarioTurn(h.chat.sessionStore, h.chat.messages[index], h.chat.sceneGuestCards);
      expect(earlier.picks, {lines.first.key: '', lines.last.key: 'a'});
      final plan = earlier.plan(voices);
      expect(plan.parts.map((p) => p.text).join(), earlier.text);
      expect(plan.parts.where((p) => p.voice != null).toList(), [(text: '“Stay!”', voice: 'af_bella')]);
      expect(plan.cast.roles.single.id, 'a');
    });

    test('unknown speakers remain invalid for new assignments and malformed history still falls back', () {
      final first = turn();
      final lines = first.plan(voices).dialogue;
      final choices = {lines.first.key: 'b', lines.last.key: 'gone'};
      expect(() => ScenarioCast.readPicks(choices, {'a', 'b'}), throwsFormatException);
      for (final invalid in [42, 'bad id', 'x' * 65]) {
        first.message.activeMetadata = {
          ...?first.message.activeMetadata,
          castChoicesKey: {...choices, lines.last.key: invalid},
        };
        expect(first.plan(voices).parts.single, (text: opening, voice: null));
        expect(first.picks, isEmpty);
      }
    });

    test('authored quote choices follow expanded Scenario macros across personas', () async {
      card.firstMessage = '{{user}} waved. “Wait, {{user}}!”';
      final snapshot = turn().snapshot!;
      final author = ScenarioOpening(card.firstMessage, snapshot, card.name, 'Jo');
      final key = planScenarioSpeech(author.text, cast, available: voices).dialogue.single.key;
      card.voiceCast = author.forCard(ScenarioCast(roles: cast.roles, opening: {key: 'b'}));
      for (final player in ['Jo', 'Constance Winter']) {
        final reader = ScenarioOpening(card.firstMessage, snapshot, card.name, player);
        expect(reader.text, '$player waved. “Wait, $player!”');
        expect(planScenarioSpeech(reader.text, cast, available: voices, picks: reader.forChat(card.voiceCast).opening).parts.last.voice, 'am_adam');
      }
      await h.chat.startNewChat();
      expect(turn().text, isNot(contains('{{user}}')));
      expect(turn().plan(voices).parts.last.voice, 'am_adam');
    });

    test('remove an authored choice with Automatic or reassign an edited opening without changing the card', () async {
      final original = turn();
      final second = original.plan(voices).dialogue.last.key;
      expect(original.picks[second], 'b');
      await original.apply(original.baseline, original.cast, {}, voices);
      expect(turn().plan(voices).parts.last.voice, isNull);
      expect(card.voiceCast.opening[second], 'b');
      await turn().apply(turn().baseline, null, {}, voices);
      expect(turn().plan(voices).parts.last.voice, 'am_adam');
      h.chat.editMessage(0, '“Go!” said Cap. “Stay!”');
      await h.chat.sessionStore.save();
      final edited = turn();
      expect(edited.plan(voices).parts.first.voice, 'af_bella');
      final key = edited.plan(voices).dialogue.last.key;
      await edited.apply(edited.baseline, edited.cast, {key: 'b'}, voices);
      final id = h.chat.currentSessionId!;
      await h.chat.startNewChat();
      await h.chat.loadSession(id);
      expect(turn().plan(voices).parts.last.voice, 'am_adam');
      expect(turn().plan(voices).parts.first.voice, 'af_bella');
    });

    test('web patches preserve new opening corrections in both save orders, including expanded fields', () {
      final source = detachedCharacterForEditorSave(card)
        ..firstMessage = '{{description}} “Go.”'
        ..description = 'Bell.'
        ..voiceCast = cast;
      final key = planScenarioSpeech('Bell. “Go.”', cast, available: voices).dialogue.single.key;
      final selected = ScenarioCast(roles: cast.roles, opening: {key: 'b'});
      final baseline = {'voiceCast': cast.toJson()};
      final newText = detachedCharacterForEditorSave(source)..description = 'A bell rings.';
      final newPick = detachedCharacterForEditorSave(source)..voiceCast = selected;
      void patch(CharacterCard saved, Map<String, dynamic> fields) =>
          applyCharacterFields(detachedCharacterForEditorSave(saved), {'expectedFields': baseline, ...fields}, needsSimDefault: false);
      expect(() => patch(newText, {'voiceCast': selected.toJson()}), throwsStateError);
      expect(() => patch(newPick, {'description': 'A bell rings.'}), throwsStateError);
      patch(newPick, {'personality': 'Quiet.'});
      // An author who saw the choice can still replace the greeting.
      applyCharacterFields(newPick, {
        'description': 'A bell rings.',
        'expectedFields': {'voiceCast': selected.toJson()},
      }, needsSimDefault: false);
      expect(newPick.voiceCast.opening, isEmpty);
    });

    test('editing the card greeting alone removes stale picks before starting a new chat', () async {
      applyCharacterFields(card, {'firstMessage': '“Welcome!” calls Cap.'}, needsSimDefault: false);
      expect(card.voiceCast.opening, isEmpty);
      await h.chat.startNewChat();
      expect(turn().plan(voices).parts.first.voice, 'af_bella');
      expect(turn().text, '“Welcome!” calls Cap.');
    });

    test('hidden reasoning cannot be attributed, played or suggested', () async {
      h.chat.editMessage(0, '<think>Mara: secret.</think>“Ready?” asks Cap.');
      await h.chat.sessionStore.save();
      final speech = turn().plan(
        voices,
        draft: ScenarioCast(mode: 'suggest', roles: cast.roles),
      );
      expect(speech.parts.map((p) => p.text).join(), '“Ready?” asks Cap.');
      expect(speech.suggestions, isEmpty);
      expect(speech.parts.first.voice, 'af_bella');
    });

    test('only a unique, explicitly invited library match can take a guest turn', () async {
      final role = cast.roles.first;
      final first = turn();
      final failure = throwsA(isA<StateError>());
      await expectLater(inviteCastRole(h.chat, first, role), failure);
      await h.repo.addCharacter(CharacterCard(name: 'Cap'));
      await h.repo.addCharacter(CharacterCard(name: 'Captain'));
      await expectLater(inviteCastRole(h.chat, first, role), failure);
      expect(h.chat.sceneGuestCards, isEmpty);
      await h.repo.addCharacter(CharacterCard(name: 'Owen'));
      final tts = _SpeechLog(h.storage);
      addTearDown(tts.dispose);
      final wire = await castWire(h.chat, tts, {
        'speechRef': messageSpeechRef(h.chat.currentSessionId, first.message),
        'action': 'invite',
        'baseline': first.baseline,
        'role': cast.roles.last.id,
      });
      expect(wire['saved'], isTrue);
      await h.settleTurn();
      expect(h.chat.sceneGuestCards.single.name, 'Owen');
      await expectLater(inviteCastRole(h.chat, first, cast.roles.last), failure);
      expect(h.chat.sceneGuestCards, hasLength(1));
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
      expect(first.plan(voices).dialogue.first.automatic, 'Captain');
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

    test('a cast voice is published once, waits for speech and stays protected until every live assignment is removed', () async {
      final pool = VoiceDraftPool();
      final renderer = ZonosEngine(
        h.storage,
        isVoiceReferenced: h.db.hasCommittedCharacterVoice,
        isVoiceCommitted: h.db.hasCommittedCharacterVoice,
        reserveVoiceActivation: h.db.reserveCharacterVoiceActivation,
        releaseVoiceActivation: h.db.releaseCharacterVoiceActivation,
      );
      final reading = CastPlayback();
      final creator = VoiceCreation(
        modelDirectory: () => h.storage.modelsDir,
        renderer: renderer,
        liveSpeech: () => reading.messageId != null,
        onChanged: () {},
        drafts: pool,
        saveDatabase: () => h.db,
        castCards: () => h.repo.characters,
      );
      addTearDown(creator.shutdown);
      await creator.refresh();
      final wave = zonosWavHeader(48000, 24000, dataSize: 48000);
      for (var i = 44; i < wave.lengthInBytes; i += 2) {
        wave.setInt16(i, i % 4 == 0 ? 800 : -800, Endian.little);
      }
      final draft = pool.open('desktop', 'design', create: true);
      draft.takes['take'] = VoiceTake(VoiceDesigner.qwen, readZonosReference(wave.buffer.asUint8List()), 1)..embedding = Uint8List(768);
      late Future<void> attempt;
      var segments = 0;
      await reading.run(
        [(text: 'Hello', voice: 'a'), (text: 'Hi', voice: 'b')],
        id: 'message',
        current: () => true,
        stop: () async {},
        prepare: creator.preempt,
        speak: (part, owned) async {
          if (segments++ == 0) {
            attempt = expectLater(creator.audition('desktop', 'design', 'take', null, preview: 'pending'), throwsA(isA<VoiceGenerationInterrupted>()));
          }
          await Future<void>.delayed(Duration.zero);
          expect(creator.operationStatus('desktop', 'design', 'pending'), 'queued');
        },
      );
      expect(segments, 2);
      expect(reading.messageId, isNull);
      await creator.preempt();
      await attempt;
      expect(await creator.library(), isEmpty);
      const choice = (draft: 'design', take: 'take', name: 'Stationmaster');
      final id = await creator.saveCastVoice('desktop', choice);
      expect(await creator.saveCastVoice('desktop', choice), id);
      expect((await creator.library()).single.id, id);
      expect(card.voiceCast.toJson(), preset().toJson());

      final saved = ScenarioCast(roles: [VoiceRole('cast', 'Conductor', '', id)]);
      Future<void> protected(String location) async {
        final voice = (await creator.library()).single;
        expect(voice.usage, '1 Scenario cast');
        expect(voice.locations, contains(location));
        await expectLater(creator.deleteVoice(id), throwsStateError);
      }

      final other = TtsService(h.storage, VoiceManager(h.storage), voiceSaveDatabase: () => h.db, castCards: () => h.repo.characters);
      addTearDown(other.dispose);
      Future<bool> duringSave() async {
        await expectLater(creator.deleteVoice(id), throwsA(isA<StateError>().having((e) => e.message, 'reason', contains('being assigned'))));
        return true;
      }

      final request = shelf.Request('POST', Uri.parse('http://localhost/api/characters/create'));
      Future<bool> webSave({ScenarioCast? opened}) => saveWithVoiceCreation(
        other.voiceCreation,
        request,
        {
          'voiceCast': saved.toJson(),
          if (opened != null) 'expectedFields': {'voiceCast': opened.toJson()},
        },
        opened == null ? 'create' : 'character:existing',
        opened == null ? duringSave : () async => true,
        saved: (ok) => ok,
        replay: (_) => true,
      );
      expect(await webSave(), isTrue);
      expect(await DesktopVoiceSelection.saveExisting(other, null, null, duringSave, recordings: saved.newRecordings()), isTrue);
      await turn().apply(turn().baseline, saved, {}, [id], tts: other);
      await protected('Night Depot');
      await turn().apply(turn().baseline, null, {}, [id]);
      expect((await creator.library()).single.usage, isEmpty);
      card.voiceCast = saved;
      await h.repo.updateCharacter(card);
      await protected('Night Depot');
      card.voiceCast = preset();
      await h.repo.updateCharacter(card);
      expect((await creator.library()).single.usage, isEmpty);

      await h.db.into(h.db.groups).insert(GroupsCompanion.insert(id: 'group', name: 'Harbor'));
      await h.db
          .into(h.db.groupMembers)
          .insert(
            GroupMembersCompanion.insert(
              id: 'member',
              groupId: 'group',
              name: 'Night Depot',
              rawExtensions: Value(jsonEncode({castKey: saved.toJson()})),
            ),
          );
      await protected('Night Depot in Harbor');
      await h.db.customStatement('UPDATE group_members SET raw_extensions = NULL WHERE id = ?', ['member']);
      expect((await creator.library()).single.usage, isEmpty);
      final snapshot = ScenarioCardSnapshot.fromCard(card)!.withCast(saved);
      for (final group in ['Harbor', 'Creek']) {
        if (group == 'Creek') await h.db.into(h.db.groups).insert(GroupsCompanion.insert(id: group, name: group));
        final settings = jsonEncode({
          'group_scenario_cards': {'member': snapshot.toJson()},
        });
        await h.db.customStatement('INSERT INTO sessions (id,group_id,name,generation_settings) VALUES (?, ?, ?, ?)', [
          group,
          group == 'Harbor' ? 'group' : group,
          'Night Depot',
          settings,
        ]);
      }
      expect((await creator.library()).single.usage, '2 Scenario casts');
      await h.db.customStatement('UPDATE sessions SET deleted_at = 1 WHERE id = ?', ['Creek']);
      await protected('Harbor');
      await h.db.customStatement('UPDATE sessions SET generation_settings = NULL WHERE id = ?', ['Harbor']);
      await creator.deleteVoice(id);
      expect(await creator.library(), isEmpty);
      await expectLater(webSave(), throwsStateError);
      expect(await webSave(opened: saved), isTrue);
      final previous = turn().baseline;
      await expectLater(turn().apply(previous, saved, {}, [id], tts: other), throwsStateError);
      expect(turn().baseline, previous);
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

    test('TtsService owns all voices until stopped, including an interrupted engine call', () async {
      await h.storage.ttsSettings.setTtsEnabled(true);
      await h.storage.ttsSettings.setTtsEngine('openai');
      final service = _HeldService(h.storage);
      addTearDown(service.dispose);
      final engine = service.activeEngine;
      final parts = [(text: 'One.', voice: 'alloy'), (text: 'Two.', voice: 'echo'), (text: 'Three.', voice: 'nova')];
      final run = service.speakCast(parts, messageId: 'first', isCurrent: () => true);
      await engine.started.future.timeout(const Duration(seconds: 5));
      expect(engine.calls, parts.take(2));
      expect(service.currentMessageId, 'first');
      expect(service.isSpeaking, isTrue);
      await service.stop();
      expect(service.isSpeaking, isFalse);
      await service.speakCast([(text: 'New.', voice: 'nova')], messageId: 'second', isCurrent: () => true);
      engine.release.complete();
      await run;
      expect(engine.calls, [...parts.take(2), (text: 'New.', voice: 'nova')]);
      expect(service.currentMessageId, isNull);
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
        (text: 'The bell rings. ', voice: 'af_heart'),
        (text: '“Run!”', voice: 'af_bella'),
        (text: ' said Cap.', voice: 'af_heart'),
      ]);
      await turn().play(tts, 'replay');
      expect(tts.calls.last, tts.calls.first);
      expect(tts.calls, hasLength(2));
    });

    test('automatic speaker stays assigned even after voice order and chat change', () async {
      final tts = _SpeechLog(h.storage);
      addTearDown(tts.dispose);
      h.chat.setTtsService(tts);
      final auto = ScenarioCast(mode: 'auto', roles: cast.roles);
      await turn().apply(turn().baseline, auto, {}, voices);
      h.chat.testLlmServiceOverride = RecordingLlm()..mouth = 'Mara: Stay!';
      await h.chat.sendMessage('Who?');
      await h.settleTurn();
      expect(turn().cast.roles.last.name, 'Mara');
      final session = h.chat.currentSessionId!;
      await h.chat.startNewChat();
      await h.chat.loadSession(session);
      expect(turn().cast.roles.last.name, 'Mara');
      expect(turn().cast.roles.last.voice, 'af_alloy');
      expect(turn().plan(['new', ...voices, 'af_alloy']).parts.last.voice, 'af_alloy');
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
