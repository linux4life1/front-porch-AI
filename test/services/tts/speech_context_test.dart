// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/services/tts/zonos_model_pack.dart';
import 'package:front_porch_ai/services/tts_playback/speech_direction.dart';

import 'speech_call.dart';

void main() {
  test('italic descriptions and comparisons remain prose in both active modes', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper']) {
        await s.setTtsEngine(engine);
        for (final sentence in [
          'There are two settings: *slow* and *fast*.',
          '"Wait. *breath*"',
          'Use a *whisper* here.',
          '"*calm* water and *warm* air."',
          'Try again. *slow* and steady wins.',
          'Pick a color:\n*warm* or *calm*.',
          '"*happy* birthday!"',
          '"We were *happy* and *excited*."',
        ]) {
          final expected = sentence.replaceAll(RegExp(r'["*]'), '').replaceAll('\n', ' ');
          final plan = await SpeechDirector(s).prepare(sentence);
          expect(plan.plain, expected, reason: sentence);
          expect(plan.lines.single.nativeControl, isNull);
          final call = await planCall(s, sentence);
          expect(call.map((l) => l.text).join(' '), expected);
          expect(call.every((l) => l.nativeControl == null), isTrue);
        }
      }
    }
  });

  test('an automatic call uses the immediately preceding narration once, like replay', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'automatic');
    for (final quotedOnly in [true, false]) {
      await s.setTtsNarrateQuotedOnly(quotedOnly);
      const message = 'She whispered. "Stay close." "Ready?"';
      final replay = await SpeechDirector(s).plan(message);
      final call = await planCall(s, message);
      expect(call.map((l) => l.style), replay.map((l) => l.style));
      expect(call.map((l) => l.text), replay.map((l) => l.text));
      expect(call.singleWhere((l) => l.text == 'Stay close.').style, 'whisper');
      expect(call.last.nativeControl, isNull);
    }
    await s.setTtsNarrateQuotedOnly(true);
    final trailing = await planCall(s, '"Go," she whispered. "Now?"');
    expect(trailing.map((l) => l.style), ['whisper', 'neutral']);
    await s.setExpression(mode: 'directed');
    expect((await planCall(s, 'She whispered. "Stay close."')).single.nativeControl, isNull);
  });

  test('a named action between complete sentences looks ahead, a speech tag on a question looks back', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'automatic');
    await s.setTtsNarrateQuotedOnly(true);
    for (final (first, action) in [('I know.', 'Mara smiled warmly.'), ('I know.', 'She smiled.'), ('Really?', 'Mara smiled.'), ('Hello!', 'Mara grinned.')]) {
      final text = '"$first" $action "Welcome back!"';
      final p = await SpeechDirector(s).prepare(text);
      expect(p.lines.map((l) => l.style), ['neutral', 'happy']);
      expect(p.plain, '$first Welcome back!');
    }
    final question = await SpeechDirector(s).prepare('"Ready?" Mara whispered. "Run!"');
    expect(question.lines.map((l) => l.style), ['whisper', 'neutral']);
  });

  test('the call terminator and any later text stay out of playback in every mode', () async {
    final s = TtsSettings()..load();
    for (final mode in ['off', 'automatic', 'directed']) {
      await s.setExpression(mode: mode);
      final d = SpeechDirector(s);
      expect(await d.passages(Stream.fromIterable(['Hello.', '__DONE__', 'Later.'])).map((part) => part.text).toList(), ['Hello.']);
      expect(await d.passages(Stream.fromIterable(['__DONE__'])).toList(), isEmpty);
    }
  });

  test('delivery needs verified core files and steering and recovers after local repair', () async {
    final root = await Directory.systemTemp.createTemp('expression-pack-');
    addTearDown(() => root.delete(recursive: true));
    final assets = {
      'model.gguf': [1, 2, 3],
      'steer.gguf': [4, 5, 6],
    };
    final pack = ZonosModelPack(
      root,
      assets: assets.map((name, data) => MapEntry(name, (bytes: data.length, sha: sha256.convert(data).toString(), source: null))),
    );
    await pack.directory.create();
    final model = File('${pack.directory.path}/model.gguf');
    final steering = File('${pack.directory.path}/steer.gguf');
    await steering.writeAsBytes(assets['steer.gguf']!);
    await model.writeAsBytes([9, 9, 9]);
    await pack.inspect();
    expect(pack.hasFiles, isTrue);
    expect(pack.steeringReady, isTrue);
    expect(pack.status.phase, ZonosModelPhase.missing);
    expect(pack.deliveryReady, isFalse);
    await model.writeAsBytes(assets['model.gguf']!);
    await pack.inspect();
    expect(pack.deliveryReady, isTrue);
    await steering.delete();
    await pack.inspect();
    expect(pack.status.phase, ZonosModelPhase.repair);
    expect(pack.deliveryReady, isFalse);
    await steering.writeAsBytes(assets['steer.gguf']!);
    await pack.inspect();
    expect(pack.deliveryReady, isTrue);
  });

  test('every sound action and its bracket aliases reach only Eleven v3', () async {
    const sounds = {
      'inhale': 'inhales',
      'exhale': 'exhales',
      'breath': 'breathes',
      'laugh': 'laughs',
      'sigh': 'sighs',
      'chuckle': 'chuckles',
      'gasp': 'gasps',
      'cough': 'coughs',
      'giggle': 'giggles',
    };
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['piper', 'zonos3', 'openai', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        for (final hide in [false, true]) {
          await s.setTtsIgnoreAsterisks(hide);
          for (final entry in sounds.entries) {
            final verb = entry.value;
            for (final tag in ['*$verb*', '[$verb]', '[${entry.key}]', '[[$verb]]']) {
              final p = await SpeechDirector(s).prepare('$tag Listen.');
              expect(p.plain, 'Listen.', reason: '$mode $engine hide=$hide $tag');
              expect(p.spoken, engine == 'elevenlabs' ? '[$verb] Listen.' : 'Listen.');
              expect(p.lines.last.nativeControl, isNull);
            }
          }
        }
      }
    }
  });

  test('each italic delivery action has the same effect as its explicit tag', () async {
    const actions = {'whispers': 'whisper', 'whispering': 'whisper', 'whispered': 'whisper', 'shouts': 'loud', 'shouting': 'loud', 'yells': 'loud'};
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['piper', 'zonos3', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        for (final entry in actions.entries) {
          final action = await SpeechDirector(s).prepare('*${entry.key}* Listen.');
          final bracket = await SpeechDirector(s).prepare('[${entry.key}] Listen.');
          expect(action.plain, 'Listen.');
          expect(action.spoken, bracket.spoken);
          expect(action.lines.single.style, s.expressionEngine == 'plain' ? 'neutral' : entry.value);
          expect(action.lines.single.nativeControl, bracket.lines.single.nativeControl);
        }
      }
    }
  });

  test('overflow stays bounded and never carries an earlier instruction across a reset', () async {
    final s = TtsSettings()..load();
    await s.setOpenaiTtsModel('gpt-4o-mini-tts');
    await s.setElevenlabsModel('eleven_v3');
    await s.setExpression(mode: 'directed');
    for (final engine in ['zonos3', 'openai', 'elevenlabs']) {
      await s.setTtsEngine(engine);
      for (final count in [12, 100]) {
        final prompt = '[sad] A. [happy] B. ' * count;
        final p = await SpeechDirector(s).prepare('$prompt[neutral] Plain.');
        expect(p.lines.length, lessThanOrEqualTo(24));
        expect(p.plain, '${'A. B. ' * count}Plain.');
        expect(p.lines.first.style, 'sad');
        expect(p.lines.last.style, 'neutral', reason: engine);
        expect(p.lines.last.nativeControl, isNull);
        if (engine == 'openai') expect(p.requests.last.instruction, isNull);
        if (engine == 'elevenlabs') {
          expect(p.spoken, contains('[neutral]'));
          expect(p.spoken.split('[neutral]').last, isNot(contains('[happy]')));
          expect(p.spoken, endsWith('Plain.'));
        }
      }
    }
  });

  test('nearby narration survives a short intervening call sentence and expires with distance', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'automatic');
    await s.setTtsNarrateQuotedOnly(true);
    for (final (narration, expected) in [
      ('She whispered. She leaned in.', 'whisper'),
      ('She whispered. She shouted.', 'loud'),
      ('She whispered. ${'Time passed. ' * 12}', 'neutral'),
    ]) {
      final message = '$narration "Stay close." "Ready?"';
      final call = await planCall(s, message);
      final replay = await SpeechDirector(s).plan(message);
      expect(call.map((l) => l.style), replay.map((l) => l.style), reason: narration);
      expect(call.first.style, expected);
      expect(call.last.nativeControl, isNull);
    }
  });

  test('automatic narration never treats a scoped control as an attribution for the next speaker', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'automatic');
    for (final hideNarration in [false, true]) {
      await s.setTtsNarrateQuotedOnly(hideNarration);
      for (final split in [false, true]) {
        final inputs = <String>[];
        final d = SpeechDirector(
          s,
          readEmotion: (words) async {
            inputs.add(words);
            return 'sadness';
          },
        );
        const first = '<<whisper: Wait.>>';
        const second = '"I miss you."';
        final List<SpeechLine> lines;
        if (split) {
          lines = await d.passages(Stream.fromIterable([first, second])).asyncMap(d.preparePassage).expand((plan) => plan.lines).toList();
        } else {
          lines = await d.plan('$first $second');
        }
        expect(inputs, ['I miss you.']);
        expect(lines.map((l) => l.style), [if (!hideNarration) 'whisper', 'sad']);
        expect(lines.last.text, 'I miss you.');
      }
    }
    final spoken = await SpeechDirector(s).plan('<<whisper: Wait.>> "Listen," she shouted.');
    expect(spoken.single.style, 'loud');
  });

  test('automatic attribution keeps titles with names on calls and replay', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'automatic');
    await s.setTtsNarrateQuotedOnly(true);
    for (final title in ['Dr.', 'Mr.', 'Mrs.', 'Ms.', 'Prof.']) {
      final message = '"Stay," $title Mara whispered. "Ready?"';
      final replay = await SpeechDirector(s).plan(message);
      final call = await planCall(s, message);
      for (final lines in [replay, call]) {
        expect(lines.map((l) => l.style), ['whisper', 'neutral'], reason: message);
        expect(lines.map((l) => l.text), ['Stay,', 'Ready?']);
      }
    }
  });

  test('a spoken sentence can close with a quote before an italic action', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['piper', 'zonos3', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        for (final first in ['"Wait."', '“Wait!”', '"Wait?"']) {
          final sound = await SpeechDirector(s).prepare('$first *laughs*');
          final line = first.substring(1, first.length - 1);
          expect(sound.plain, line);
          expect(sound.spoken, engine == 'elevenlabs' ? '$line [laughs]' : line);
          final next = await SpeechDirector(s).prepare('$first *whispers* Come here.');
          expect(next.plain, '$line Come here.');
          expect(next.lines.first.style, 'neutral');
          expect(next.lines.last.style, engine == 'piper' ? 'neutral' : 'whisper');
        }
        final prose = await SpeechDirector(s).prepare('The word "one" *whispers* a secret.');
        expect(prose.plain, 'The word one whispers a secret.');
      }
    }
  });

  test('a delivery span can sit immediately inside or outside a quote', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final hide in [true, false]) {
        await s.setTtsNarrateQuotedOnly(hide);
        for (final engine in ['zonos3', 'piper']) {
          await s.setTtsEngine(engine);
          for (final wrapped in ['<<whisper: "Wait.">>', '<<whisper: “Wait.”>>', '^^"Wait."^^']) {
            final passage = '$wrapped "Ready?"';
            final replay = await SpeechDirector(s).prepare(passage);
            final call = await planCall(s, passage);
            expect(replay.plain, 'Wait. Ready?', reason: passage);
            expect(call.map((l) => l.text).join(' '), replay.plain);
            final style = wrapped.startsWith('^^') ? 'emphasis' : 'whisper';
            for (final lines in [replay.lines, call]) {
              expect(lines.first.style, engine == 'piper' ? 'neutral' : style, reason: passage);
              expect(lines.last.style, 'neutral');
            }
          }
        }
      }
    }
  });

  test('actions after a quoted sentence survive token boundaries and padding on calls', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    // Streaming may batch adjacent words differently. Compare the actual
    // words with their delivery and any intervening sound cues in order.
    Iterable<(String, String)> performance(List<SpeechLine> lines) sync* {
      for (final line in lines) {
        if (line.sound != null) yield ('sound', line.sound!);
        for (final word in line.text.split(' ').where((w) => w.isNotEmpty)) {
          yield (word, line.style);
        }
      }
    }

    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['piper', 'zonos3', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        for (final hide in [false, true]) {
          await s.setTtsIgnoreAsterisks(hide);
          for (final quotes in [false, true]) {
            await s.setTtsNarrateQuotedOnly(quotes);
            for (final message in [
              '"Wait." *laughs*',
              '“Wait!” *whispers* Come here.',
              '"Wait?  " *sighs* Not now.',
              '"Stay," Dr. Mara whispered. "Ready?"',
              '<<whisper: "Wait.">> "I miss you."',
              '^^"Wait."^^ "Back home."',
            ]) {
              final expected = await SpeechDirector(s).prepare(message);
              final lines = await planCall(s, message, incremental: true);
              final actual = SpeechPlan(lines, s.expressionEngine, openAi: false);
              final reason = '$mode $engine hide=$hide quotes=$quotes $message';
              expect(actual.plain, expected.plain, reason: reason);
              expect(performance(lines), performance(expected.lines), reason: reason);
              expect(actual.plain, isNot(contains(RegExp(r'\b(laughs|whispers|sighs)\b'))), reason: reason);
            }
          }
        }
      }
    }
  });

  test('one cue spans mixed prose and multiple quotations without speaking its delimiters', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['piper', 'zonos3', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        for (final quotes in [false, true]) {
          await s.setTtsNarrateQuotedOnly(quotes);
          for (final (message, words, tone) in [
            ('<<whisper: Wait, "really"?>> "Ready?"', quotes ? 'really. Ready?' : 'Wait, really? Ready?', 'whisper'),
            ('<<whisper: "One." "Two.">> "Ready?"', 'One. Two. Ready?', 'whisper'),
            ('^^Before “One.” and “Two.”^^ "Ready?"', quotes ? 'One. Two. Ready?' : 'Before One. and Two. Ready?', 'emphasis'),
          ]) {
            final replay = await SpeechDirector(s).prepare(message);
            final live = await planCall(s, message, incremental: true);
            for (final lines in [replay.lines, live]) {
              expect(lines.map((l) => l.text).join(' '), words, reason: '$mode $engine $quotes $message');
              expect(lines.first.style, engine == 'piper' ? 'neutral' : tone, reason: '$mode $engine $quotes $message');
              expect(lines.last.style, 'neutral');
              if (engine != 'piper') expect(lines.last.text, 'Ready?');
            }
          }
        }
      }
    }
  });

  test('OpenAI bounds neutral buffered calls and replay without adding delivery instructions', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('openai');
    final words = 'A${'𝄞' * 4300}';
    for (final model in ['tts-1', 'gpt-4o-mini-tts']) {
      await s.setOpenaiTtsModel(model);
      for (final mode in ['off', 'automatic', 'directed']) {
        await s.setExpression(mode: mode);
        final d = SpeechDirector(s);
        final line = await d.passages(Stream.value(words)).single;
        final plan = await d.preparePassage(line);
        for (final group in [plan.requests, plan.streamRequests]) {
          expect(group.map((l) => l.text).join(), words);
          expect(group.first.text.length, 4095);
          expect(group.every((l) => l.text.length <= 4096 && l.instruction == null), isTrue);
        }
      }
    }
    await s.setTtsEngine('piper');
    final normal = await SpeechDirector(s).prepare(words);
    expect(normal.streamRequests.single.text, words);
  });

  test('long call passages keep open quotes and scoped cues across bounded flushes', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['piper', 'zonos3']) {
        await s.setTtsEngine(engine);
        for (final quotes in [true, false]) {
          await s.setTtsNarrateQuotedOnly(quotes);
          for (final repeated in [400, 410, 900]) {
            final prefix = 'word ' * repeated;
            for (final cue in ['<<slow: Wait. Come closer.>>', '^^Wait. Come closer.^^']) {
              final message = '"$prefix$cue"';
              final replay = await SpeechDirector(s).prepare(message);
              expect(replay.plain, '${prefix}Wait. Come closer.');
              for (final incremental in [false, true]) {
                final lines = await planCall(s, message, incremental: incremental);
                final reason = '$mode $engine quotes=$quotes size=$repeated incremental=$incremental $cue';
                expect(lines.map((l) => l.text).join(' '), replay.plain, reason: reason);
                expect(lines.last.style, replay.lines.last.style, reason: reason);
              }
            }
          }
        }
      }
    }
  });

  test('bounded streaming keeps explicit delivery and hidden actions until the real closing mark', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'directed');
    final many = 'One more sentence. ' * 280;
    for (final only in [false, true]) {
      await s.setTtsNarrateQuotedOnly(only);
      final speech = '“[happy] ${many}Done.” "Next."';
      final live = await planCall(s, speech);
      expect(live.length, greaterThan(2));
      expect(live.take(live.length - 1).every((l) => l.style == 'happy'), isTrue);
      expect(live.last.style, 'neutral');
      expect(live.map((l) => l.text).join(' '), '${many}Done. Next.');
      await s.setTtsIgnoreAsterisks(true);
      final hidden = await planCall(s, '"One. *${many}Hidden.* Two."');
      expect(hidden.map((l) => l.text).join(' '), 'One. Two.');
    }
  });

  test('attribution uses punctuation inside a final delivery span', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'automatic');
    await s.setTtsNarrateQuotedOnly(true);
    for (final (message, styles) in [
      ('<<whisper: "Go.">> She smiled. "Welcome back!"', ['whisper', 'happy']),
      ('"I know. ^^Really.^^" She smiled. "Welcome back!"', ['neutral', 'emphasis', 'happy']),
      ('"Wait, ^^please,^^" she whispered, "now."', ['whisper', 'emphasis', 'whisper']),
    ]) {
      final replay = await SpeechDirector(s).plan(message);
      final call = await planCall(s, message, incremental: true);
      expect(replay.map((l) => l.style), styles, reason: message);
      expect(call.map((l) => l.style), styles, reason: message);
    }
  });
}
