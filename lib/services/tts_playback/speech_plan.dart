// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../storage/settings/tts_settings.dart';
import 'tts_text.dart';

// ZONOS3 validates the UTF-8 input size at the native boundary.
const zonosTextByteLimit = 8192;

// The planner and provider splitter must recognize the same punctuation.
const speechStops = '.。…';
const speechTerminals = '$speechStops!?！？';
const speechMarks = '$speechTerminals,;:，、；：';
// Isolated punctuation (including an em dash or a closing quote) is
// never a separate utterance. Keep symbols, amounts and decimal prefixes.
// Emoji cleanup may leave variation selectors or joiners behind.
// Combining marks have no speech by themselves. Keep them with words.
final _nonMark = RegExp(r'[^\p{P}\p{M}\p{Cf}\p{Cc}\s]|[&@#%]', unicode: true);
bool isSpeechPunctuation(String text) => !_nonMark.hasMatch(text);

/// A delivery is scoped to spoken words. Sounds and rests are separate events.
class SpeechLine {
  const SpeechLine(this.text, this.style, this.intensity, {this.pauseMs = 0, this.sound});
  final String text;
  final String style;
  final int intensity;
  final int pauseMs;
  final String? sound;

  /// Rejoined dialogue can exceed the native byte limit even when each
  /// sentence fits. Prefer spaces and never split a Unicode scalar.
  Iterable<SpeechLine> get nativeChunks sync* {
    if (text.length <= zonosTextByteLimit ~/ 3) {
      yield this;
      return;
    }
    var start = 0;
    while (start < text.length) {
      var bytes = 0;
      var end = start;
      var space = -1;
      final runes = RuneIterator.at(text, start);
      while (runes.moveNext()) {
        final rune = runes.current;
        bytes += switch (rune) {
          <= 0x7f => 1,
          <= 0x7ff => 2,
          <= 0xffff => 3,
          _ => 4,
        };
        if (bytes > zonosTextByteLimit) break;
        if (rune == 32) space = end;
        end += rune > 0xffff ? 2 : 1;
      }
      if (end < text.length && text[end] != ' ' && space > start) end = space;
      yield SpeechLine(text.substring(start, end), style, intensity);
      start = end;
      if (start < text.length && text[start] == ' ') start++;
    }
  }

  ({String id, double dose})? get nativeControl {
    if (intensity == 0) return null;
    final pair = switch (style) {
      'whisper' => ('delivery.whisper', 3.0),
      'loud' => ('delivery.loud', 1.6),
      'slow' => ('delivery.tempo', -1.8),
      'fast' => ('delivery.tempo', 1.8),
      'emphasis' => ('emphasis_nv_nodur.emphasis', 4.0),
      'calm' => ('emotions.serene', 2.5),
      'happy' || 'sad' || 'angry' || 'scared' || 'confused' || 'surprised' => ('emotions.$style', 3.0),
      _ => null,
    };
    return pair == null ? null : (id: pair.$1, dose: pair.$2 * intensity / 100);
  }

  String? get instruction {
    if (style == 'neutral' || intensity == 0 || text.isEmpty) return null;
    final strength = intensity < 40
        ? 'subtle'
        : intensity < 80
        ? 'moderate'
        : 'strong';
    final tone = switch (style) {
      'whisper' => 'whispered',
      'loud' => 'loud',
      'emphasis' => 'emphatic',
      _ => style,
    };
    return 'Use a $tone delivery with $strength intensity. Keep the same voice.';
  }
}

class SpeechPlan {
  const SpeechPlan(this.lines, this.engine, {required this.openAi, this.expressive = true});
  final bool expressive;
  final bool openAi;
  final List<SpeechLine> lines;
  final String engine;
  String get plain => lines.where((l) => l.text.isNotEmpty).map((l) => l.text).join(' ');
  String get spoken {
    if (engine != 'eleven_v3') return plain;
    final result = <String>[];
    var previous = 'neutral';
    for (final line in lines) {
      if (line.intensity == 0) {
        if (line.text.isNotEmpty) result.add(line.text);
        continue;
      }
      if (line.sound != null) {
        result.add('[${line.sound}]');
        continue;
      }
      if (line.pauseMs > 0) {
        result.add(line.pauseMs >= 750 ? '[long pause]' : '[short pause]');
        continue;
      }
      if (line.style != previous) {
        final cue = switch (line.style) {
          'whisper' => 'whispers',
          'loud' => 'shouts',
          'fast' => 'speaks quickly',
          'slow' => 'speaks slowly',
          'emphasis' => 'emphatically',
          _ => line.style,
        };
        final modifier = line.style == 'neutral'
            ? ''
            : line.intensity < 40
            ? 'slightly '
            : line.intensity >= 80
            ? 'strongly '
            : '';
        result.add('[$modifier$cue]');
        previous = line.style;
      }
      result.add(line.text);
    }
    return result.join(' ');
  }

  // A byte-limit split can leave just the final punctuation. Preserve
  // deliberate pauses and the original request handling in Off.
  Iterable<SpeechLine> get nativeRequests =>
      lines.expand((line) => line.nativeChunks).where((line) => !expressive || line.pauseMs > 0 || !isSpeechPunctuation(line.text));

  bool get instructed => engine == 'gpt-4o-mini-tts' && lines.any((l) => l.instruction != null);
  List<SpeechLine> get requests => _requests(streaming: false);
  List<SpeechLine> get streamRequests => _requests(streaming: true);

  List<SpeechLine> _requests({required bool streaming}) {
    if (instructed) return [for (final line in lines) ..._speechChunks(line)];
    // The call splitter already supplied a passage. Keep it together unless
    // the provider limit requires more than one request, even in neutral.
    final parts = streaming ? [spoken] : splitTtsSentences(spoken);
    // The legacy sentence splitter can separate a spaced punctuation
    // suffix again. Keep the suffix with speech before provider chunking.
    final neutral = <SpeechLine>[];
    for (final text in parts) {
      if (expressive && isSpeechPunctuation(text)) {
        if (neutral.isNotEmpty) {
          final last = neutral.removeLast();
          neutral.add(SpeechLine('${last.text} $text', 'neutral', 0));
        }
      } else {
        neutral.add(SpeechLine(text, 'neutral', 0));
      }
    }
    return openAi ? neutral.expand(_speechChunks).toList() : neutral;
  }

  // The existing Speech API accepts at most 4096 input characters. Keep the
  // delivery with each chunk, including an unbroken sequence of Unicode text.
  Iterable<SpeechLine> _speechChunks(SpeechLine line) sync* {
    const limit = 4096;
    final text = line.text;
    var start = 0;
    while (start < text.length) {
      var end = text.length;
      if (end - start > limit) {
        end = start + limit;
        final space = text.lastIndexOf(' ', end);
        if (space > start + limit ~/ 2) {
          end = space;
        } else if (text.codeUnitAt(end) & 0xfc00 == 0xdc00) {
          end--;
        }
      }
      final chunk = text.substring(start, end);
      if (!expressive || !isSpeechPunctuation(chunk)) yield SpeechLine(chunk, line.style, line.intensity);
      start = end;
      if (start < text.length && text[start] == ' ') start++;
    }
  }

  int get cacheKey => Object.hash(engine, spoken, Object.hashAll(lines.map((l) => (l.text, l.instruction))));
  int replayKey(TtsSettings settings) => Object.hash(cacheKey, settings.openaiTtsModel, settings.elevenlabsModel);
}
