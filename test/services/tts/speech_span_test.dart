// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/services/tts_playback/speech_direction.dart';

import 'speech_call.dart';

void main() {
  test('both nesting orders keep the inner style and hide all recognized delimiters', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['piper', 'zonos3']) {
        await s.setTtsEngine(engine);
        for (final quotes in [false, true]) {
          await s.setTtsNarrateQuotedOnly(quotes);
          for (final (message, style) in [
            ('^^<<slow: "Wait.">>^^', 'slow'),
            ('"<<slow: Wait.>>"', 'slow'),
            ('"^^<<slow: Wait.>>^^"', 'slow'),
            ('<<slow: ^^“Wait.”^^>>', 'emphasis'),
            ('^^“<<slow: Wait.>>”^^', 'slow'),
            ('<<slow: “^^Wait.^^”>>', 'emphasis'),
          ]) {
            for (final lines in [await SpeechDirector(s).plan(message), await planCall(s, message, incremental: true)]) {
              expect(lines.map((l) => l.text).join(' '), 'Wait.', reason: '$mode $engine $quotes $message');
              expect(lines.single.style, engine == 'piper' ? 'neutral' : style);
            }
          }
        }
      }
    }
  });

  test('a scoped quote keeps its own opening punctuation across controls', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final (phrase, style) in [
        ('<<slow: "?! Really?">>', 'slow'),
        ('"<<slow: ?! Really?>>"', 'slow'),
        ('^^<<slow: "?! Really?">>^^', 'slow'),
        ('^^“?! Really?”^^', 'emphasis'),
        ('“^^?! Really?^^”', 'emphasis'),
        ('<<slow: ^^“?! Really?”^^>>', 'emphasis'),
      ]) {
        final text = '"Wait." $phrase "Next."';
        for (final live in [false, true]) {
          final heard = <String>[];
          Future<String?> read(String words) async {
            heard.add(words);
            return null;
          }

          final lines = live ? await planCall(s, text, incremental: true, readEmotion: read) : await SpeechDirector(s, readEmotion: read).plan(text);
          expect(lines.map((l) => l.text), ['Wait.', '?! Really?', 'Next.'], reason: '$mode $text $live');
          expect(lines.map((l) => l.style), ['neutral', style, 'neutral']);
          expect(heard, mode == 'automatic' ? ['Wait.', 'Next.'] : <String>[]);
        }
      }
    }
  });

  test('mixed narration and multiple quotes retain their words when nested cues close', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [false, true]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final (text, outer, inner) in [
          ('^^Before <<slow: "Wait." “Look.”>> After.^^ "Clear."', 'emphasis', 'slow'),
          ('<<slow: Before ^^"Wait." “Look.”^^ After.>> "Clear."', 'slow', 'emphasis'),
        ]) {
          for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
            expect(lines.map((l) => l.text).join(' '), quotes ? 'Wait. Look. Clear.' : 'Before Wait. Look. After. Clear.', reason: '$mode $quotes $text');
            expect(lines.where((l) => l.text.contains('Wait.') || l.text.contains('Look.')).map((l) => l.style), everyElement(inner));
            if (!quotes) expect(lines.first.style, outer);
            expect(lines.last.style, 'neutral');
          }
        }
      }
    }
  });

  test('punctuation around a leading control travels with new speech, including the classifier input', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final cue in ['[slow]', '[laughs]']) {
        for (final text in [
          'Wait. $cue ?! Really?',
          'Wait. $cue?! Really?',
          '"Wait." " ?! $cue Really?"',
          '"Wait." "?! $cue Really?"',
          '"Wait." "$cue ?! Really?"',
          'Wait. ?! $cue Really?',
        ]) {
          for (final live in [false, true]) {
            final heard = <String>[];
            Future<String?> read(String words) async {
              heard.add(words);
              return null;
            }

            final lines = live ? await planCall(s, text, incremental: true, readEmotion: read) : await SpeechDirector(s, readEmotion: read).plan(text);
            final why = '$text $mode live=$live';
            expect(lines.map((l) => l.text).join(' '), 'Wait. ?! Really?', reason: why);
            expect(lines.last.style, cue == '[slow]' ? 'slow' : 'neutral', reason: why);
            if (cue == '[slow]') expect(lines.last.text, '?! Really?', reason: why);
            expect(heard, mode == 'automatic' ? ['Wait.', if (cue != '[slow]') '?! Really?'] : <String>[], reason: why);
          }
        }
      }
    }
  });

  test('terminal punctuation and mid-phrase commas stay behind the preceding span', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final (text, expected, styles) in [
        ('"Hold on <<whisper: , please>>"', 'Hold on, please', ['neutral', 'whisper']),
        ('"Hold on ^^, please^^"', 'Hold on, please', ['neutral', 'emphasis']),
        ('<<whisper: "Wait." "?! Really?">>', 'Wait. ?! Really?', ['whisper']),
        ('"Wait." "..."', 'Wait....', ['neutral']),
        ('"Wait." "^^Go^^!"', 'Wait. Go!', ['neutral', 'emphasis']),
        ('^^Stop.^^! [slow] Wait.', 'Stop.! Wait.', ['emphasis', 'slow']),
      ]) {
        for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
          expect(lines.map((l) => l.text).join(' '), expected, reason: text);
          expect(lines.map((l) => l.style), styles, reason: text);
        }
      }
    }
  });

  test('unquoted sentence starts pass through scoped cues with and without inner whitespace', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final (phrase, style) in [
        ('^^?! Really?^^', 'emphasis'),
        ('<<slow:?! Really?>>', 'slow'),
        ('^^ ?! Really?^^', 'emphasis'),
        ('<<slow: ?! Really?>>', 'slow'),
        ('<<slow:^^?! Really?^^>>', 'emphasis'),
        ('^^<<slow:?! Really?>>^^', 'slow'),
      ]) {
        for (final text in ['Wait. $phrase', '"Wait. $phrase"', '"Wait." $phrase']) {
          final live = await planCall(s, text, incremental: true);
          final replay = await SpeechDirector(s).plan(text);
          for (final lines in [live, replay]) {
            expect(lines.map((l) => l.text), ['Wait.', '?! Really?'], reason: '$mode $text live=${identical(lines, live)}');
            expect(lines.map((l) => l.style), ['neutral', style], reason: '$mode $text');
          }
        }
      }
    }
  });

  test('a shorthand action before punctuation waits for words on a call', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final hide in [false, true]) {
        await s.setTtsIgnoreAsterisks(hide);
        for (final (cue, style) in [('*whispers*', 'whisper'), ('*laughs*', 'neutral'), ('*laughs* *whispers*', 'whisper')]) {
          final text = 'Wait. $cue ?! Really?';
          for (final live in [true, false]) {
            final heard = <String>[];
            Future<String?> read(String words) async {
              heard.add(words);
              return null;
            }

            final lines = live ? await planCall(s, text, incremental: true, readEmotion: read) : await SpeechDirector(s, readEmotion: read).plan(text);
            final why = '$text $mode hide=$hide live=$live';
            expect(lines.map((l) => l.text).join(' '), 'Wait. ?! Really?', reason: why);
            expect(lines.map((l) => l.text), isNot(contains('?!')), reason: why);
            expect(lines.last.style, style, reason: why);
            if (style != 'neutral') expect(lines.last.text, '?! Really?', reason: why);
            expect(heard, mode == 'automatic' ? ['Wait.', if (style == 'neutral') '?! Really?'] : <String>[], reason: why);
          }
        }
      }
    }
  });

  test('a sentence ending inside markup does not consume the next action’s punctuation', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final hide in [false, true]) {
        await s.setTtsIgnoreAsterisks(hide);
        for (final start in ['^^Wait.^^', '<<slow: Wait.>>', '"Wait."', '“Wait.”']) {
          for (final (cue, style) in [('*laughs*', 'neutral'), ('*whispers*', 'whisper'), ('[slow]', 'slow')]) {
            final text = '$start $cue ?! Really?';
            final replayReads = <String>[], callReads = <String>[];
            EmotionReader capture(List<String> heard) => (words) async {
              heard.add(words);
              return null;
            };
            final replay = await SpeechDirector(s, readEmotion: capture(replayReads)).plan(text);
            final live = await planCall(s, text, incremental: true, readEmotion: capture(callReads));
            final why = '$text mode=$mode hide=$hide';
            for (final lines in [replay, live]) {
              expect(lines.map((l) => l.text).join(' '), 'Wait. ?! Really?', reason: why);
              expect(lines.last.style, style, reason: why);
            }
            expect(callReads, replayReads, reason: why);
            if (mode == 'automatic' && style == 'neutral' && start.startsWith('^^')) expect(callReads, ['?! Really?'], reason: why);
          }
        }
      }
    }
  });

  test('actions follow fullwidth sentence endings with the same scope as ASCII', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper']) {
        await s.setTtsEngine(engine);
        for (final hide in [false, true]) {
          await s.setTtsIgnoreAsterisks(hide);
          for (final end in ['！', '。', '？', '…', '!', '.', '?']) {
            for (final first in ['Wait$end', '“Wait$end”', '<<slow: “Wait$end”>>', '“^^Wait$end^^”']) {
              final text = '$first *whispers* Come here.';
              for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
                final why = '$mode $engine $hide $text';
                expect(lines.map((l) => l.text).join(' '), 'Wait$end Come here.', reason: why);
                expect(lines.last.style, engine == 'zonos3' ? 'whisper' : 'neutral', reason: why);
              }
            }
          }
        }
      }
    }
  });

  test('fullwidth punctuation separates new narration from a trailing attribution', () async {
    final s = TtsSettings()..load();
    await s.setExpression(mode: 'automatic');
    await s.setTtsEngine('zonos3');
    await s.setTtsNarrateQuotedOnly(true);
    for (final text in ['“Go！” She smiled。 “Ready？”', '“Go。” She smiled！ “Ready？”', '“Go？” She smiled。 “Ready！”']) {
      for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
        expect(lines.map((l) => l.style), ['neutral', 'happy'], reason: text);
        expect(lines.last.text, contains('Ready'), reason: text);
      }
    }
    for (final text in ['“Wait！” Mara shouted。 “Next。”', '“Wait？” she shouted。 “Next。”']) {
      final lines = await SpeechDirector(s).plan(text);
      expect(lines.map((l) => l.style), ['loud', 'neutral'], reason: text);
      expect(lines.first.text, contains('Wait'), reason: text);
    }
  });

  test('trailing punctuation stays with speech across sound and pause events', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final (engine, event) in [('elevenlabs', '[laughs]'), ('elevenlabs', '[[pause 500]]'), ('zonos3', '[[pause 500]]')]) {
        await s.setTtsEngine(engine);
        for (final text in ['Wait. ?! $event', 'Wait. $event ?!', '^^Wait.^^ ?! $event']) {
          final replay = await SpeechDirector(s).prepare(text);
          expect(replay.plain, 'Wait.?!', reason: '$mode $engine $text');
          expect(replay.lines.last.text, isEmpty);
          expect(replay.lines.last.sound ?? replay.lines.last.pauseMs, event == '[laughs]' ? 'laughs' : 500);
          final live = await planCall(s, text, incremental: true);
          expect(live.where((l) => l.text == '?!'), isEmpty, reason: text);
          expect(live.last.text, isEmpty, reason: text);
        }
      }
    }
  });

  test('a pause or sound can introduce punctuation before another direction', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final (engine, event) in [('zonos3', '[[pause 500]]'), ('elevenlabs', '[[pause 500]]'), ('elevenlabs', '[laughs]'), ('elevenlabs', '*laughs*')]) {
        await s.setTtsEngine(engine);
        for (final (tail, style) in [
          ('?! [slow] Really?', 'slow'),
          ('?! *whispers* Really?', 'whisper'),
          ('^^?! [slow] Really?^^', 'slow'),
          ('?! [laughs] Really?', 'neutral'),
        ]) {
          for (final text in ['$event $tail', 'Wait. $event $tail', '"Wait. $event $tail"']) {
            for (final live in [false, true]) {
              final heard = <String>[];
              Future<String?> read(String words) async {
                heard.add(words);
                return null;
              }

              final lines = live ? await planCall(s, text, incremental: true, readEmotion: read) : await SpeechDirector(s, readEmotion: read).plan(text);
              final why = '$text $mode $engine live=$live';
              expect(lines.last.text, '?! Really?', reason: why);
              expect(lines.last.style, style, reason: why);
              expect(lines.where((l) => l.text == '?!'), isEmpty, reason: why);
              expect(lines.any((l) => event.contains('pause') ? l.pauseMs == 500 : l.sound == 'laughs'), isTrue, reason: why);
              if (mode == 'automatic' && style == 'neutral' && engine == 'zonos3') expect(heard.last, '?! Really?', reason: why);
            }
          }
        }
      }
    }
  });

  test('groups of spaced punctuation keep a single utterance through events', () async {
    final s = TtsSettings()..load();
    await s.setOpenaiTtsModel('gpt-4o-mini-tts');
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['openai', 'zonos3', 'elevenlabs', 'piper']) {
        await s.setTtsEngine(engine);
        for (final end in ['?! ...', '! ? …', '！？ 。']) {
          for (final event in ['[[pause 500]]', '[laughs]']) {
            final text = '^^Wait.^^ $event $end';
            final replay = await SpeechDirector(s).prepare(text);
            final live = await planCall(s, text, incremental: true);
            for (final lines in [replay.lines, live]) {
              final words = lines.where((line) => line.text.isNotEmpty);
              expect(words.length, 1, reason: '$mode $engine $text');
              expect(words.single.text, startsWith('Wait.'), reason: text);
            }
            if (engine == 'openai') expect(replay.requests, hasLength(1), reason: text);
          }
        }
      }
    }
  });

  test('a comma after a nonverbal event belongs to the preceding words', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final (engine, event) in [('zonos3', '[[pause 500]]'), ('elevenlabs', '[laughs]')]) {
        await s.setTtsEngine(engine);
        for (final live in [false, true]) {
          final heard = <String>[];
          Future<String?> read(String words) async {
            heard.add(words);
            return null;
          }

          final text = '"Hold on $event, please."';
          final lines = live ? await planCall(s, text, incremental: true, readEmotion: read) : await SpeechDirector(s, readEmotion: read).plan(text);
          expect(lines.map((l) => l.text), ['Hold on,', '', 'please.'], reason: '$text $mode $live');
          expect(lines[1].sound ?? lines[1].pauseMs, engine == 'zonos3' ? 500 : 'laughs');
          if (mode == 'automatic') expect(heard.last, 'please.');
        }
      }
    }
  });

  test('shorthand next to parentheses preserves the words and real links keep their label', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper']) {
        await s.setTtsEngine(engine);
        for (final hide in [false, true]) {
          await s.setTtsIgnoreAsterisks(hide);
          for (final quoted in [false, true]) {
            await s.setTtsNarrateQuotedOnly(quoted);
            for (final (message, words, style) in [
              ('*whispers*(Keep this secret.)', '(Keep this secret.)', 'whisper'),
              ('*laughs*(Stay here.)', '(Stay here.)', 'neutral'),
              ('[whispers](https://example.org)', 'whispers', 'neutral'),
            ]) {
              final text = '"$message"';
              for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
                final why = '$mode $engine $text hide=$hide quoted=$quoted';
                expect(lines.single.text, words, reason: why);
                expect(lines.single.style, engine == 'piper' ? 'neutral' : style, reason: why);
              }
            }
          }
        }
      }
    }
  });

  test('an italic sentence can introduce a shorthand action for unquoted speech', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final hide in [false, true]) {
        await s.setTtsIgnoreAsterisks(hide);
        const text = '*She leaned in.* *whispers* Come here.';
        for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
          expect(lines.last.text, 'Come here.', reason: '$mode hide=$hide');
          expect(lines.last.style, 'whisper');
          expect(lines.first.text, hide ? 'Come here.' : 'She leaned in.');
        }
      }
    }
  });

  test('events keep the preceding clause attached to its punctuation and quote break', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final (engine, event) in [('zonos3', '[[pause 500]]'), ('elevenlabs', '[laughs]'), ('elevenlabs', '[[pause 500]]'), ('piper', '[[pause 500]]')]) {
        await s.setTtsEngine(engine);
        for (final (suffix, expected, style) in [('! [slow] Come here.', 'Hold on! Come here.', 'slow'), ('" "Next.', 'Hold on. Next.', 'neutral')]) {
          final text = '"Hold on $event$suffix"';
          for (final live in [false, true]) {
            final heard = <String>[];
            Future<String?> read(String line) async {
              heard.add(line);
              return null;
            }

            final lines = live ? await planCall(s, text, incremental: true, readEmotion: read) : await SpeechDirector(s, readEmotion: read).plan(text);
            final why = '$text $mode $engine live=$live';
            expect(lines.map((l) => l.text).where((w) => w.isNotEmpty).join(' '), expected, reason: why);
            expect(lines.last.style, engine == 'piper' ? 'neutral' : style, reason: why);
            if (engine != 'piper') {
              expect(lines[1].sound ?? lines[1].pauseMs, event == '[laughs]' ? 'laughs' : 500, reason: why);
              if (mode == 'automatic') expect(heard, ['Hold on', if (style == 'neutral') 'Next.'], reason: why);
            }
          }
        }
      }
    }
  });

  test('quote-only playback keeps dialogue adjacent to a label or a cue', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper']) {
        await s.setTtsEngine(engine);
        for (final only in [true, false]) {
          await s.setTtsNarrateQuotedOnly(only);
          for (final label in ['[[whispers]]', '[[pause 500]]', '[whispers]', '[note]']) {
            for (final phrase in ['"Stay close."', '“Stay close.”', '"Wait!"', '"First. And second."']) {
              final text = '$label($phrase)';
              final plain = '$label ($phrase)';
              final expected = await SpeechDirector(s).prepare(plain);
              for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
                final why = '$mode $engine $only $text';
                expect(lines.map((l) => l.text).join(' '), expected.lines.map((l) => l.text).join(' '), reason: why);
                expect(lines.map((l) => l.style), expected.lines.map((l) => l.style), reason: why);
                expect(lines.map((l) => l.pauseMs), expected.lines.map((l) => l.pauseMs), reason: why);
                expect(lines.map((l) => l.text).join(' '), contains(phrase.substring(1, phrase.length - 1)), reason: why);
              }
            }
          }
        }
      }
    }
  });
}
