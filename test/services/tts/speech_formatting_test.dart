// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/services/tts_playback/speech_direction.dart';

import 'speech_call.dart';

void main() {
  test('attribution sees the same sentence ending as the listener after formatting', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setExpression(mode: 'automatic');
    await s.setTtsNarrateQuotedOnly(true);
    await s.setTtsIgnoreAsterisks(false);
    for (final mark in ['*', '**', '_', '~', '`', '']) {
      final text = '"I ${mark}know.$mark" She smiled. "Welcome back!"';
      for (final live in [false, true]) {
        final heard = <String>[];
        Future<String?> read(String words) async {
          heard.add(words);
          return null;
        }

        final lines = live ? await planCall(s, text, incremental: true, readEmotion: read) : await SpeechDirector(s, readEmotion: read).plan(text);
        expect(heard, ['I know.'], reason: '$text live=$live');
        expect(lines.map((l) => l.style), ['neutral', 'happy']);
        expect(lines.map((l) => l.text), ['I know.', 'Welcome back!']);
      }
    }
  });

  test('a formatted sentence followed by an action keeps the next question together', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(false);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final mark in ['*', '**', '_', '~', '`', '']) {
        for (final (cue, style) in [('*laughs*', 'neutral'), ('*whispers*', 'whisper'), ('[slow]', 'slow')]) {
          final text = '${mark}She leaned in.$mark $cue ?! Really?';
          for (final live in [false, true]) {
            final heard = <String>[];
            Future<String?> read(String words) async {
              heard.add(words);
              return null;
            }

            final lines = live ? await planCall(s, text, incremental: true, readEmotion: read) : await SpeechDirector(s, readEmotion: read).plan(text);
            final why = '$mode $text live=$live';
            expect(lines.map((l) => l.text).join(' '), 'She leaned in. ?! Really?', reason: why);
            expect(lines.last.style, style, reason: why);
            if (mode == 'automatic') expect(heard, ['She leaned in.', if (style == 'neutral') '?! Really?'], reason: why);
          }
        }
      }
    }
  });

  test('nonverbal controls between quotes preserve the natural sentence break', () async {
    final s = TtsSettings()..load();
    await s.setElevenlabsModel('eleven_v3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final engine in ['piper', 'zonos3', 'elevenlabs']) {
        await s.setTtsEngine(engine);
        for (final (cue, style) in [('[[pause 500]]', 'neutral'), ('[laughs]', 'neutral'), ('[slow]', 'slow'), ('*whispers*', 'whisper')]) {
          final text = '"Hello" $cue "Next."';
          for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
            expect(lines.where((l) => l.text.isNotEmpty).map((l) => l.text).join(' '), 'Hello. Next.', reason: '$mode $engine $text');
            expect(lines.last.style, engine == 'piper' ? 'neutral' : style);
          }
        }
      }
    }
  });

  test('punctuation before an explicit cue goes with its question after formatted narration', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final hide in [false, true]) {
        await s.setTtsIgnoreAsterisks(hide);
        for (final mark in ['*', '**', '_', '~', '`', '']) {
          final hidden = hide && mark.contains('*');
          for (final cue in ['[slow]', '*whispers*', '*laughs*']) {
            final text = '${mark}She leaned in.$mark ?! $cue Really?';
            for (final live in [false, true]) {
              final heard = <String>[];
              Future<String?> read(String words) async {
                heard.add(words);
                return null;
              }

              final lines = live ? await planCall(s, text, incremental: true, readEmotion: read) : await SpeechDirector(s, readEmotion: read).plan(text);
              final why = '$mode $text hide=$hide live=$live';
              expect(lines.map((l) => l.text).join(' '), hidden ? '?! Really?' : 'She leaned in. ?! Really?', reason: why);
              expect(lines.last.style, {'[slow]': 'slow', '*whispers*': 'whisper', '*laughs*': 'neutral'}[cue], reason: why);
              if (mode == 'automatic') expect(heard, [if (!hidden) 'She leaned in.', if (cue == '*laughs*') '?! Really?'], reason: why);
            }
          }
        }
      }
    }
  });

  test('formatted asides spanning sentences cannot leak a cue or hide the dialogue in a call', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final quotes in [true, false]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final mark in ['**', '***', '*']) {
          for (final padding in ['', 'She paused. ' * 212]) {
            for (final (lead, tail) in [('[whispers] ', ''), ('', ' ${mark}She listened.$mark')]) {
              final text = '$mark${lead}She waited. ${padding}She listened.$mark "Hello."$tail';
              final reason = '$mode quotes=$quotes $mark length=${text.length}';
              for (final live in [false, true]) {
                final read = <String>[];
                Future<String?> record(String words) async {
                  read.add(words);
                  return null;
                }

                final lines = live ? await planCall(s, text, incremental: true, readEmotion: record) : await SpeechDirector(s, readEmotion: record).plan(text);
                expect(read, mode == 'automatic' ? ['Hello.'] : <String>[], reason: reason);
                expect(lines.map((l) => l.text), ['Hello.'], reason: reason);
                expect(lines.single.style, 'neutral', reason: reason);
              }
            }
          }
        }
      }
    }
  });

  test('a pair of bold sections leaves the words of an intervening quote audible', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final hide in [true, false]) {
        await s.setTtsIgnoreAsterisks(hide);
        for (final quotes in [true, false]) {
          await s.setTtsNarrateQuotedOnly(quotes);
          for (final mark in ['**', '***', '*']) {
            for (final (text, dialogue, full) in [
              ('${mark}She waited. She listened.$mark "Hello." ${mark}She smiled.$mark', 'Hello.', 'She waited. She listened. Hello. She smiled.'),
              ('${mark}She leaned in. He paused.$mark "Hi."', 'Hi.', 'She leaned in. He paused. Hi.'),
            ]) {
              final why = '$mode $text hide=$hide quotes=$quotes';
              final replay = await SpeechDirector(s).plan(text);
              final call = await planCall(s, text, incremental: true);
              final words = quotes || hide ? dialogue : full;
              expect(replay.map((l) => l.text).join(' '), words, reason: why);
              expect(call.map((l) => l.text).join(' '), words, reason: why);
              expect(call.map((l) => l.style), replay.map((l) => l.style), reason: why);
            }
          }
        }
      }
    }
  });

  test('ignored multi-sentence formatting never reaches speech or classification by itself', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    await s.setTtsNarrateQuotedOnly(false);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final mark in ['**', '***', '*']) {
        final aside = '${mark}Wait. Really?$mark';
        for (final text in [aside, '"$aside"']) {
          final heard = <String>[];
          Future<String?> read(String words) async {
            heard.add(words);
            return null;
          }

          final replay = await SpeechDirector(s, readEmotion: read).plan(text);
          final call = await planCall(s, text, incremental: true, readEmotion: read);
          expect(replay, isEmpty, reason: '$mode $text');
          expect(call, isEmpty, reason: '$mode $text');
          expect(heard, isEmpty, reason: '$mode $text');
        }
      }
    }
  });

  test('nested formatting hides inner directions and dialogue in replay and calls', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final quotes in [true, false]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final (outer, inner) in [('**', '*'), ('*', '**'), ('***', '*'), ('**', '**')]) {
          for (final padding in ['', 'She rested. ' * 215]) {
            for (final hidden in ['[whispers] Wait.', '"Wait."', '[sad] Quiet.', '[[pause 500]]']) {
              final text = '${outer}She paused. $inner$padding$hidden$inner Then left.$outer "Hello."';
              for (final live in [false, true]) {
                final why = '$mode quotes=$quotes $outer/$inner $hidden length=${text.length} live=$live';
                final reads = <String>[];
                Future<String?> read(String words) async {
                  reads.add(words);
                  return null;
                }

                final lines = live ? await planCall(s, text, incremental: true, readEmotion: read) : await SpeechDirector(s, readEmotion: read).plan(text);
                expect(lines.map((l) => l.text), ['Hello.'], reason: why);
                expect(lines.single.style, 'neutral', reason: why);
                expect(reads, mode == 'automatic' ? ['Hello.'] : <String>[], reason: why);
              }
            }
          }
        }
      }
    }
  });

  test('sentence splitting never sends a separate punctuation request after a skipped event', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('openai');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final model in ['tts-1', 'gpt-4o-mini-tts']) {
        await s.setOpenaiTtsModel(model);
        for (final cue in ['', '[slow] ']) {
          for (final tail in ['! ? …', '?! ...', '？ ！ 。']) {
            final text = '${cue}This sentence has many words. [laughs] $tail';
            final plan = await SpeechDirector(s).prepare(text);
            for (final jobs in [plan.requests, plan.streamRequests]) {
              expect(jobs, hasLength(1), reason: '$mode $model $text');
              expect(jobs.single.text, plan.plain);
              expect(jobs.single.instruction != null, model == 'gpt-4o-mini-tts' && cue.isNotEmpty);
            }
          }
        }
      }
    }
  });

  test('neutral replay preserves original splitting in Off and avoids trailing mark-only chunks when active', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('openai');
    const text = 'This sentence has many words.! ? …';
    final off = await SpeechDirector(s).prepare(text);
    expect(off.requests.map((l) => l.text), ['This sentence has many words.!', '? …']);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      final active = await SpeechDirector(s).prepare(text);
      expect(active.requests.single.text, text);
      final words = 'a' * 4096;
      final long = await SpeechDirector(s).prepare('$words [laughs] ...');
      expect(long.requests.single.text, words);
      expect(long.streamRequests.single.text, words);
    }
  });

  test('literal star runs do not buffer later quotes or hide words after a bounded cut', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final hide in [true, false]) {
        await s.setTtsIgnoreAsterisks(hide);
        for (final quoted in [true, false]) {
          await s.setTtsNarrateQuotedOnly(quoted);
          for (final opening in [
            '"What the ****!"',
            '"Compute 2 ** 3 = 8."',
            '"A note**."',
            '2 ** 3 = 8.',
            '2 * 3 = 6.',
            '2**3 = 8.',
            '***\n',
            '* * *\n',
            '"Wait. 2 * 4 is eight."',
          ]) {
            final why = '$mode $opening hide=$hide quoted=$quoted';
            final d = SpeechDirector(s);
            final parts = await d.passages(Stream.fromIterable([opening, '"Keep going."'])).toList();
            expect(parts.first.text, opening.trim(), reason: why);
            final text = '$opening ${'"Keep going." ' * 150}';
            final call = await planCall(s, text, incremental: true);
            final replay = await SpeechDirector(s).prepare(text);
            final joined = call.map((l) => l.text).join(' ');
            expect('Keep going.'.allMatches(joined), hasLength(150), reason: why);
            expect(joined, replay.plain, reason: why);
          }
        }
      }
    }
  });

  test('nested italic words in bold narration keep the next quotes and shorthand intact', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final hide in [true, false]) {
        await s.setTtsIgnoreAsterisks(hide);
        for (final quotes in [true, false]) {
          await s.setTtsNarrateQuotedOnly(quotes);
          for (final count in [0, 150]) {
            final text = '**She said *really*?** ${'"Keep going." ' * count}"Hello." *whispers* "Secret."';
            final why = '$mode hide=$hide quotes=$quotes count=$count';
            for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
              final words = lines.map((l) => l.text).join(' ');
              expect(words, '${hide || quotes ? '' : 'She said really? '}${'Keep going. ' * count}Hello. Secret.', reason: why);
              expect(lines.last.text, 'Secret.', reason: why);
              expect(lines.last.style, 'whisper', reason: why);
            }
          }
        }
      }
    }
  });

  test('bold and italic spans can share an opening or closing run before dialogue', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final hide in [true, false]) {
        await s.setTtsIgnoreAsterisks(hide);
        for (final quotes in [true, false]) {
          await s.setTtsNarrateQuotedOnly(quotes);
          for (final aside in [
            '***Wait.** More.*',
            '***Wait.* More.**',
            '**She leaned in, *very* slowly.**',
            '**She leaned in *slowly.***',
            '*She leaned in **slowly.***',
          ]) {
            final text = '$aside "Hello." *He nodded.*';
            final why = '$mode hide=$hide quotes=$quotes $text';
            final chunks = await SpeechDirector(s).passages(Stream.fromIterable([text, 'Next.'])).toList();
            expect(chunks.first.text, text, reason: why);
            final expected = quotes || hide ? 'Hello.' : '${aside.replaceAll('*', '')} Hello. He nodded.';
            for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
              expect(lines.map((l) => l.text).join(' '), expected, reason: why);
              expect(lines.last.style, 'neutral', reason: why);
            }
          }
        }
      }
    }
  });

  test('a long call cannot split opening stars from a hidden cue', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final hide in [true, false]) {
      await s.setTtsIgnoreAsterisks(hide);
      for (final mode in ['automatic', 'directed']) {
        await s.setExpression(mode: mode);
        for (final quotes in [true, false]) {
          await s.setTtsNarrateQuotedOnly(quotes);
          final lead = 'word ' * 400;
          final hidden = '${'hidden ' * 20}secret. Next';
          for (final mark in ['*', '**', '***']) {
            for (final span in ['^^$hidden^^', '<<slow: $hidden>>', '^^<<slow: $hidden>>^^']) {
              final text = '"$lead$mark$span$mark End."';
              final why = '$mode only quotes=$quotes $mark $span';
              final replay = await SpeechDirector(s).prepare(text);
              final call = await planCall(s, text, incremental: true);
              expect(replay.plain, hide ? '${lead}End.' : '$lead$hidden End.', reason: why);
              expect(call.map((l) => l.text).join(' '), replay.plain, reason: why);
              expect(call.every((l) => l.style == 'neutral'), hide);
              expect(call.last.style, 'neutral');
              if (!hide) expect(call.firstWhere((l) => l.text.contains('secret')).style, replay.lines.firstWhere((l) => l.text.contains('secret')).style);
            }
          }
        }
      }
    }
  });

  test('native request boundaries omit punctuation-only tails and retain real pauses', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    final original = await SpeechDirector(s).prepare('${'a' * 8192} ...');
    expect(original.nativeRequests.last.text, '...');
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final words in ['a' * 8192, '界' * 2730 + 'Hi']) {
        for (final prefix in ['', '[slow] ']) {
          final plan = await SpeechDirector(s).prepare('$prefix$words [laughs] ... [[pause 500]]');
          final chunks = plan.nativeRequests.toList();
          expect(chunks, hasLength(2), reason: '$mode $prefix');
          expect(chunks.first.text, words);
          expect(chunks.first.style, prefix.isEmpty ? 'neutral' : 'slow');
          expect(chunks.last.pauseMs, 500);
        }
      }
    }
  });

  test('stars inside words and expressions do not hide later dialogue or delay calls', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final quotes in [true, false]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final fragment in ['f*ck', 'f**k', '2*x', 'a**b', '界*色', 'é*toile', '𐐀*x']) {
          final first = '"Read $fragment!"';
          final text = '$first ${'"Keep going." ' * 150}';
          final parts = await SpeechDirector(s).passages(Stream.fromIterable([first, '"Keep going."'])).toList();
          expect(parts.first.text, first, reason: text);
          final live = await planCall(s, text, incremental: true);
          expect('Keep going.'.allMatches(live.map((l) => l.text).join(' ')), hasLength(150), reason: first);
          final hidden = '**Read $fragment!** "Hello."';
          expect((await SpeechDirector(s).prepare(hidden)).plain, 'Hello.', reason: hidden);
          expect((await planCall(s, hidden, incremental: true)).single.text, 'Hello.', reason: hidden);
        }
      }
    }
  });

  test('balanced call fragments isolate nested and literal stars on either side of a cut', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    await s.setTtsIgnoreAsterisks(true);
    for (final mode in ['automatic', 'directed']) {
      await s.setExpression(mode: mode);
      for (final quotes in [false, true]) {
        await s.setTtsNarrateQuotedOnly(quotes);
        for (final text in [
          '**She paused. ${'She waited. ' * 160}**really** [whispers] ${'a' * 110}. Then left.** "Hello."',
          '*She paused. ${'She waited. ' * 159}Compute 2 * ${'x' * 130}.* "Hello."',
        ]) {
          final replay = await SpeechDirector(s).prepare(text);
          final live = await planCall(s, text, incremental: true);
          expect(replay.plain, 'Hello.');
          expect(live.map((l) => l.text), ['Hello.'], reason: '$mode quotes=$quotes');
          expect(live.single.style, 'neutral');
        }
      }
    }
  });

  test('a literal star in the previous quote leaves the next shorthand active', () async {
    final s = TtsSettings()..load();
    await s.setTtsEngine('zonos3');
    for (final mode in ['directed', 'automatic']) {
      await s.setExpression(mode: mode);
      for (final hide in [false, true]) {
        await s.setTtsIgnoreAsterisks(hide);
        for (final quotes in [false, true]) {
          await s.setTtsNarrateQuotedOnly(quotes);
          for (final first in ['What the f*ck!', 'What the f**k!', 'Solve 2*x = 6.', 'x**2 = 4.', 'a***b.']) {
            final text = '"$first" *whispers* "Run!"';
            for (final lines in [await SpeechDirector(s).plan(text), await planCall(s, text, incremental: true)]) {
              expect(lines.map((l) => l.text), [first.replaceAll('*', ''), 'Run!'], reason: text);
              expect(lines.map((l) => l.style), ['neutral', 'whisper'], reason: text);
            }
          }
        }
      }
    }
  });
}
