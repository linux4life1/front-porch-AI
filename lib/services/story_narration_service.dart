// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'dart:io';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/tts_service.dart';

import 'storage/settings/tts_settings.dart' show SpeechMode;
import 'story/story_audio.dart';

class StoryVoiceSegment {
  final String text;
  final String? voiceKey;
  final String? characterName;
  final int offset;
  final bool dialogue;
  final String? style;

  String spokenText({required bool quotedOnly, required SpeechMode mode}) {
    final directed = style != null && StoryDialogue.styles.contains(style) && mode != SpeechMode.off ? '[$style] $text' : text;
    return dialogue && quotedOnly ? '"$directed"' : directed;
  }

  const StoryVoiceSegment({required this.text, this.voiceKey, this.characterName, this.offset = 0, this.dialogue = false, this.style});
}

class StoryNarrationService {
  const StoryNarrationService._();

  static StoryCastMember? _speaker(String label, List<StoryCastMember> cast) {
    final key = label.trim().toLowerCase();
    if (key.isEmpty || key == 'narrator') return null;
    final matches = cast.where((c) {
      final name = c.name.trim().toLowerCase();
      return name == key || name.split(RegExp(r'\s+')).first == key;
    }).toList();
    return matches.length == 1 ? matches.single : null;
  }

  static StoryVoiceSegment _line(String text, int start, [StoryCastMember? who, bool dialogue = false, String? style]) {
    final voice = who?.voiceModel?.trim();
    return StoryVoiceSegment(
      text: text.trim(),
      offset: start + text.length - text.trimLeft().length,
      dialogue: dialogue,
      style: style,
      voiceKey: voice == null || voice.isEmpty ? null : voice,
      characterName: who?.name,
    );
  }

  static List<StoryVoiceSegment> parseVoiceSegments(
    String text,
    List<StoryCastMember> cast, {
    Map<int, StoryDialogue> directions = const {},
    bool splitQuotes = false,
  }) {
    final script = parseScriptSegments(text, cast, directions: directions);
    if (script != null) return script;
    final names = cast.expand((c) => [c.name.trim(), c.name.trim().split(RegExp(r'\s+')).first]).where((name) => name.isNotEmpty).toSet().toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    if (names.isEmpty && !splitQuotes) return [_line(text, 0)];
    final name = '(${names.map(RegExp.escape).join('|')})';
    const verb =
        r'(?:said|says|asked|asks|answered|replied|replies|whispered|whispers|shouted|cried|murmured|muttered|called|yelled|added|sighed|laughed|warned|insisted|continued|exclaimed)';
    final tag = '(?:$name\\s+$verb|$verb\\s+$name)';
    final before = RegExp('(?:^|[^\\p{L}\\p{N}_])$tag[,.:!]?\\s*\$', caseSensitive: false, unicode: true);
    final after = RegExp('^\\s*[,—-]?\\s*$tag(?![\\p{L}\\p{N}_])', caseSensitive: false, unicode: true);
    final segments = <StoryVoiceSegment>[];
    int last = 0;
    for (final quote in StoryDialogue.quotes.allMatches(text)) {
      final intro = text.substring(last, quote.start);
      if (intro.trim().isNotEmpty) segments.add(_line(intro, last));
      final next = text.substring(quote.end, (quote.end + 160).clamp(0, text.length));
      final match = names.isEmpty ? null : after.firstMatch(next) ?? before.firstMatch(intro);
      final cue = directions[quote.start];
      final exact = cue == null ? null : cast.where((c) => c.name == cue.speaker && c.name.isNotEmpty);
      final who = exact != null
          ? (exact.length == 1 ? exact.single : null)
          : match == null
          ? null
          : _speaker(match[1] ?? match[2]!, cast);
      segments.add(_line(quote[1]!, quote.start + 1, who, true, cue?.style));
      last = quote.end;
    }
    if (text.substring(last).trim().isNotEmpty) segments.add(_line(text.substring(last), last));
    return segments;
  }

