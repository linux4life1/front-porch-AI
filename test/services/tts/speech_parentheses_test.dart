// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/services/tts_playback/speech_direction.dart';
import 'package:front_porch_ai/services/tts_playback/speech_links.dart';
import 'package:front_porch_ai/services/tts_playback/speech_passages.dart';

import 'speech_call.dart';

void main() {
  test('empty Markdown images leave no spoken marker in replay or live calls', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['off', 'automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final (source, expected) in [
        ('Hello ![](pic.png) world.', 'Hello world.'),
        if (mode != 'off') ('Go!![](pic.png) now.', 'Go! now.'),
        if (mode != 'off') ('Hello ![](a(b).png "Hidden. Still hidden.") world.', 'Hello world.'),
      ]) {
        for (final lines in [await SpeechDirector(s).plan(source), await planCall(s, source, incremental: true)]) {
          expect(lines.map((l) => l.text).join(' '), expected, reason: '$mode $source');
          expect(lines.last.style, 'neutral', reason: '$mode $source');
        }
      }
    }
  });

  test('empty image handling preserves escaped punctuation and unfinished markup', () {
    final links = SpeechLinks(SpeechCues.isDoubleCue);
    expect(links.push(r'Go\![](pic.png) now.', last: true), r'Go\! now.');
    expect(links.push('Wait ![](unfinished', last: true), 'Wait ![](unfinished');
    expect(links.push('Go![slow] Now.', last: true), 'Go![slow] Now.');
  });

  test('a quoted operand inside narration stays hidden through the actual closing stars', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final only in [true, false]) {
        await s.setTtsNarrateQuotedOnly(only);
        for (final marker in ['*', '**', '***']) {
          for (final tail in [' then nods.', ' then *nods* slowly.', ' and smiles. Still hidden.', ' (again)']) {
            final hinted = mode == 'automatic' && tail.contains('smiles');
            for (final operand in ['She labels qty', 'She writes 2', '2', 'x']) {
              for (final cue in ['', '[whispers] ']) {
                final text = '$marker$operand$marker(cost) "${cue}Large."$tail$marker "Hello."';
                final reads = <String>[];
                Future<String?> read(String words) async {
                  reads.add(words);
                  return null;
                }

                for (final lines in [await SpeechDirector(s, readEmotion: read).plan(text), await planCall(s, text, incremental: true, readEmotion: read)]) {
                  expect(lines.map((l) => l.text), ['Hello.'], reason: text);
                  expect(lines.last.style, hinted ? 'happy' : 'neutral', reason: text);
                }
                expect(reads, mode == 'automatic' && !hinted ? ['Hello.', 'Hello.'] : <String>[], reason: text);
              }
            }
          }
        }
      }
    }
  });

  test('sentence punctuation after a double-bracket cue stays in the parenthetical', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper']) {
        await s.setTtsEngine(engine);
        for (final action in ['Wait.', 'Really?', 'Quiet…', 'Hush!', 'Voilà!', 'No?!', '好的。', '好？', 'Again...', 'Slowly, please.']) {
          for (final cue in ['[[whispers]]', '[[pause 500]]']) {
            final msg = '$cue($action) Hello.';
            final expected = await SpeechDirector(s).prepare('$cue ($action) Hello.');
            for (final lines in [await SpeechDirector(s).plan(msg), await planCall(s, msg, incremental: true)]) {
              expect(lines.map((l) => l.text), expected.lines.map((l) => l.text), reason: msg);
              expect(lines.map((l) => l.style), expected.lines.map((l) => l.style), reason: msg);
              expect(lines.map((l) => l.pauseMs), expected.lines.map((l) => l.pauseMs), reason: msg);
            }
          }
        }
      }
    }
  });

  test('expiring a stray bracket keeps newer labels and double cues across a live sentence break', () async {
    final s = TtsSettings()..load();
    final prefix = '[note ${'Word here. ' * 744}';
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper']) {
        await s.setTtsEngine(engine);
        for (final (label, expected) in [
          ('[[whispers]](page?q=1 "First. Second.")', '[[whispers]]'),
          ('[[pause 500]](guide.html "First. Second.")', '[[pause 500]]'),
          ('[Guide](guide.html "First. Second.")', 'Guide'),
          ('[First. Second.](https://example.com)', 'First. Second.'),
          ('[See [Guide](page "First. Second.") here](page)', 'See Guide here'),
        ]) {
          const spoken = '"Stay close."';
          final lines = await planCall(s, '$prefix$label $spoken', incremental: true);
          final ideal = await planCall(s, '$prefix$expected $spoken', incremental: true);
          String words(List<SpeechLine> items) => items.map((l) => l.text).where((t) => t.isNotEmpty).join(' ');
          expect(words(lines).substring(prefix.trim().length), words(ideal).substring(prefix.trim().length), reason: label);
          expect(lines.last.style, ideal.last.style, reason: label);
          expect(lines.where((l) => l.pauseMs > 0).map((l) => l.pauseMs), ideal.where((l) => l.pauseMs > 0).map((l) => l.pauseMs), reason: label);
        }
      }
    }
  });

  test('a chain of split titles releases complete labels and keeps the next cue intact', () {
    final links = SpeechLinks(SpeechCues.isDoubleCue);
    final result = StringBuffer();
    const label = '[[whispers]]';
    final words = 'Read this. ' * 60;
    for (var i = 0; i < 40; i++) {
      if (i == 0) {
        result.write(links.push('$words$label(page "Part one. '));
      } else {
        result.write(links.push('Part two.") $words$label(page "Part one. '));
      }
    }
    expect(result.length, greaterThan(20 * words.length));
    expect(result.toString(), endsWith(label));
    result.write(links.push('Part two.")', last: true));
    expect(result.toString(), List.filled(40, '$words$label').join(' '));
  });

  test('an opening parenthesis at a line break keeps quoted dialogue beside a cue or label', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final only in [true, false]) {
        await s.setTtsNarrateQuotedOnly(only);
        for (final label in ['[whispers]', '[[pause 500]]', '[[whispers]]', '[Guide]']) {
          for (final gap in ['\n', '\r\n', '  \n \n  ']) {
            for (final line in ['"Stay."', '“Stay.”', '"Stay close."', '"Stay. Wait."']) {
              final text = '$label($gap$line)';
              final spaced = '$label ($gap$line)';
              final expected = await planCall(s, spaced, incremental: true);
              final replay = await SpeechDirector(s).plan(text);
              final live = await planCall(s, text, incremental: true);
              final why = '$mode $text only=$only';
              expect(replay.map((l) => l.text).join(' '), contains('Stay'), reason: why);
              expect(live.map((l) => l.text).join(' '), contains('Stay'), reason: why);
              expect(live.map((l) => l.text).join(' '), expected.map((l) => l.text).join(' '), reason: why);
              expect(live.lastWhere((l) => l.text.contains('Stay')).style, expected.lastWhere((l) => l.text.contains('Stay')).style, reason: why);
              expect(live.where((l) => l.pauseMs > 0).map((l) => l.pauseMs), expected.where((l) => l.pauseMs > 0).map((l) => l.pauseMs), reason: why);
            }
          }
          for (final url in ['page', '<>', 'https://example.org?q=1']) {
            final raw = '$label(\n$url\n"Hidden.") "Stay."';
            for (final lines in [await SpeechDirector(s).plan(raw), await planCall(s, raw, incremental: true)]) {
              final words = lines.map((l) => l.text).join(' ');
              expect(words, isNot(contains('Hidden')), reason: raw);
              expect(words, contains('Stay.'), reason: raw);
            }
          }
        }
      }
    }
  });

  test('a newline after a quoted operand does not finish a filtered action', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final only in [true, false]) {
        await s.setTtsNarrateQuotedOnly(only);
        for (final gap in ['\n', '\r\n', '\n \n']) {
          for (final prefix in ['She labels qty', 'She labels 2', 'x', '2']) {
            for (final quoted in ['"Large."', '“[slow] Large.”']) {
              final text = '*$prefix*(cost) $quoted${gap}then nods.* "Hello."';
              final reads = <String>[];
              Future<String?> read(String words) async {
                reads.add(words);
                return null;
              }

              for (final lines in [await SpeechDirector(s, readEmotion: read).plan(text), await planCall(s, text, incremental: true, readEmotion: read)]) {
                expect(lines.map((l) => l.text), ['Hello.'], reason: text);
                expect(lines.last.style, 'neutral', reason: text);
              }
              expect(reads, mode == 'automatic' ? ['Hello.', 'Hello.'] : <String>[], reason: text);
            }
          }
        }
      }
    }
  });

  test('an action before a spoken attribution stays hidden throughout a long call', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final only in [false, true]) {
        await s.setTtsNarrateQuotedOnly(only);
        for (final attribution in ['she whispered.', 'she replied.', 'then she left.']) {
          final prefix = '*She pauses*(quietly) "Stay close," $attribution';
          final source = '$prefix ${'He waited. ' * 750}"Done."';
          final reads = <String>[];
          Future<String?> read(String words) async {
            reads.add(words);
            return null;
          }

          for (final lines in [await SpeechDirector(s, readEmotion: read).plan(source), await planCall(s, source, readEmotion: read, incremental: true)]) {
            final words = lines.map((l) => l.text).join(' ');
            expect(words, isNot(contains('She pauses')), reason: prefix);
            expect(words, contains('Stay close'), reason: prefix);
            expect(words, endsWith('Done.'), reason: prefix);
            expect('He waited.'.allMatches(words), hasLength(only ? 0 : 750), reason: prefix);
            if (mode == 'automatic' && attribution.contains('whispered')) {
              expect(lines.firstWhere((l) => l.text.contains('Stay close')).style, 'whisper', reason: prefix);
            }
          }
          expect(reads.join(' '), isNot(contains('She pauses')));
        }
      }
    }
  });

  test('Unicode punctuation inside a parenthetical is distinct from a path or query', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper']) {
        await s.setTtsEngine(engine);
        for (final cue in ['[[whispers]]', '[[pause 500]]']) {
          for (final value in [
            '好了，走吧。',
            '等等。听我说。',
            '真好！走吗？',
            'Wait—',
            'Wait–',
            'Slow…now',
            'Vale—bien',
            'こんにちは、世界',
            'guide.html',
            'page?q=1',
            'https://example.org/p',
            '/path',
            '../a',
            'page#top',
          ]) {
            final path = value.contains(RegExp(r'[./?#]'));
            final text = '$cue($value) Hello.';
            final expected = await SpeechDirector(s).prepare(path ? '$cue Hello.' : '$cue ($value) Hello.');
            for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
              expect(lines.map((l) => l.text), expected.lines.map((l) => l.text), reason: text);
              expect(lines.map((l) => l.style), expected.lines.map((l) => l.style), reason: text);
              expect(lines.map((l) => l.pauseMs), expected.lines.map((l) => l.pauseMs), reason: text);
            }
          }
        }
      }
    }
  });

  test('a complete spoken attribution after an action can play without waiting for the rest of the call', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final only in [true, false]) {
        await s.setTtsNarrateQuotedOnly(only);
        for (final prefix in ['*She pauses*(quietly) "Stay close," she whispered.', '*She nods*(softly) “All right,” she replied.']) {
          final list = await SpeechDirector(s).passages(Stream.fromIterable([prefix, 'He waited.', 'Another day passed.'])).toList();
          expect(list.first.text, prefix, reason: prefix);
          expect(list.last.text, 'Another day passed.');
        }
      }
    }
  });

  test('a later footnote does not suppress dialogue following an action or function', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final only in [true, false]) {
        await s.setTtsNarrateQuotedOnly(only);
        for (final (source, want) in [
          ('*She leans in*(quietly) "Stay close." (See note*.) "Ready?"', 'Stay close.'),
          ('*She leans in*(quietly) "Stay close." See note*. "Ready?"', 'Stay close.'),
          ('*She nods*(softly) “Stay close.” (See note*.) “Ready?”', 'Stay close.'),
          ('*f*(x) says "See note*."', 'See note'),
          ('The function *f*(x) says "See note*."', 'See note'),
        ]) {
          final reads = <String>[];
          Future<String?> read(String words) async {
            reads.add(words);
            return null;
          }

          for (final lines in [await SpeechDirector(s, readEmotion: read).plan(source), await planCall(s, source, incremental: true, readEmotion: read)]) {
            final words = lines.map((l) => l.text).join(' ');
            expect(words, contains(want), reason: source);
            expect(words, isNot(contains('She leans')), reason: source);
            if (source.contains('Ready')) expect(words, contains('Ready?'), reason: source);
            expect(lines.last.style, 'neutral', reason: source);
          }
          if (mode == 'automatic') expect(reads.join(' '), contains(want), reason: source);
        }
      }
    }
  });
  test('a dash can separate words within a double-cue parenthetical', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final dash in ['—', '–']) {
        final message = '[[whispers]](Wait${dash}really?) Hello.';
        for (final lines in [await SpeechDirector(s).plan(message), await planCall(s, message, incremental: true)]) {
          expect(lines.single.text, '(Wait${dash}really?) Hello.');
          expect(lines.single.style, 'whisper');
        }
      }
    }
  });

  test('a cue touching a multiword parenthetical delivers the same words as a spaced cue', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper']) {
        await s.setTtsEngine(engine);
        for (final label in ['[whispers]', '[slow]', '[laughs]', '[[whispers]]', '[[pause 500]]']) {
          for (final phrase in ['stay very still', 'be still. Another word.', 'stay\nstill', 'stay there "please."', 'stay here now']) {
            final source = '$label($phrase) Hello.';
            final spaced = '$label ($phrase) Hello.';
            for (final live in [false, true]) {
              final reads = <String>[];
              Future<String?> read(String words) async {
                reads.add(words);
                return null;
              }

              Future<List<SpeechLine>> run(String text) =>
                  live ? planCall(s, text, incremental: true, readEmotion: read) : SpeechDirector(s, readEmotion: read).plan(text);
              final lines = await run(source);
              final original = List.of(reads);
              reads.clear();
              final expected = await run(spaced);
              final why = '$mode $engine $source live=$live';
              expect(original.join(" "), reads.join(" "), reason: why);
              expect(lines.map((l) => l.text).join(' '), expected.map((l) => l.text).join(' '), reason: why);
              expect(lines.last.style, expected.last.style, reason: why);
              expect(lines.where((l) => l.pauseMs > 0).length, expected.where((l) => l.pauseMs > 0).length, reason: why);
            }
          }
        }
      }
    }
  });

  test('the active modes preserve literal parentheticals and remove actual link destinations only once', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final source in ['[Guide](stay very still) Hello.', 'Read [note](the next step).', 'Read [the guide](unfinished. Now.']) {
        for (final lines in [await SpeechDirector(s).plan(source), await planCall(s, source, incremental: true)]) {
          expect(lines.map((l) => l.text).join(' '), source);
          expect(lines.last.style, 'neutral');
        }
      }
      for (final text in ['[whispers](https://example.org) Hello.', '[whispers](guide.html "Secret.") Hello.']) {
        for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
          expect(lines.single.text, 'whispers Hello.');
          expect(lines.single.style, 'neutral');
        }
      }
    }
  });

  test('an italic function can touch its argument before quoted dialogue with a footnote', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final only in [true, false]) {
        await s.setTtsNarrateQuotedOnly(only);
        for (final source in ['*f*(x) "See note*."', 'The function *f*(x) "See note*."', '*g*(z) “See note*.”']) {
          final reads = <String>[];
          Future<String?> read(String input) async {
            reads.add(input);
            return null;
          }

          for (final lines in [await SpeechDirector(s, readEmotion: read).plan(source), await planCall(s, source, incremental: true, readEmotion: read)]) {
            final spoken = lines.map((l) => l.text).join(' ');
            expect(spoken, contains('See note.'), reason: source);
            expect(lines.last.style, 'neutral', reason: source);
          }
          if (mode == 'automatic') expect(reads.join(' '), contains('See note.'), reason: source);
        }
      }
    }
  });

  test('filtering several call fragments never turns a quote in an action into a final passage', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final only in [true, false]) {
        await s.setTtsNarrateQuotedOnly(only);
        for (final aside in ['[OOC: check. ok]', '(OOC: check. ok)', '<think>One. Two.</think>', '[OOC: First. Now. Last.] <think>One. Two.</think>']) {
          for (final cue in ['', '[slow] ']) {
            for (final prefix in ['', 'She waited. ' * 182]) {
              final text = '*${prefix}She labels qty*(cost) "${cue}Large." $aside then nods.* "Hello."';
              final reads = <String>[];
              Future<String?> read(String input) async {
                reads.add(input);
                return null;
              }

              for (final lines in [await SpeechDirector(s, readEmotion: read).plan(text), await planCall(s, text, incremental: true, readEmotion: read)]) {
                expect(lines.map((l) => l.text), ['Hello.'], reason: text);
                expect(lines.last.style, 'neutral', reason: text);
              }
              expect(reads, mode == 'automatic' ? ['Hello.', 'Hello.'] : <String>[], reason: text);
            }
          }
        }
      }
    }
  });

  test('code and escaped directions keep their words and delivery in replay and calls', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode, intensity: 60);
      for (final (source, expected) in [
        ('Set `moods[happy](value)` to true.', 'Set moods[happy](value) to true.'),
        ('Use `one. two[slow](x_y)` then [the guide](page "Hidden. Title.").', 'Use one. two[slow](x_y) then the guide.'),
        (r'Write \[[happy]] as text. Continue.', 'Write [[happy]] as text. Continue.'),
        (r'Use \[slow\] as a literal.', 'Use [slow] as a literal.'),
        (r'Show \[[pause 500]] here.', 'Show [[pause 500]] here.'),
        ('One unmatched`. Read [the guide](private "Hidden. Title.").', 'One unmatched. Read the guide.'),
      ]) {
        for (final lines in [await SpeechDirector(s).plan(source), await planCall(s, source), await planCall(s, source, incremental: true)]) {
          expect(lines.map((l) => l.text).join(' '), expected, reason: '$mode $source');
          expect(lines.map((l) => l.style), everyElement('neutral'), reason: '$mode $source');
        }
      }
    }
  });

  test('only a matching fence at a line boundary reactivates directions', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode, intensity: 60);
      for (final (open, inside, close) in [
        ('```', '', '````'),
        ('```', 'const fence = "```";\n', '```'),
        ('~~~~', '~~~\n~~~~ trailing text\n', '~~~~~'),
        ('```', 'Example. ```\n', '```'),
      ]) {
        final source = '$open\n$inside[happy] literal.\n$close\n[fast] Outside.';
        for (final lines in [await SpeechDirector(s).plan(source), await planCall(s, source), await planCall(s, source, incremental: true)]) {
          expect(lines.map((l) => l.text).join(' '), endsWith('[happy] literal. Outside.'), reason: '$mode $source');
          expect(lines.take(lines.length - 1).map((l) => l.style), everyElement('neutral'), reason: '$mode $source');
          expect(lines.last.text, 'Outside.', reason: '$mode $source');
          expect(lines.last.style, 'fast', reason: '$mode $source');
        }
      }
    }
  });
}
