// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/chat/sentence_stream.dart';
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/services/tts_playback/speech_direction.dart';

import 'speech_call.dart';

void main() {
  EmotionReader capture(List<String> heard) => (words) async {
    heard.add(words);
    return null;
  };

  test('italic actions follow spoken sentence boundaries even through cue wrappers', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['piper', 'zonos3', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        for (final hide in [false, true]) {
          await s.setTtsIgnoreAsterisks(hide);
          for (final first in ['"^^Wait.^^"', '<<slow: "Wait.">>', '“<<slow: ^^Wait.^^>>”', '"Wait. [neutral]"', '^^Wait.^^', '<<slow: Wait.>>']) {
            for (final (action, tag) in [('laughs', '[laughs]'), ('whispers', '[whispers]'), ('shouts', '[shouts]')]) {
              final message = '$first *$action* Come here.';
              final expected = await SpeechDirector(s).prepare('$first $tag Come here.');
              final replay = await SpeechDirector(s).prepare(message);
              final call = await planCall(s, message, incremental: true);
              for (final actual in [replay, SpeechPlan(call, s.expressionEngine, openAi: false)]) {
                final reason = '$mode $engine $hide $message';
                expect(actual.plain, 'Wait. Come here.', reason: reason);
                expect(actual.spoken, expected.spoken, reason: reason);
                expect(actual.lines.last.style, expected.lines.last.style, reason: reason);
              }
            }
          }
        }
      }
    }
  });

  test('the leading narration guides a long quotation until the real closing quote', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'automatic');
    await s.setTtsNarrateQuotedOnly(true);
    final message = 'She whispered. "${'One more sentence. ' * 280}Done." "Next."';
    final replay = await SpeechDirector(s).prepare(message);
    expect(replay.lines.map((l) => l.style), ['whisper', 'neutral']);
    for (final incremental in [false, true]) {
      final live = await planCall(s, message, incremental: incremental);
      expect(live.length, greaterThan(2));
      expect(live.take(live.length - 1).map((l) => l.style), everyElement('whisper'));
      expect(live.last.style, 'neutral');
      expect(live.map((l) => l.text).join(' '), replay.plain);
    }
  });

  test('a sequence of consecutive actions shares its spoken boundary', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['piper', 'zonos3', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        for (final first in ['', '"Wait." ', '“^^Wait.^^” ', '<<slow: Wait.>> ']) {
          final expected = await SpeechDirector(s).prepare('$first[laughs] [sighs] [whispers] Come here.');
          final message = '$first*laughs* *sighs* *whispers* Come here.';
          for (final lines in [await SpeechDirector(s).plan(message), await planCall(s, message, incremental: true)]) {
            final actual = SpeechPlan(lines, s.expressionEngine, openAi: false);
            expect(actual.spoken, expected.spoken, reason: '$mode $engine $message');
            expect(actual.lines.last.style, expected.lines.last.style);
          }
        }
      }
    }
  });

  test('each buffered call fragment keeps its own continuation flag', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'directed');
    await s.setTtsEngine('zonos3');
    final d = SpeechDirector(s);
    final parts = await d.passages(Stream.fromIterable(['"[slow] ${'Wait. ' * 370}', 'Come here." "Next."'])).toList();
    final lines = <SpeechLine>[];
    for (final part in parts) {
      lines.addAll((await d.preparePassage(part)).lines);
    }
    expect(lines.first.style, 'slow');
    expect(lines.last.text, 'Next.');
    expect(lines.last.style, 'neutral');
    expect(lines[lines.length - 2].style, 'slow');
  });

  test('hidden quote and control marks do not delay subsequent call sentences', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'automatic');
    await s.setTtsIgnoreAsterisks(true);
    final d = SpeechDirector(s);
    final parts = await d.passages(Stream.fromIterable(['*a "b ${'word ' * 420}', 'c"* First.', 'Second.'])).toList();
    expect(parts.every((part) => !part.moreDialogue), isTrue, reason: 'A hidden quote must not continue into the next sentence.');
    final heard = <String>[];
    for (final part in parts) {
      final plan = await d.preparePassage(part);
      if (plan.plain.isNotEmpty) heard.add(plan.plain);
    }
    expect(heard, ['First.', 'Second.']);
  });

  test('streaming preserves line-start actions inside a quotation without changing mid-line prose', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['piper', 'zonos3', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        for (final hide in [false, true]) {
          await s.setTtsIgnoreAsterisks(hide);
          for (final quotes in [true, false]) {
            await s.setTtsNarrateQuotedOnly(quotes);
            for (final message in [
              '"One\n*whispers* Two."',
              '"One,\r\n*laughs* Two."',
              '“Come here\n  *shouts* Now!”',
              '"One\n*whispers* Two.\n*shouts* Three."',
              '"One *whispers* two."',
            ]) {
              final replay = await SpeechDirector(s).prepare(message);
              for (final incremental in [true, false]) {
                final lines = await planCall(s, message, incremental: incremental);
                final call = SpeechPlan(lines, s.expressionEngine, openAi: false);
                final reason = '$mode $engine hide=$hide quotes=$quotes incremental=$incremental $message';
                expect(call.spoken, replay.spoken, reason: reason);
                expect(lines.map((line) => line.style), replay.lines.map((line) => line.style), reason: reason);
              }
            }
          }
        }
      }
    }
  });

  test('ZONOS3 never receives oversized lines after call buffering or replay', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final words in ["${'界' * 1800}. ${'界 ' * 800}end. Third.", "${'word ' * 400}first. ${'word ' * 1440}second. Third.", 'A${'𝄞' * 2600}.']) {
        final message = '"[slow] $words" "Ready?"';
        final replay = await SpeechDirector(s).plan(message);
        final live = await planCall(s, message);
        for (final lines in [live, replay]) {
          final chunks = lines.expand((l) => l.nativeChunks).toList();
          final sizes = chunks.map((l) => utf8.encode(l.text).length);
          expect(sizes, everyElement(lessThanOrEqualTo(8192)), reason: '$mode $sizes');
          expect(chunks.last.style, 'neutral');
          expect(chunks.last.text, 'Ready?');
          expect(chunks.take(chunks.length - 1).every((l) => l.nativeControl == (id: 'delivery.tempo', dose: -1.8 * s.expressionIntensity / 100)), isTrue);
          final joiner = words.contains(' ') ? ' ' : '';
          expect(chunks.take(chunks.length - 1).map((l) => l.text).join(joiner), words);
        }
      }
    }
  });

  test('a literal shift operator or caret pair stops delaying calls once a cue is impossible', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'directed');
    for (final (marker, width) in [('<<', 320), ('^^', 256)]) {
      final start = 'Use $marker to shift.';
      final next = 'x' * width;
      final parts = await SpeechDirector(s).passages(Stream.fromIterable([start, next, 'Now.'])).toList();
      expect(parts.map((p) => p.text), ['$start $next', 'Now.']);
      final split = await SpeechDirector(s).passages(Stream.fromIterable(['$start\n', 'New line.'])).toList();
      expect(split.map((p) => p.text), [start, 'New line.']);
    }
  });

  test('synthetic openings and clause breaks do not turn ordinary words into directions', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        for (final hide in [false, true]) {
          await s.setTtsIgnoreAsterisks(hide);
          for (final message in [
            '"${'word ' * 390}*whispers* ${'a' * 120}. Then."',
            '“${'word ' * 430}*laughs* ${'b' * 121}. Then.”',
            '"${'word ' * 420}*whispers* ${'c' * 114}. Then."',
            '"${'word ' * 415}*mentions whispers* ${'a' * 120}. Then."',
            '"${'word ' * 412}*whispers softly* ${'a' * 118}. Then."',
            '"${'word ' * 415}end. *whispers* ${'a' * 120}. Then."',
            '"${'word ' * 415}end\n*whispers* ${'a' * 120}. Then."',
            '${'word ' * 18}aside, *whispers* a secret.',
          ]) {
            final replay = await SpeechDirector(s).prepare(message);
            for (final incremental in [false, true]) {
              final lines = await planCall(s, message, incremental: incremental);
              final call = SpeechPlan(lines, s.expressionEngine, openAi: false);
              final reason = '$mode $engine hide=$hide incremental=$incremental ${message.substring((message.length - 160).clamp(0, message.length))}';
              expect(call.plain, replay.plain, reason: reason);
              expect(call.spoken, replay.spoken, reason: reason);
              expect(lines.last.style, replay.lines.last.style, reason: reason);
            }
          }
        }
      }
    }
  });

  test('a streamed clause after a comma remains mid-sentence', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    const text = 'The only sounds were the wind in the trees, *whispers* and my own footsteps approaching the gate.';
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final separator in [',', ';', ' —', ' –', ' -']) {
        final message = text.replaceFirst(',', separator);
        final live = await planCall(s, message, incremental: true);
        expect(live.map((l) => l.text).join(' '), message.replaceAll('*', ''));
        expect(live.every((l) => l.nativeControl == null), isTrue);
      }
    }
  });

  test('real line breaks terminate incomplete controls even after a clause or an aside', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'directed');
    for (final message in [
      '"${'word ' * 19}aside, \n*whispers* Come in."',
      '"First, (OOC: secret)\n*whispers* Come in."',
      '${'word ' * 19}aside, \r\n*whispers* Come in.',
      '"${'word ' * 19}aside, (OOC: secret)\n*whispers* Come in."',
    ]) {
      final replay = await SpeechDirector(s).prepare(message);
      final live = await planCall(s, message, incremental: true);
      expect(live.map((l) => l.text).join(' '), replay.plain, reason: message);
      expect(live.last.style, 'whisper');
    }
  });

  test('an unmatched operator stops delaying speech at a newline even when split from punctuation', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'directed');
    for (final marker in ['<<', '^^']) {
      for (final newline in ['\r\n', ' \n', '\n']) {
        final message = 'Use $marker to shift.${newline}New line.';
        for (final incremental in [true, false]) {
          final pieces = callChunks(message, incremental: incremental);
          final parts = await SpeechDirector(s).passages(Stream.fromIterable(pieces)).toList();
          expect(parts.map((part) => part.text), ['Use $marker to shift.', 'New line.']);
          expect(parts.any((part) => part.moreDialogue), isFalse);
        }
      }
    }
  });

  test('dead emphasis on an earlier line cannot hold a completed quote', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'directed');
    final parts = await SpeechDirector(s).passages(Stream.fromIterable(['"a ^^ b\n', '^^c^^."', 'Next.'])).toList();
    expect(parts.map((part) => part.text), ['"a ^^ b\n^^c^^."', 'Next.']);
    expect(parts.every((part) => !part.moreDialogue), isTrue);
  });

  test('a new line of dialogue does not turn the previous line’s last noun into an action', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final newline in ['\n', ' \r\n']) {
        for (final word in ['whispers', 'laughs']) {
          final text = 'All I heard were a few *$word*$newline"Are you there?"';
          final replay = await SpeechDirector(s).prepare(text);
          expect(replay.plain, 'All I heard were a few $word Are you there?');
          final lines = await planCall(s, text, incremental: true);
          expect(lines.map((line) => line.text).join(' '), replay.plain);
          expect(lines.last.style, replay.lines.last.style);
          if (mode == 'directed') expect(replay.lines.last.nativeControl, isNull);
        }
      }
    }
  });

  test('incremental punctuation at the length limit stays inside its cue', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final end in ['.', '!', '?', '...', '?!']) {
        for (final (text, style) in [('^^${'a' * (256 - end.length)}$end^^', 'emphasis'), ('<<slow: ${'b' * (314 - end.length)}$end>>', 'slow')]) {
          final replay = await SpeechDirector(s).prepare(text);
          final lines = await planCall(s, text, incremental: true);
          expect(lines.map((l) => l.text).join(' '), replay.plain);
          expect(lines.single.style, style);
        }
      }
    }
  });

  test('punctuation after an explicit span does not consume the emotion budget', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'automatic');
    final seen = <String>[];
    final director = SpeechDirector(
      s,
      readEmotion: (text) async {
        seen.add(text);
        return 'joy';
      },
    );
    final result = await director.prepare('"^^One^^." "^^Two^^." "^^Three^^." "^^Four^^." "Ready?"');
    expect(seen, ['Ready?']);
    expect(result.plain, 'One. Two. Three. Four. Ready?');
    expect(result.lines.last.style, 'happy');
  });

  test('a long quote retains the line break just before a scoped delivery marker', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final gap in ['\n', '\r\n   ', ' ']) {
        final message = '"${'word ' * 395}end$gap<<neutral>>*whispers* ${'a' * 120}. Then."';
        final replay = await SpeechDirector(s).prepare(message);
        for (final incremental in [false, true]) {
          final lines = await planCall(s, message, incremental: incremental);
          final expected = gap.contains('\n') ? 'whisper' : 'neutral';
          expect(lines.map((l) => l.text).join(' '), replay.plain);
          expect(lines.last.style, expected);
          expect(replay.lines.last.style, expected);
        }
      }
    }
  });

  test('incremental punctuation stays adjacent to closing quotes and inside maximum-length cues', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final quotes in [false, true]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final (open, close) in [('"', '"'), ('“', '”')]) {
          for (final tail in ['.', '?!', '...', ' 3.14.', ' One. Two.', ' abc.xyz!']) {
            for (final (prefix, suffix, limit, style) in [('<<slow: ', '>>', 314, 'slow'), ('^^', '^^', 256, 'emphasis')]) {
              final payload = '$open${'a' * (limit - tail.length - 2)}$tail$close';
              final message = '$prefix$payload$suffix';
              final replay = await SpeechDirector(s).prepare(message);
              expect(replay.lines.single.style, style);
              final lines = await planCall(s, message, incremental: true);
              expect(lines.map((l) => l.text).join(' '), replay.plain, reason: '$mode $quotes $open $tail $style');
              expect(lines.single.style, style);
            }
          }
        }
      }
    }
  });

  test('literal operators keep the space after punctuation in a call', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final text in [
        'Wait. ^^ is XOR.',
        'Wait. >> shifts.',
        'Wait. << shifts.',
        'Wait. .5 seconds.',
        'Wait. ...who is there?',
        'Have you seen it? ... Not yet.',
      ]) {
        final message = '"$text"';
        final replay = await SpeechDirector(s).prepare(message);
        expect(replay.plain, text);
        for (final incremental in [true, false]) {
          final lines = await planCall(s, message, incremental: incremental);
          expect(lines.map((l) => l.text).join(' '), text, reason: '$mode $incremental $text');
          expect(lines.every((l) => l.nativeControl == null), isTrue);
        }
      }
    }
  });

  test('token-final punctuation waits for a real boundary and the final tail is preserved', () async {
    final parts = <String>[];
    var rest = '';
    for (final delta in ['Read 3.', '14 and example.', 'com.', ' Next.', ' ']) {
      rest = drainCompleteSentences(rest + delta, parts.add);
    }
    expect(parts, ['Read 3.14 and example.com.', 'Next.']);
    expect(rest, isEmpty);
    const message = 'Read 3.14 and example.com. Next.';
    final s = TtsSettings()..load();
    for (final mode in ['off', 'automatic', 'directed']) {
      await s.setExpression(mode: mode);
      final call = await planCall(s, message, incremental: true);
      expect(call.map((l) => l.text).join(' '), message);
    }
  });

  test('a leading decimal stays with its own delivery and keeps its value', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    await s.setOpenaiTtsModel('gpt-4o-mini-tts');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper', 'openai', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        for (final amount in ['.5', ',5', '.٥', '，５']) {
          for (final message in ['Hold for <<slow: $amount seconds>>.', 'Hold for [slow] $amount seconds.', '"Hold for <<slow: $amount seconds>>."']) {
            final replay = await SpeechDirector(s).prepare(message);
            final live = await planCall(s, message, incremental: true);
            for (final lines in [replay.lines, live]) {
              expect(lines.map((l) => l.text).join(' '), 'Hold for $amount seconds.', reason: '$mode $engine $message');
              if (engine != 'piper') {
                expect(lines.last.text, '$amount seconds.');
                expect(lines.last.style, 'slow');
              }
            }
          }
        }
      }
    }
  });

  test('quoted decimals and dotted names reach the classifier intact', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'automatic');
    for (final quotes in [false, true]) {
      await s.setTtsNarrateQuotedOnly(quotes);
      for (final phrase in ['.5 seconds.', '.NET is ready.', '.env is a file.', '...wait.', '... Are you sure?', '…not yet.']) {
        for (final stream in [true, false]) {
          final heard = <String>[];
          final read = capture(heard);
          final message = '"Wait." "$phrase"';
          final lines = stream ? await planCall(s, message, incremental: true, readEmotion: read) : await SpeechDirector(s, readEmotion: read).plan(message);
          expect(heard, ['Wait.', phrase]);
          expect(lines.map((l) => l.text).join(' '), 'Wait. $phrase');
        }
      }
    }
  });

  test('opening ellipses remain in a delivery span and closing punctuation stays on the previous words', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [false, true]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final phrase in ['.5 seconds', '...wait', '… please']) {
          final message = '"Hold for <<slow: $phrase>>... Then go!"';
          for (final lines in [await SpeechDirector(s).plan(message), await planCall(s, message, incremental: true)]) {
            expect(lines.map((l) => l.text), ['Hold for', '$phrase...', 'Then go!']);
            expect(lines.map((l) => l.style), ['neutral', 'slow', 'neutral']);
          }
        }
      }
    }
  });

  test('opening punctuation follows its quote through leading cues, playback and classification', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final prefix in ['"Wait."', '<<whisper: "Wait.">>']) {
        for (final cue in ['', '[slow]', '[laughs]', '[laughs][slow]']) {
          for (final (quote, words) in [('"$cue?! Really?"', '?! Really?'), ('"$cue...what?"', '...what?'), ('“$cue…what?”', '…what?')]) {
            final text = '$prefix $quote';
            for (final live in [false, true]) {
              final heard = <String>[];
              final read = capture(heard);
              final lines = live ? await planCall(s, text, incremental: true, readEmotion: read) : await SpeechDirector(s, readEmotion: read).plan(text);
              final slow = cue.contains('[slow]');
              expect(lines.map((l) => l.text).join(' '), 'Wait. $words', reason: '$text $mode $live');
              expect(lines.last.style, slow ? 'slow' : 'neutral');
              expect(heard, mode == 'automatic' ? [if (prefix == '"Wait."') 'Wait.', if (!slow) words] : <String>[]);
            }
          }
        }
      }
    }
  });
}
