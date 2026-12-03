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

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';

class ImageGenContext {
  final ImageGenMode mode;
  final String style; // 'photorealistic' | 'anime' | 'fantasy_art' ...
  final String paradigm; // 'natural' | 'tags' (from storage.imageGenSettings.imageGenPromptParadigm)

  final String? characterName;
  final String? characterDescription; // appearance-focused only (card desc)
  final String? currentExpression; // short visual/pose hint if available (e.g. "smiling warmly, hand on hip")

  final String? lastMessage; // the raw displayText of the last message (usually the narrative to illustrate)
  final List<String>? recentMessages; // up to ~5 prior for "recent events" context (still distilled)
  final String? scenario; // used primarily for environment / time / location cues
  final String? worldInfo; // setting / atmosphere seed (environment only)

  final String? personaName;
  final String? personaText; // appearance description for the user's persona

  final bool isGroupNonObserver;
  final String? currentSpeakerId; // or name; builder uses for "which char is acting" in fromLast/visualize

  final String? timeOfDay; // e.g. "evening", "midnight", "golden hour"
  final String? lightingHint; // free-form extra (e.g. "candlelight", "neon rain")

  final String? userInstruction;

  const ImageGenContext({
    required this.mode,
    required this.style,
    required this.paradigm,
    this.characterName,
    this.characterDescription,
    this.currentExpression,
    this.lastMessage,
    this.recentMessages,
    this.scenario,
    this.worldInfo,
    this.personaName,
    this.personaText,
    this.isGroupNonObserver = false,
    this.currentSpeakerId,
    this.timeOfDay,
    this.lightingHint,
    this.userInstruction,
  });

  String resolveMacros(String? text) {
    if (text == null || text.isEmpty) return '';
    return MacroResolver().resolve(
      text,
      MacroContext(userName: personaName ?? 'User', characterName: characterName ?? 'Character'),
    );
  }

  static String truncate(String text, int maxLen) {
    if (text.length <= maxLen) return text;
    final cut = text.substring(0, maxLen);
    final lastSpace = cut.lastIndexOf(' ');
    if (lastSpace > maxLen ~/ 2) {
      return '${cut.substring(0, lastSpace)}...';
    }
    return '$cut...';
  }

  String get effectiveCharacterAppearance {
    final desc = characterDescription?.trim() ?? '';
    if (currentExpression != null && currentExpression!.isNotEmpty) {
      return desc.isNotEmpty ? '$desc, ${currentExpression!.trim()}' : currentExpression!.trim();
    }
    return desc;
  }

  @override
  String toString() =>
      'ImageGenContext(mode: $mode, style: $style, paradigm: $paradigm, '
      'char: ${characterName ?? "none"}, lastMsgLen: ${lastMessage?.length ?? 0}, '
      'userInstr: ${userInstruction != null})';
}