  static List<StoryVoiceSegment>? parseScriptSegments(String text, List<StoryCastMember> cast, {Map<int, StoryDialogue> directions = const {}}) {
    final lines = RegExp(r'[^\r\n]+').allMatches(text).where((l) => l[0]!.trim().isNotEmpty).toList();
    if (lines.isEmpty) return null;
    final labels = lines.map((l) => StoryDialogue.scriptLines.firstMatch(l[0]!.trim())).toList();
    if (labels.whereType<RegExpMatch>().length * 10 < lines.length * 6) return null;
    if (lines.length == 1 && _speaker(labels.first![1]!, cast) == null && labels.first![1] != 'NARRATOR') return null;
    final result = <StoryVoiceSegment>[];
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i], label = labels[i];
      if (label == null) {
        result.add(_line(line[0]!, line.start));
      } else if (label[2]!.isNotEmpty) {
        final start = line.start + line[0]!.indexOf(':') + 1;
        result.add(_line(text.substring(start, line.end), start, _speaker(label[1]!, cast), label[1] != 'NARRATOR', directions[line.start]?.style));
      }
    }
    return result.isEmpty ? null : result;
  }

  static Map<int, StoryDialogue> directionsFor(StoryProject p, int act, int scene, {bool scroll = false}) {
    final result = <int, StoryDialogue>{};
    var base = 0;
    for (var i = 0; i < (p.beats['$act-$scene']?.length ?? 0); i++) {
      final beat = p.prose['$act-$scene-$i'];
      if (beat == null) continue;
      final text = beat.final_ ?? (scroll ? '' : beat.draft ?? '');
      if (text.isEmpty) continue;
      if (beat.dialogue.isNotEmpty) {
        var index = 0;
        for (final m in beat.utterances.allMatches(text)) {
          final cue = beat.dialogue[index++];
          if (cue != null) result[base + m.start] = cue;
        }
      }
      base += text.length + 2;
    }
    return result;
  }

  static String sceneText(StoryProject p, int act, int scene) {
    final beats = p.beats['$act-$scene'] ?? const [];
    return [for (int b = 0; b < beats.length; b++) p.prose['$act-$scene-$b']]
        .map((beat) => beat?.final_ ?? beat?.draft ?? '')
        .where((s) => s.isNotEmpty)
        .join('\n\n');
  }

  // Parse the whole scene first. A cut inside dialogue must keep the
  // attribution (which may follow the closing quote) and delivery style.
  static Iterable<StoryVoiceSegment> readingClips(List<StoryVoiceSegment> parts, int from) sync* {
    final boundary = RegExp(r'(?:[.!?…。！？]+[”"’)]*(?=\s|$)|\n+)');
    for (final part in parts) {
      final text = part.text;
      var start = (from - part.offset).clamp(0, text.length);
      while (start < text.length) {
        final limit = (start + 180).clamp(0, text.length);
        var end = limit;
        final match = boundary.firstMatch(text.substring(start, (limit + 1).clamp(0, text.length)));
        if (match != null) {
          end = start + match.end;
        } else if (end < text.length) {
          final space = text.lastIndexOf(RegExp(r'\s'), end);
          if (space > start) end = space;
          if (text.codeUnitAt(end) >> 10 == 0x37) end--;
        }
        final raw = text.substring(start, end);
        if (raw.trim().isNotEmpty) {
          yield StoryVoiceSegment(
            text: raw.trim(),
            offset: part.offset + start + raw.length - raw.trimLeft().length,
            voiceKey: part.voiceKey,
            dialogue: part.dialogue,
            characterName: part.characterName,
            style: part.style,
          );
        }
        start = end;
      }
    }
  }

  static Future<StoryAudio?> render(
    String text,
    List<StoryCastMember> cast,
    TtsService tts, {
    bool Function()? isCancelled,
    int from = 0,
    bool incremental = false,
    Map<int, StoryDialogue> directions = const {},
  }) async {
    if (text.trim().isEmpty) return null;
    bool current() => !(isCancelled?.call() ?? false);
    if (tts.castSettings.ttsEngine == 'elevenlabs') {
      final file = await tts.generateAudioFile(text.substring(from));
      if (file == null) return null;
      if (!current()) {
        await discardStoryAudio(file);
        return null;
      }
      return StoryAudio(file, const []);
    }
    final parts = parseVoiceSegments(text, cast, directions: directions, splitQuotes: incremental);
    if (incremental) {
      final settings = tts.castSettings;
      final clips = readingClips(
        parts,
        from,
      ).where((part) => tts.audible(part.spokenText(quotedOnly: settings.ttsNarrateQuotedOnly, mode: settings.speechMode))).iterator;
      if (!clips.moveNext()) return null;
      final first = clips.current;
      final next = clips.moveNext() ? clips.current.offset : null;
      final audio = await synthesize([first], tts, current: current, timed: true, trimEdges: true);
      return audio == null ? null : StoryAudio(audio.file, audio.cues, next: next);
    }
    return synthesize(
      [
        for (final part in parts)
          if (part.offset + part.text.length > from)
            if (part.offset >= from)
              part
            else
              StoryVoiceSegment(
                text: part.text.substring(from - part.offset),
                voiceKey: part.voiceKey,
                offset: from,
                dialogue: part.dialogue,
                style: part.style,
                characterName: part.characterName,
              ),
      ],
      tts,
      current: current,
      timed: true,
    );
  }

  static Future<StoryAudio?> synthesize(
    List<StoryVoiceSegment> parts,
    TtsService tts, {
    required bool Function() current,
    required bool timed,
    bool trimEdges = false,
    void Function(int)? progress,
  }) async {
    final engine = tts.castSettings.ttsEngine;
    final zonos = tts.usesZonos;
    final rate = zonos ? tts.zonosRate : 0;
    if (engine == 'elevenlabs') throw StateError('Choose a WAV speech engine such as ZONOS3 to export an audiobook.');
    return StoryAudioWriter.render(
      timed: timed,
      current: current,
      write: (writer) async {
        for (int i = 0; i < parts.length; i++) {
          if (!current()) return;
          if (engine != tts.castSettings.ttsEngine || !tts.castSettings.ttsEnabled) throw StateError('Speech settings changed. Restart narration.');
          final part = parts[i];
          final spoken = part.spokenText(quotedOnly: tts.castSettings.ttsNarrateQuotedOnly, mode: tts.castSettings.speechMode);
          if (!tts.audible(spoken)) continue;
          if (zonos) {
            final stream = tts.streamZonos(spoken, voiceKey: part.voiceKey, rate: rate, isCurrent: current);
            final settings = tts.castSettings;
            final whisper = part.style == 'whisper' && settings.speechMode != SpeechMode.off && settings.expressionIntensity > 0 && tts.supportsDelivery;
            await writer.append(trimEdges ? trimReadingEdges(stream, rate) : stream, rate, part.text, part.offset, current, whisper: whisper);
          } else {
            final file = await tts.generateAudioFile(spoken, voiceKey: part.voiceKey);
            if (file == null) throw StateError('The speech engine could not render passage ${i + 1}.');
            try {
              if (current()) await writer.appendWav(file, part.text, part.offset, current);
            } finally {
              await discardStoryAudio(file);
            }
          }
          if (current()) progress?.call(i + 1);
        }
      },
    );
  }

  static Future<File?> synthesizeStitchedWav(String text, List<StoryCastMember> cast, TtsService tts, {bool Function()? isCancelled}) async =>
      (await render(text, cast, tts, isCancelled: isCancelled))?.file;
}
