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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/preference_phrases.dart';
import 'speaker_resolution.dart';

class PreferencesInjection with SpeakerCardResolver {
  @override
  final bool Function() getIsGroupNonObserverMode;
  @override
  final String Function() getCurrentSpeakerIdForRealism;
  @override
  final List<CharacterCard> Function() getGroupCharacters;
  @override
  final String Function(CharacterCard) getCharacterIdFromCard;
  @override
  final CharacterCard? Function() getActiveCharacter;

  final bool Function() getNsfwEnabled;

  final bool Function()? getIntimateAgencyEnabled;

  PreferencesInjection({
    required this.getIsGroupNonObserverMode,
    required this.getCurrentSpeakerIdForRealism,
    required this.getGroupCharacters,
    required this.getCharacterIdFromCard,
    required this.getActiveCharacter,
    required this.getNsfwEnabled,
    this.getIntimateAgencyEnabled,
  });

  static const maxPhraseChars = 420;

  String buildPreferencesInjection() {
    final card = speakerCard();
    final ext = card?.frontPorchExtensions;
    if (ext == null) return '';

    final nsfw = getNsfwEnabled();

    final lists = [ext.likes, ext.dislikes, if (nsfw) ext.intimateInto, if (nsfw) ext.intimateNotInto];
    final share = maxPhraseChars ~/ (lists.isEmpty ? 1 : lists.length);
    final trimmed = [for (final l in lists) sanitizePreferencePhrases(l, maxTotalChars: share)];

    final likes = trimmed[0];
    final dislikes = trimmed[1];
    final into = nsfw ? trimmed[2] : const <String>[];
    final notInto = nsfw ? trimmed[3] : const <String>[];

    final lines = <String>[];

    if (likes.isNotEmpty || dislikes.isNotEmpty) {
      final parts = [
        if (likes.isNotEmpty) 'drawn to ${likes.join(', ')}',
        if (dislikes.isNotEmpty) 'put off by ${dislikes.join(', ')}',
      ];
      lines.add(
        'Tastes: ${parts.join('; ')} — these colour how they react to what '
        'is already happening; never steer the scene toward them.',
      );
    }

    if (into.isNotEmpty || notInto.isNotEmpty) {
      final parts = [
        if (into.isNotEmpty) 'warms to ${into.join(', ')}',
        if (notInto.isNotEmpty) 'not interested in ${notInto.join(', ')}',
      ];
      lines.add(
        (getIntimateAgencyEnabled?.call() ?? false)
            ? 'In intimate moments: ${parts.join('; ')} — theirs to ACT on, not '
                  'just to feel. They pursue what they warm to and can raise '
                  'it themselves, in their own register: a dominant character '
                  'presses for it, a soft-spoken one suggests or waits to be '
                  'noticed. They turn down what they are not interested in '
                  'rather than going along with it. Being refused something '
                  'they wanted marks their mood — sharper, or hurt, or cooler '
                  'than before, as fits who they are. Still one thread of who '
                  'they are, not the only thing they want.'
            : 'In intimate moments: ${parts.join('; ')} — only relevant when '
                  'the scene is already there.',
      );
    }

    return lines.join('\n');
  }
}
