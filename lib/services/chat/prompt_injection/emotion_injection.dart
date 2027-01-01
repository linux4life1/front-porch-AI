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

import 'package:front_porch_ai/services/chat/mood_effects.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';

class EmotionInjection {
  final bool Function() getRealismEnabled;
  final String Function() getCharacterEmotion;
  final String Function() getEmotionIntensity;

  final String Function() getEmotionCause;
  final int Function() getEmotionHeldTurns;
  final String Function()? innerCue;

  EmotionInjection({
    required this.getRealismEnabled,
    required this.getCharacterEmotion,
    required this.getEmotionIntensity,
    String Function()? getEmotionCause,
    int Function()? getEmotionHeldTurns,
    this.innerCue,
  }) : getEmotionCause = getEmotionCause ?? _noCause,
       getEmotionHeldTurns = getEmotionHeldTurns ?? _noHold;

  static String _noCause() => '';
  static int _noHold() => 0;

  String buildEmotionInjection({bool includeInner = false}) {
    if (!getRealismEnabled()) return '';
    final mood = MoodState(label: getCharacterEmotion().trim(), intensity: getEmotionIntensity().trim(), cause: getEmotionCause(), held: getEmotionHeldTurns());
    final cue = includeInner ? innerCue?.call() ?? '' : '';
    if (mood.isNeutral) return cue;
    final line = moodPromptLine(mood);
    final effects = moodEffectsLine(mood);
    if (cue.isNotEmpty) {
      return [
        line.replaceFirst(': they act on it before anything else', ''),
        effects.replaceAll(' before anything else', ''),
        cue,
      ].where((s) => s.isNotEmpty).join('\n');
    }
    return effects.isEmpty ? line : '$line\n$effects';
  }
}
