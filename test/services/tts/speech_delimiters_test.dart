// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/services/tts_playback/speech_direction.dart';

import 'speech_call.dart';

void main() {
  test('a stray opener leaves later valid speech cues and closed actions intact', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        for (final only in [true, false]) {
          await s.setTtsNarrateQuotedOnly(only);
          for (final hide in [true, false]) {
            await s.setTtsIgnoreAsterisks(hide);
            for (final ending in [
              '"*laughs* Quiet."',
              '"*whispers* Quiet."',
              '*She mutters. [whispers] Stay.* "Quiet."',
              '**Aside with *inner* text.** "Quiet."',
            ]) {
              for (final prefix in ['*', '**', '***']) {
                final words = 'Unfinished. "Hi." $ending';
                for (final live in [false, true]) {
                  Future<List<SpeechLine>> plan(String message) => live ? planCall(s, message, incremental: true) : SpeechDirector(s).plan(message);
                  final expected = await plan(words);
                  final actual = await plan('$prefix$words');
                  final why = '$engine $only $hide $mode $live $prefix$words';
                  expect(
                    actual.map((l) => l.text).where((w) => w.isNotEmpty).join(' '),
                    expected.map((l) => l.text).where((w) => w.isNotEmpty).join(' '),
                    reason: why,
                  );
                  expect(actual.last.style, expected.last.style, reason: why);
                  expect(actual.map((l) => l.sound).nonNulls, expected.map((l) => l.sound).nonNulls, reason: why);
                }
              }
            }
          }
        }
      }
    }
  });

  test('live lookahead expiry retires only unmatched runs and keeps closed spans', () async {
    final s = TtsSettings()..load();
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final only in [true, false]) {
        await s.setTtsNarrateQuotedOnly(only);
        for (final engine in ['zonos3', 'piper']) {
          await s.setTtsEngine(engine);
          final text = '*Unfinished. "Hi." "*whispers* Quiet." **Do not read [slow] this.** *Open again. *Hidden.* ${'"Keep speaking." ' * 540}"Done."';
          for (final lines in [await planCall(s, text, incremental: true), await SpeechDirector(s).plan(text)]) {
            final words = lines.map((l) => l.text).join(' ');
            expect(words, isNot(contains('Hidden.')));
            expect(words, isNot(contains('Do not read')));
            expect(words, isNot(contains('whispers')));
            expect('Keep speaking.'.allMatches(words), hasLength(540));
            expect(lines.firstWhere((l) => l.text.contains('Quiet.')).style, engine == 'piper' ? 'neutral' : 'whisper');
            expect(lines.last.style, 'neutral');
          }
        }
      }
    }
  });

  test('emphasis before parentheses never depends on a star in later dialogue or math', () async {
    final s = TtsSettings()..load();
    await s.setTtsIgnoreAsterisks(true);
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final (phrase, want) in [
        ('*She nods*(quietly) "2*3 is 6."', '(quietly) 23 is 6.'),
        ('The function *f*(x) = 2*3.', 'The function (x) = 23.'),
        ('The function *f*(x) is "*very* smooth."', 'The function (x) is smooth.'),
        ('*She nods*(quietly) "What the f***ing heck?"', '(quietly) What the fing heck?'),
      ]) {
        final parts = await SpeechDirector(s).passages(Stream.fromIterable([phrase, 'More.'])).toList();
        expect(parts.first.text, phrase, reason: phrase);
        for (final lines in [await SpeechDirector(s).plan(phrase), await planCall(s, phrase, incremental: true)]) {
          expect(lines.map((l) => l.text).join(' '), want, reason: phrase);
          expect(lines.last.style, 'neutral');
        }
      }
    }
  });

  test('closed shorthand after a stray opener survives every long-call split', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        for (final hide in [true, false]) {
          await s.setTtsIgnoreAsterisks(hide);
          for (final only in [true, false]) {
            await s.setTtsNarrateQuotedOnly(only);
            final text = '*Unfinished. "Hi." "*whispers* Quiet." "*laughs* Over." ${'"Keep speaking." ' * 525}"Done."';
            final expected = await SpeechDirector(s).plan(text);
            final live = await planCall(s, text, incremental: true);
            final why = '$mode $engine hide=$hide only=$only';
            expect(live.map((l) => l.text).join(' ').contains('whispers'), isFalse, reason: why);
            expect(live.map((l) => l.text).join(' ').contains('laughs'), isFalse, reason: why);
            expect(live.map((l) => l.sound).nonNulls, expected.map((l) => l.sound).nonNulls, reason: why);
            expect(live.firstWhere((l) => l.text.contains('Quiet.')).style, expected.firstWhere((l) => l.text.contains('Quiet.')).style, reason: why);
          }
        }
      }
    }
  });

  test('a quoted opener or operator cannot confirm a censored word as adjacent formatting', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final only in [true, false]) {
        await s.setTtsNarrateQuotedOnly(only);
        for (final middle in ['"**bold**" words', '“**bold**” words', 'about 2**3', 'about (x+2)**3', 'about 2**(x+2)', 'about 2**-y']) {
          final text = '*She muttered f***ing $middle. [whispers] Hidden.* "Hello."';
          for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
            expect(lines.map((l) => l.text), ['Hello.'], reason: text);
            expect(lines.single.style, 'neutral', reason: text);
          }
          final parts = await SpeechDirector(s).passages(Stream.fromIterable([text, 'More.'])).toList();
          expect(parts.first.text, text, reason: text);
        }
      }
    }
  });

  test('a long hidden action closes before a parenthetical in the arriving sentence', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final only in [true, false]) {
        await s.setTtsNarrateQuotedOnly(only);
        final start = '*She waits. ${'Stay here. ' * 230}';
        const end = 'She nods*(quietly) "Hello."';
        final more = await SpeechDirector(s).passages(Stream.fromIterable([start, '*whispers*3 times.', 'Then she turns.* "Done."', 'Next.'])).toList();
        expect(more.first.text, endsWith('Then she turns.* "Done."'));
        final chunks = await SpeechDirector(s).passages(Stream.fromIterable([start, end, 'Next.'])).toList();
        expect(chunks.first.text, endsWith(end));
        expect(chunks.last.text, 'Next.');
        final text = '$start$end ${'"Keep speaking." ' * 540}"Done."';
        final spoken = (await planCall(s, text, incremental: true)).map((l) => l.text).join(' ');
        expect(spoken, startsWith(only ? 'Hello.' : '(quietly) Hello.'));
        expect('Keep speaking.'.allMatches(spoken), hasLength(540));
        expect(spoken, endsWith('Done.'));
      }
    }
  });

  test('only an expired opener becomes literal while a fresh aside still hides its words', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [true, false]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final marker in ['*', '**', '***']) {
          for (final count in [2042, 2043, 2044, 2045]) {
            final text = '*Unfinished. ${'Go. ' * count}${marker}Hidden. [whispers] Secret.$marker "Hello."';
            final reads = <String>[];
            Future<String?> read(String input) async {
              reads.add(input);
              return null;
            }

            final live = await planCall(s, text, incremental: true, readEmotion: read);
            final replay = await SpeechDirector(s).prepare(text);
            final why = '$marker $count $quotes $mode';
            expect(live.map((l) => l.text).join(' '), replay.plain, reason: why);
            expect(live.last.style, 'neutral', reason: why);
            expect(live.last.text, endsWith('Hello.'), reason: why);
            expect(reads.join(' '), isNot(contains('Secret.')), reason: why);
            if (mode == 'automatic') expect(reads, contains('Hello.'), reason: why);
          }
        }
      }
    }
  });

  test('invisible emoji remnants cannot produce an extra request or erase meaningful symbols', () async {
    final s = TtsSettings()..load();
    await s.setOpenaiTtsModel('gpt-4o-mini-tts');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'openai']) {
        await s.setTtsEngine(engine);
        for (final tail in ['❤️', '👩‍👩‍👧', '\uFE0E', '\uFE0F', '\u200D', '\u200C', '\u200B', '\u2060', '\u{E0101}', '\u0301', '\uFE0F — \u200D']) {
          final text = '[slow] Wait. [neutral] $tail';
          final d = SpeechDirector(s);
          final plan = await d.prepare(text);
          final live = SpeechDirector(s);
          final parts = live.passages(Stream.fromIterable(callChunks(text, incremental: true)));
          final streamed = await parts.asyncMap(live.preparePassage).expand((p) => engine == 'zonos3' ? p.nativeRequests : p.streamRequests).toList();
          for (final jobs in [engine == 'zonos3' ? plan.nativeRequests : plan.requests, streamed]) {
            expect(jobs, hasLength(1), reason: '$engine $mode ${tail.runes}');
            if (tail.contains('—')) {
              expect(jobs.single.text, startsWith('Wait.'), reason: text);
            } else {
              expect(jobs.single.text, 'Wait.', reason: text);
            }
          }
        }
        for (final word in ['e\u0301', 'A\u200DB', 'B\uFE0F', '∞', '&', '%', '+']) {
          final plan = await SpeechDirector(s).prepare('[slow] Wait. [neutral] $word');
          expect(plan.lines.last.text, word);
          expect(plan.lines.last.style, 'neutral');
        }
      }
    }
  });

  test('successive unmatched openings do not prevent earlier dialogue from streaming', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [false, true]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        final source = [for (int i = 0; i < 6; i++) '*Unfinished. ${'"Speak again." ' * 320}', '*Paused. [whispers] Hidden.* "Finally."'];
        final d = SpeechDirector(s);
        final parts = await d.passages(Stream.fromIterable(source)).toList();
        expect(parts.length, greaterThan(2));
        expect(parts.first.text, isNot(contains('Finally.')));
        final lines = await Stream.fromIterable(parts).asyncMap(d.preparePassage).expand((p) => p.lines).toList();
        final words = lines.map((l) => l.text).join(' ');
        expect('Speak again.'.allMatches(words), hasLength(1920));
        expect(words, endsWith('Finally.'));
        expect(words, isNot(contains('Hidden.')));
        expect(lines.last.style, 'neutral');
      }
    }
  });

  test('retiring a stray marker does not release an aside starting just before expiry', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [true, false]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        final text = '*Unfinished. ${'"Keep speaking." ' * 481}*She hides [whispers] this. Still hidden.* "Hello."';
        final live = await planCall(s, text, incremental: true);
        final replay = await SpeechDirector(s).prepare(text);
        expect(live.map((l) => l.text).join(' '), replay.plain);
        expect(live.last.style, 'neutral');
        expect(live.last.text, endsWith('Hello.'));
      }
    }
  });

  test('partial closes keep the inner emphasis hidden in replay and short or long calls', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [true, false]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final (opening, closing) in [('***', '**'), ('***', '*'), ('**', '*')]) {
          for (final n in [0, 540]) {
            final text = '$opening[whispers] Hidden.$closing "Hello."${' "Keep speaking."' * n}';
            for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
              final why = '$mode $quotes $opening $closing $n';
              expect(lines.map((l) => l.text).join(' '), 'Hello.${' Keep speaking.' * n}', reason: why);
              expect(lines.every((l) => l.style == 'neutral'), isTrue, reason: why);
            }
          }
        }
      }
    }
  });

  test('Markdown titles and targets never become dialogue, cues or classifier input', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final (source, expected) in [
        ('Read [the guide](https://example.org "title").', 'Read the guide.'),
        ('Read [the guide](https://example.org "title. More here!").', 'Read the guide.'),
        ('Read [the guide](https://example.org/[whispers]) again.', 'Read the guide again.'),
        ('[whispers](https://example.org "title") now.', 'whispers now.'),
      ]) {
        final reads = <String>[];
        Future<String?> read(String value) async {
          reads.add(value);
          return null;
        }

        for (final result in [await SpeechDirector(s, readEmotion: read).plan(source), await planCall(s, source, incremental: true, readEmotion: read)]) {
          expect(result.map((l) => l.text).join(' '), expected, reason: '$source $mode');
          expect(result.map((l) => l.style), everyElement('neutral'));
        }
        expect(reads.join(' '), isNot(contains('example.org')));
        expect(reads.join(' '), isNot(contains('title')));
      }
    }
  });

  test('quoted words in a link label are spoken without the target', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [false, true]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        const source = '[Read "this"](https://example.org)';
        for (final result in [await SpeechDirector(s).plan(source), await planCall(s, source, incremental: true)]) {
          expect(result.map((l) => l.text).join(' '), quotes ? 'this' : 'Read this');
          expect(result.map((l) => l.style), everyElement('neutral'));
        }
      }
    }
  });

  test('link metadata stays out of live and replay requests across engines', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper', 'elevenlabs', 'openai']) {
        await s.setTtsEngine(engine);
        for (final source in [
          'Read [the guide](https://example.org/Chapter_(book) "He whispered. [sad] (Title)").',
          'Read [the guide](https://example.org/^[whispers]^).',
          'Read [the guide](https://example.org/ "Long ${'title. ' * 300} final").',
        ]) {
          final d = SpeechDirector(s);
          final passages = d.passages(Stream.fromIterable(callChunks(source, incremental: true)));
          for (final plans in [
            [await SpeechDirector(s).prepare(source)],
            await passages.asyncMap(d.preparePassage).toList(),
          ]) {
            final why = '$engine $mode ${source.length}';
            for (final requests in [plans.expand((p) => p.requests), plans.expand((p) => p.streamRequests), plans.expand((p) => p.nativeRequests)]) {
              expect(requests.map((l) => l.text), ['Read the guide.'], reason: why);
              expect(requests.single.style, 'neutral', reason: why);
            }
          }
        }
      }
    }
  });

  test('a long destination is skipped across chunks and an unfinished phrase stays readable', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'automatic');
    for (final text in [
      'Read [the guide](https://example.org "${'Long. ' * 1450}end"). Now.',
      'Read [the guide](https://example.org "a ) and a ("). Now.',
      'Read [the guide](https://example.org "See (also)"). Now.',
    ]) {
      final d = SpeechDirector(s);
      final parts = d.passages(Stream.fromIterable(callChunks(text, incremental: true)));
      final spoken = await parts.asyncMap(d.preparePassage).map((p) => p.plain).join(' ');
      expect(spoken, 'Read the guide. Now.');
    }
    const literal = 'Read [the guide](unfinished. Now.';
    expect((await planCall(s, literal, incremental: true)).map((l) => l.text).join(' '), literal);
  });

  test('a standalone joiner after an emoji cannot change a preceding word', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'directed');
    for (final (tail, word) in [('❤️', 'Wait.'), ('👩‍👩‍👧', 'Wait.'), ('❤️!', 'Wait.!')]) {
      final source = '[slow] Wait. [neutral] $tail';
      final replay = await SpeechDirector(s).prepare(source);
      expect(replay.plain, word);
      expect(replay.nativeRequests.single.style, 'slow');
    }
  });

  test('emoji between quotes or directions keeps the sentence break and the next punctuation', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final symbol in ['❤️', '👩‍👩‍👧', '\u200D', '\u0301']) {
        for (final label in ['[happy] ?! Really?', '<<happy: ?! Really?>>', '?! [happy] Really?']) {
          final message = '[slow] Wait. $symbol $label';
          for (final lines in [await SpeechDirector(s).plan(message), await planCall(s, message, incremental: true)]) {
            expect(lines.map((l) => l.text), ['Wait.', '?! Really?'], reason: '$mode $message');
            expect(lines.map((l) => l.style), ['slow', 'happy'], reason: '$mode $message');
          }
        }
        final message = '"Wait" $symbol "Really?"';
        for (final lines in [await SpeechDirector(s).plan(message), await planCall(s, message, incremental: true)]) {
          expect(lines.map((l) => l.text).join(' '), 'Wait. Really?', reason: '$mode $message');
        }
      }
    }
  });

  test('a split label with inner brackets never exposes a link title as dialogue', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsNarrateQuotedOnly(true);
    for (final tag in ['[note]', '[slow]', r'\[item\]', '[one [two] three]']) {
      final raw = '[Read $tag now. Again](page "Secret title") "Go."';
      for (final mode in ['directed', 'automatic']) {
        await s.setExpression(mode: mode);
        final reads = <String>[];
        Future<String?> read(String text) async {
          reads.add(text);
          return null;
        }

        final lines = await planCall(s, raw, incremental: true, readEmotion: read);
        final replay = await SpeechDirector(s, readEmotion: read).prepare(raw);
        final why = '$tag $mode $reads';
        expect(lines.map((l) => l.text).join(' '), 'Go.', reason: why);
        expect(replay.plain, 'Go.', reason: why);
        expect(replay.nativeRequests.map((r) => r.text), ['Go.'], reason: why);
        expect(replay.requests.map((r) => r.text), ['Go.'], reason: why);
        expect(replay.streamRequests.map((r) => r.text), ['Go.'], reason: why);
        expect(reads, isNot(contains('Secret title')), reason: why);
      }
    }
  });

  test('a complete label containing nested speech cues keeps its destination hidden', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsNarrateQuotedOnly(true);
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      const source = '[Read [[pause 500]] "now"](page "Secret title") "Go."';
      final replay = await SpeechDirector(s).prepare(source);
      expect(replay.plain, 'now. Go.');
      expect(replay.nativeRequests.map((line) => line.text).join(' '), 'now. Go.');
      final live = await planCall(s, source, incremental: true);
      expect(live.map((l) => l.text).join(' '), replay.plain);
    }
  });

  test('malformed links never swallow the rest of a long call', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsNarrateQuotedOnly(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      final short = '${'Hello. ' * 1200}Read [guide](unfinished. "Stay here."';
      for (final lines in [await SpeechDirector(s).plan(short), await planCall(s, short, incremental: true)]) {
        expect(lines.single.text, 'Stay here.');
      }
      for (final prefix in ['Read [the guide](unfinished. ', 'Read [the guide](unfinished. More words. ']) {
        final source = '$prefix${'"Keep speaking." ' * 540}"Done."';
        for (final lines in [await SpeechDirector(s).plan(source), await planCall(s, source, incremental: true)]) {
          final words = lines.map((l) => l.text).join(' ');
          expect('Keep speaking.'.allMatches(words), hasLength(540));
          expect(words, endsWith('Done.'));
        }
      }
    }
  });

  test('a parenthetical after a double bracket cue keeps its ordinary words', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'directed');
    const source = '[[whispers]](she said) "Hello."';
    for (final lines in [await SpeechDirector(s).plan(source), await planCall(s, source, incremental: true)]) {
      expect(lines.map((l) => l.text).join(' '), '(she said) Hello.');
      expect(lines.last.style, 'whisper');
    }
  });
}
