// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/services/tts_playback/speech_direction.dart';

import 'speech_call.dart';

void main() {
  test('math in dialogue never starts an aside that swallows a long call', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [true, false]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final expr in ['(2+3)*4', '(a+b)*(x-y)', 'a[i]*3', 'x*(y+z)', '2*-3', '（１+２）*３', '5*.75', '2**(3+4)']) {
          final text = 'Calculate $expr. ${'"Keep going." ' * 150}Done.';
          final replay = await SpeechDirector(s).prepare(text);
          final live = await planCall(s, text, incremental: true);
          for (final spoken in [replay.plain, live.map((l) => l.text).join(' ')]) {
            expect(spoken.contains('Done.'), !quotes, reason: expr);
            expect('Keep going.'.allMatches(spoken), hasLength(150), reason: '$mode quotes=$quotes $expr');
          }
        }
      }
    }
  });

  test('math inside emphasis cannot expose hidden words or directions', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [false, true]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final expr in ['(2+3)*4', '(a+b)*(x-y)', 'a[i]*3', 'x*(y+z)', '2*-3', '（１+２）*３', '5*.75', '2**(3+4)']) {
          for (final stars in ['**', '*', '***']) {
            final text = '${stars}Calculate $expr. [whispers] Hidden.$stars "Hello."';
            for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
              expect(lines.map((l) => l.text), ['Hello.'], reason: text);
              expect(lines.single.style, 'neutral', reason: text);
            }
          }
        }
      }
    }
  });

  test('adjoining emphasis is hidden across changes in marker width', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final a in ['*', '**', '***']) {
        for (final b in ['*', '**', '***']) {
          final text = '${a}bold$a${b}italic$b "Hello."';
          for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
            expect(lines.single.style, 'neutral', reason: text);
            expect(lines.map((l) => l.text), ['Hello.'], reason: text);
          }
        }
      }
    }
  });

  test('a non-BMP symbol before quoted emphasis is a complete punctuation neighbor', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    await s.setTtsNarrateQuotedOnly(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final symbol in ['★', '😀']) {
        final text = '$symbol*"Hello"* "Bye."';
        for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
          expect(lines.single.style, 'neutral', reason: text);
          expect(lines.map((l) => l.text), ['Bye.'], reason: text);
        }
      }
    }
  });

  test('isolated punctuation after a reset cannot create another speech request', () async {
    final s = TtsSettings()..load();
    await s.setOpenaiTtsModel('gpt-4o-mini-tts');
    for (final engine in ['zonos3', 'openai']) {
      await s.setTtsEngine(engine);
      for (final mode in ['automatic', 'directed']) {
        await s.setExpression(mode: mode);
        for (final tail in ['—', '–', '-', '… —', '?!', '。', '‒', '»']) {
          for (final phrase in ['[slow] Wait. [neutral]', 'This sentence has many words.']) {
            final text = '$phrase $tail';
            final plan = await SpeechDirector(s).prepare(text);
            final live = SpeechDirector(s);
            final parts = live.passages(Stream.fromIterable(callChunks(text, incremental: true)));
            final streamed = await parts.asyncMap(live.preparePassage).expand((p) => engine == 'zonos3' ? p.nativeRequests : p.streamRequests).toList();
            for (final jobs in [engine == 'zonos3' ? plan.nativeRequests : plan.requests, streamed]) {
              expect(jobs, hasLength(1), reason: '$mode $engine $text');
              expect(jobs.single.text, contains(phrase.startsWith('[') ? 'Wait.' : 'many words.'));
            }
          }
        }
        final decimals = await SpeechDirector(s).prepare('[slow] Wait. [neutral] -0.5 and .75.');
        expect(decimals.plain, contains('-0.5 and .75.'));
      }
    }
  });

  test('an unfinished action never hides an unconfirmed tail at end of turn', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [true, false]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final stars in ['*', '**', '***']) {
          final before = '"Begin." ${stars}Note. ${'And then. "Go." ' * 300}';
          for (final ending in ['"Done."', 'Quiet.$stars "Done."']) {
            final text = before + ending;
            final replay = await SpeechDirector(s).prepare(text);
            final expected = ending.contains('*') ? 0 : 300;
            expect('Go.'.allMatches(replay.plain), hasLength(expected));
            for (final incremental in [false, true]) {
              final live = await planCall(s, text, incremental: incremental);
              final words = live.map((l) => l.text).join(' ');
              expect('Go.'.allMatches(words), hasLength(expected), reason: '$mode $stars $ending');
              expect(words, startsWith('Begin.'));
              expect(words, endsWith('Done.'));
            }
          }
        }
      }
    }
  });

  test('bracket controls can touch hidden prose and leave ordinary symbols audible', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final symbol in ['&', '%', '+', '∞']) {
        final text = '[slow]*She nods.* Today [neutral] $symbol [happy] tomorrow.';
        for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
          expect(lines.map((l) => l.text), ['Today', symbol, 'tomorrow.'], reason: text);
          expect(lines.map((l) => l.style), ['slow', 'neutral', 'happy'], reason: text);
        }
      }
    }
  });

  test('directions can touch hidden prose ending in a number or bracket', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [false, true]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final end in ['3', '(again)', 'rate', 'x', '３', '（again）']) {
          for (final stars in ['*', '**', '***']) {
            for (final cue in ['[slow]', '<<slow>>', '[[slow]]']) {
              final text = '${stars}She counts to $end$stars$cue "Hi."';
              for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
                expect(lines.map((l) => l.text), ['Hi.'], reason: text);
                expect(lines.single.style, 'slow', reason: text);
              }
            }
          }
        }
      }
    }
  });

  test('named operands inside hidden arithmetic cannot release a later direction', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [false, true]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final expr in ['rate*(days+1)', 'price*(1-tax)', '(price+fee)*quantity', 'days*(rate)', 'factor**(power+1)', 'array[i]*rate', 'rate*-days']) {
          for (final stars in ['*', '**', '***']) {
            final text = '${stars}Calculate $expr. [whispers] Hidden.$stars "Hello."';
            for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
              expect(lines.map((l) => l.text), ['Hello.'], reason: text);
              expect(lines.single.style, 'neutral', reason: text);
            }
          }
        }
      }
    }
  });

  test('an explicit shorthand can precede a countdown or parenthetical without a space', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final hide in [false, true]) {
        await s.setTtsIgnoreAsterisks(hide);
        for (final (action, style) in [('whispers', 'whisper'), ('shouts', 'loud'), ('laughs', 'neutral')]) {
          for (final words in ['3, 2, 1.', '(Ready?)', '-1.', '4…']) {
            final text = '"*$action*$words"';
            for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
              expect(lines.map((l) => l.text), [words], reason: text);
              expect(lines.single.style, style, reason: text);
            }
          }
        }
      }
    }
  });

  test('a control directly before a numbered aside cannot expose hidden words or classifier inputs', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [true, false]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final cue in ['[neutral]', '[[neutral]]', '<<neutral>>', '[slow]', '[laughs]', '']) {
          for (final start in ['2 guards', '(two) guards', '3.5 days', '１２ guards']) {
            for (final live in [false, true]) {
              final text = '$cue*$start. [whispers] Hidden.* "Hello."';
              final reads = <String>[];
              Future<String?> read(String words) async {
                reads.add(words);
                return null;
              }

              final lines = live ? await planCall(s, text, incremental: true, readEmotion: read) : await SpeechDirector(s, readEmotion: read).plan(text);
              expect(lines.map((l) => l.text), ['Hello.'], reason: text);
              expect(lines.single.style, cue == '[slow]' ? 'slow' : 'neutral', reason: text);
              final infer = mode == 'automatic' && (cue == '[laughs]' || cue.isEmpty);
              expect(reads, infer ? ['Hello.'] : <String>[], reason: text);
            }
          }
        }
      }
    }
  });

  test('hidden arithmetic and a following quote inside scoped directions', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final mark in ['*', '**', '***']) {
        for (final term in ['2 guards', 'rate*(days+1)', '(2+3)*4', '(height+1)*weight']) {
          for (final wrapper in ['<<slow: WORDS>>', '^^WORDS^^', 'WORDS']) {
            final text = wrapper.replaceFirst('WORDS', '[neutral]$mark$term. [whispers] Hidden.$mark Hello.');
            for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
              expect(lines.map((l) => l.text), ['Hello.'], reason: text);
              expect(lines.single.style, 'neutral', reason: text);
            }
          }
        }
      }
    }
  });

  test('stars inside a hidden word do not match a later word across dialogue', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [false, true]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final mark in ['*', '**', '***']) {
          for (final stars in ['**', '***', '****', '*****', '******']) {
            final first = '${mark}She muttered f${stars}ing loudly.$mark "Don\'t move!"';
            final second = '"What a b${stars}s idea."';
            final passages = await SpeechDirector(s).passages(Stream.fromIterable([first, second])).toList();
            expect(passages.first.text, first, reason: first);
            for (final next in ['', ' $second']) {
              final text = first + next;
              for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
                expect(lines.map((l) => l.text).join(' '), next.isEmpty ? "Don't move!" : "Don't move! What a bs idea.", reason: text);
                expect(lines.every((l) => l.style == 'neutral'), isTrue, reason: text);
              }
            }
          }
        }
      }
    }
  });

  test('one-word emphasis can touch a function argument or a new control', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final (aside, words, style) in [
        ('The function *f*(x) is continuous.', 'The function (x) is continuous. Hello.', 'neutral'),
        ('*I*(quietly)', '(quietly) Hello.', 'neutral'),
        ('*She nods*(quietly)', '(quietly) Hello.', 'neutral'),
        ('*I*[slow]', 'Hello.', 'slow'),
        ('[slow]*3 seconds later.*', 'Hello.', 'slow'),
      ]) {
        final text = '$aside "Hello."';
        final parts = await SpeechDirector(s).passages(Stream.fromIterable([text, 'Next.'])).toList();
        expect(parts.first.text, text, reason: text);
        for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
          expect(lines.map((l) => l.text).join(' '), words, reason: text);
          expect(lines.last.style, style, reason: text);
        }
      }
    }
  });

  test('a censored word cannot uncover an instruction across short or long hidden narration', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [false, true]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final count in [0, 180]) {
          for (final word in ['f***ing', 'a***b', '2*-x', '(a+b)*-c']) {
            final text = '*She muttered $word quietly. ${'Stay very still. ' * count} [whispers] Stay down.* "Hello."';
            for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
              expect(lines.map((l) => l.text), ['Hello.'], reason: '$word $count');
              expect(lines.single.style, 'neutral', reason: word);
            }
          }
        }
      }
    }
  });

  test('a call resumes before the turn ends after a very long unmatched opening', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [true, false]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final mark in ['*', '**', '***']) {
          final source = ['${mark}Unfinished.', for (int i = 0; i < 700; i++) '"Keep speaking."', '"Done."'];
          final d = SpeechDirector(s);
          final parts = await d.passages(Stream.fromIterable(source)).toList();
          expect(parts.first.text, isNot(contains('Done.')), reason: '$mode $mark');
          expect(parts.first.text.length, lessThan(8300));
          final words = <String>[];
          for (final part in parts) {
            words.add((await d.preparePassage(part)).plain);
          }
          expect('Keep speaking.'.allMatches(words.join(' ')), hasLength(700));
          expect(words.last, 'Done.');
        }
      }
    }
  });

  test('an operand followed by quoted words inside a hidden calculation cannot end the aside', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final only in [true, false]) {
        await s.setTtsNarrateQuotedOnly(only);
        for (final (mark, expr) in [
          ('**', '2**(3+4)'),
          ('*', 'x*(y+z)'),
          ('*', '(2+3)*(rate)'),
          ('**', 'factor**(power+1)'),
          ('*', '2*(x)'),
          ('*', 'a[i]*(x-1)'),
          ('**', '３**(２+４)'),
          ('*', '2*(rate)'),
          ('*', 'qty*(cost)'),
        ]) {
          final text = '${mark}She labels $expr "[whispers] Large."$mark "Hello."';
          final reads = <String>[];
          Future<String?> read(String words) async {
            reads.add(words);
            return null;
          }

          for (final lines in [await SpeechDirector(s, readEmotion: read).plan(text), await planCall(s, text, incremental: true, readEmotion: read)]) {
            expect(lines.map((l) => l.text), ['Hello.'], reason: text);
            expect(lines.single.style, 'neutral', reason: text);
          }
          if (mode == 'automatic') expect(reads, ['Hello.', 'Hello.']);
        }
      }
    }
  });

  test('a double bracket cue preserves an adjacent parenthetical word or sentence', () async {
    final s = TtsSettings()..load();
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['zonos3', 'piper']) {
        await s.setTtsEngine(engine);
        for (final action in ['quietly', 'softly', 'she said', 'a moment']) {
          final text = '[[pause 500]]($action) Hello.';
          for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
            expect(lines.last.text, '($action) Hello.', reason: text);
            expect(lines.first.pauseMs, engine == 'zonos3' ? 500 : 0);
          }
        }
        for (final text in ['[[whispers]](quietly) Hello.', '[[whispers]](she said) Hello.']) {
          final expected = text.substring(text.indexOf('('));
          for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
            expect(lines.single.text, expected);
            expect(lines.single.style, engine == 'zonos3' ? 'whisper' : 'neutral');
          }
        }
        final url = await SpeechDirector(s).prepare('[[pause 500]](https://example.org) Read here.');
        expect(url.plain, 'Read here.');
        expect(url.lines.first.pauseMs, engine == 'zonos3' ? 500 : 0);
        final link = await SpeechDirector(s).prepare('Read [whispers](https://example.org) here.');
        expect(link.plain, 'Read whispers here.');
        expect(link.lines.single.style, 'neutral');
      }
    }
  });

  test('a closing action can end in a number or bracket before a parenthetical', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final ending in ['three', '3', '(again)']) {
        for (final mark in ['*', '**', '***']) {
          final text = '${mark}She counts $ending$mark(quietly) "Hello."';
          for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
            expect(lines.map((l) => l.text).join(' '), '(quietly) Hello.', reason: text);
            expect(lines.last.style, 'neutral', reason: text);
          }
        }
      }
    }
  });

  test('invalid inner targets preserve the outer label and never expose the title', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final only in [false, true]) {
        await s.setTtsNarrateQuotedOnly(only);
        for (final label in ['See [a](b c) end.', 'See [a](b c) and [d](e f) end.', 'See [a](b c) "here." end.']) {
          final source = '[$label](page "Secret.") "Go."';
          final expected = await SpeechDirector(s).prepare('$label "Go."');
          final reads = <String>[];
          Future<String?> read(String text) async {
            reads.add(text);
            return null;
          }

          for (final lines in [await SpeechDirector(s, readEmotion: read).plan(source), await planCall(s, source, incremental: true, readEmotion: read)]) {
            expect(lines.map((l) => l.text).join(' '), expected.plain, reason: source);
            expect(lines.last.style, 'neutral', reason: source);
          }
          expect(reads.join(' '), isNot(contains('Secret.')));
        }
      }
    }
  });
}
