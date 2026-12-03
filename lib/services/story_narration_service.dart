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
import 'package:front_porch_ai/utils/utils.dart';

class StoryVoiceSegment {
  final String text;
  final String? voiceKey;
  final String? characterName;

  const StoryVoiceSegment({required this.text, this.voiceKey, this.characterName});
}

class StoryNarrationService {
  const StoryNarrationService._();

  static List<StoryVoiceSegment> parseVoiceSegments(String text, List<StoryCastMember> cast) {
    final script = parseScriptSegments(text, cast);
    if (script != null) return script;
    final segments = <StoryVoiceSegment>[];
    final dialoguePattern = RegExp(r'["“”]([^"“”]+)["“”]');
    int lastEnd = 0;

    for (final match in dialoguePattern.allMatches(text)) {
      if (match.start > lastEnd) {
        final narration = text.substring(lastEnd, match.start).trim();
        if (narration.isNotEmpty) {
          segments.add(StoryVoiceSegment(text: narration));
        }
      }

      final searchStart = (match.start - 100).clamp(0, text.length);
      final searchEnd = (match.end + 60).clamp(0, text.length);
      final context = text.substring(searchStart, searchEnd).toLowerCase();

      String? matchedVoice;
      String? matchedName;
      for (final c in cast) {
        final voice = c.voiceModel;
        if (voice != null && voice.isNotEmpty) {
          final firstName = c.name.split(' ').first.toLowerCase();
          if (firstName.isNotEmpty && context.contains(firstName)) {
            matchedVoice = voice;
            matchedName = c.name;
            break;
          }
        }
      }

      segments.add(StoryVoiceSegment(text: match.group(1) ?? '', voiceKey: matchedVoice, characterName: matchedName));
      lastEnd = match.end;
    }

    if (lastEnd < text.length) {
      final remaining = text.substring(lastEnd).trim();
      if (remaining.isNotEmpty) {
        segments.add(StoryVoiceSegment(text: remaining));
      }
    }

    if (segments.isEmpty) {
      segments.add(StoryVoiceSegment(text: text));
    }

    return segments;
  }

  static final _speakerLine = RegExp(r"^([A-Z][A-Z .'\-]{0,30}):\s*(.*)$");

  static List<StoryVoiceSegment>? parseScriptSegments(String text, List<StoryCastMember> cast) {
    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (lines.length < 2) return null;
    final labelled = lines.where(_speakerLine.hasMatch).length;
    if (labelled * 10 < lines.length * 6) return null;

    final segments = <StoryVoiceSegment>[];
    for (final line in lines) {
      final m = _speakerLine.firstMatch(line);
      if (m == null) {
        segments.add(StoryVoiceSegment(text: line));
        continue;
      }
      final label = m.group(1)!.trim().toLowerCase();
      final spoken = m.group(2)!.trim();
      if (spoken.isEmpty) continue;
      StoryCastMember? who;
      for (final c in cast) {
        final first = c.name.split(' ').first.toLowerCase();
        if (first.isNotEmpty && (label == first || label.startsWith('$first '))) {
          who = c;
          break;
        }
      }
      final voice = who?.voiceModel;
      segments.add(
        StoryVoiceSegment(text: spoken, voiceKey: (voice ?? '').isEmpty ? null : voice, characterName: who?.name),
      );
    }
    return segments.isEmpty ? null : segments;
  }

  static Future<File?> synthesizeStitchedWav(
    String text,
    List<StoryCastMember> cast,
    TtsService tts, {
    bool Function()? isCancelled,
  }) async {
    if (text.trim().isEmpty) return null;

    final hasVoiced = cast.any((c) => (c.voiceModel ?? '').isNotEmpty);
    if (!hasVoiced) {
      return tts.generateAudioFile(text);
    }

    final segments = parseVoiceSegments(text, cast);
    final files = <File>[];
    for (final seg in segments) {
      if (isCancelled?.call() ?? false) break;
      if (seg.text.trim().isEmpty) continue;
      final file = await tts.generateAudioFile(seg.text, voiceKey: seg.voiceKey);
      if (file != null) files.add(file);
    }

    if (files.isEmpty) return null;
    if (files.length == 1) return files.first;
    return await WavUtils.concatenateWavFiles(files) ?? files.first;
  }
}
