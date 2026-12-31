// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/audiobook_generator_service.dart';
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/services/story/story_audio.dart';
import 'package:front_porch_ai/services/story_narration_service.dart';
import 'package:front_porch_ai/services/tts_playback/speech_direction.dart';

void main() {
  final cast = [StoryCastMember(name: 'Mara Vell', voiceModel: 'a'), StoryCastMember(name: 'Joss', voiceModel: 'b')];
  test('incremental narration resumes inside dialogue without losing its voice or UTF-16 offsets', () {
    const text = '🌊 Rain. “Wait here. I will be back.” said Joss.';
    final parts = StoryNarrationService.parseVoiceSegments(text, cast, directions: {text.indexOf('“'): const StoryDialogue('Mara Vell', 'whisper')});
    final clips = StoryNarrationService.readingClips(parts, 0).toList();
    expect(clips.map((c) => c.text), ['🌊 Rain.', 'Wait here.', 'I will be back.', 'said Joss.']);
    final resumed = StoryNarrationService.readingClips(parts, text.indexOf('will')).first;
    expect(resumed.text, 'will be back.');
    expect(resumed.offset, text.indexOf('will'));
    expect(resumed.voiceKey, 'a');
    expect(resumed.style, 'whisper');
    expect(resumed.dialogue, isTrue);
  });
  test('long unpunctuated prose bounds lookahead and keeps surrogate pairs intact', () {
    final text = 'a' * 179 + '🌊' + 'b' * 360;
    final clips = StoryNarrationService.readingClips([StoryVoiceSegment(text: text)], 0).toList();
    expect(clips.first.text.length, 179);
    expect(clips[1].text.startsWith('🌊'), isTrue);
    expect(clips.map((c) => c.text).join(), text);
    expect(clips.every((c) => c.text.length <= 180), isTrue);
  });
  test('reading trims edge padding but preserves the internal pause and aligns the second onset', () async {
    final pcm = Int16List(1000)
      ..fillRange(300, 420, 1000)
      ..fillRange(520, 600, 1000);
    final trimmed = await trimReadingEdges(Stream.value(pcm.buffer.asUint8List()), 1000).single;
    expect(trimmed.length, (30 + 300 + 65) * 2);
    bool active() => true;
    final clip = (await StoryAudioWriter.render(
      timed: true,
      current: active,
      write: (writer) => writer.append(Stream.value(trimmed), 1000, 'one two', 0, active),
    ))!;
    addTearDown(() => discardStoryAudio(clip.file));
    expect(clip.at(249)?.start, 0);
    expect(clip.at(250)?.start, 4);
  });
  test('a saved direction follows the current cast voice and exact quotation across beats', () {
    final p = StoryProject(
      cast: cast,
      acts: [StoryAct(number: 1)],
      scenes: {
        0: [StoryScene(number: 1)],
      },
      beats: {
        '0-0': [StoryBeat(number: 1), StoryBeat(number: 2)],
      },
    );
    p.prose['0-0-0'] = BeatProse(draft: '🌧 Rain.');
    final beat = StoryDialogue.decode('Joss stood. [[voice:1:whisper]]“Go.” [[voice:2:angry]]"Go."', cast);
    beat.final_ = beat.draft;
    p.prose['0-0-1'] = beat;
    final saved = StoryProject.fromJson(jsonDecode(jsonEncode(p.toJson())));
    saved.cast.first.voiceModel = 'new';
    final text = StoryNarrationService.sceneText(saved, 0, 0);
    expect(text, '🌧 Rain.\n\nJoss stood. “Go.” "Go."');
    final lines = AudiobookGeneratorService.passages(saved).where((s) => s.dialogue).toList();
    expect(lines.map((s) => s.voiceKey), ['new', 'b']);
    expect(lines.map((s) => s.style), ['whisper', 'angry']);
    expect(lines.last.offset, text.lastIndexOf('Go.'));
    expect(StoryNarrationService.directionsFor(saved, 0, 0, scroll: true).keys.first, saved.sceneText(0, 0).indexOf('“'));
    beat.final_ = 'Silence. “Wait.” "Go."';
    expect(beat.dialogue.keys, [1]);
    beat.final_ = '"Go."';
    expect(beat.dialogue, isEmpty);
  });
  test('script delivery leaves the speaker label in charge', () {
    final beat = StoryDialogue.decode('NARRATOR: Quiet.\nMARA: [[voice:0:whisper]]Listen.', cast, script: true);
    beat.final_ = beat.draft;
    final p = StoryProject(
      beats: {
        '0-0': [StoryBeat(number: 1)],
      },
      prose: {'0-0-0': beat},
    );
    final lines = StoryNarrationService.parseVoiceSegments(beat.final_!, cast, directions: StoryNarrationService.directionsFor(p, 0, 0));
    expect(lines.last.text, 'Listen.');
    expect(lines.last.voiceKey, 'a');
    expect(lines.last.style, 'whisper');
    expect(lines.first.style, isNull);
  });
  test('invalid and incomplete cues stay out of prose and arbitrary controls never reach speech', () {
    expect(StoryDialogue.visible('Rain. [[voice:2:whis'), 'Rain. ');
    final beat = StoryDialogue.decode('[[voice:999:angry]]"Hello." [[voice:2:bogus]]“Hey!” [[voice:1:ha', cast);
    expect(beat.draft, '"Hello." “Hey!”');
    expect(beat.dialogue.keys, [1]);
    expect(beat.dialogue[1]!.style, isNull);
    final legacy = StoryNarrationService.parseVoiceSegments('Joss waved. “Hello.” Then Mara whispered, "Wait."', cast);
    expect(legacy.where((s) => s.dialogue).map((s) => s.voiceKey), [null, 'a']);
  });
  test('delivery reaches native Zonos controls at the selected intensity without changing the words', () async {
    final settings = TtsSettings()..load();
    await settings.setTtsEngine('zonos3');
    const line = StoryVoiceSegment(text: 'Come closer.', dialogue: true, style: 'whisper');
    for (final mode in SpeechMode.values) {
      await settings.setExpression(mode: mode.name, intensity: 50);
      for (final only in [true, false]) {
        await settings.setTtsNarrateQuotedOnly(only);
        final plan = await SpeechDirector(settings).plan(line.spokenText(quotedOnly: only, mode: mode));
        expect(plan.single.text.replaceAll('"', ''), 'Come closer.');
        expect(plan.single.nativeControl, mode == SpeechMode.off ? null : (id: 'delivery.whisper', dose: 1.5));
      }
    }
  });
  test('PCM chunks form one WAV with silence-aware word offsets across voices', () async {
    bool current() => true;
    final pcm = Uint8List(1600)..fillRange(0, 1600, 64);
    final audio = (await StoryAudioWriter.render(
      timed: true,
      current: current,
      write: (writer) async {
        await writer.append(Stream.fromIterable([Uint8List(1600), pcm]), 8000, 'one two', 3, current);
        await writer.append(Stream.value(pcm), 8000, 'end', 20, current);
      },
    ))!;
    addTearDown(() => discardStoryAudio(audio.file));
    final data = ByteData.sublistView(await audio.file.readAsBytes());
    expect(data.getUint32(40, Endian.little), 4800);
    expect(audio.at(99), isNull);
    expect(audio.at(100)?.start, 3);
    expect(audio.at(150)?.start, 7);
    expect(audio.at(200)?.end, 23);
  });
  test('cancelled or incompatible clips cannot produce partial books', () async {
    var active = true;
    bool current() => active;
    Future<void> append(StoryAudioWriter writer, int rate) => writer.append(Stream.value(Uint8List(800)), rate, 'word', 0, current);
    expect(
      await StoryAudioWriter.render(
        timed: false,
        current: current,
        write: (writer) async {
          await append(writer, 8000);
          active = false;
        },
      ),
      isNull,
    );
    active = true;
    await expectLater(
      StoryAudioWriter.render(
        timed: false,
        current: current,
        write: (writer) async {
          await append(writer, 8000);
          await append(writer, 16000);
        },
      ),
      throwsFormatException,
    );
  });
}
