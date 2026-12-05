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

import 'package:front_porch_ai/services/chat/preference_phrases.dart';

class PreferenceScoring {
  PreferenceScoring._();

  static String block({
    required String charName,
    List<String> likes = const [],
    List<String> dislikes = const [],
    List<String> intimateInto = const [],
    List<String> intimateNotInto = const [],
    bool intimateAgency = false,
  }) {
    final l = sanitizePreferencePhrases(likes);
    final d = sanitizePreferencePhrases(dislikes);
    final i = sanitizePreferencePhrases(intimateInto);
    final n = sanitizePreferencePhrases(intimateNotInto);
    if (l.isEmpty && d.isEmpty && i.isEmpty && n.isEmpty) return '';

    final parts = [
      if (l.isNotEmpty) 'drawn to ${l.join(', ')}',
      if (d.isNotEmpty) 'put off by ${d.join(', ')}',
      if (i.isNotEmpty) 'warms to ${i.join(', ')}',
      if (n.isNotEmpty) 'not interested in ${n.join(', ')}',
    ];
    return 'Specifically, $charName is ${parts.join('; ')}. '
        'Weigh the exchange against those: a moment that touches something they '
        'are drawn to lands harder than the same words otherwise would, and one '
        'that hits something they are put off by costs more — even when it was '
        'kindly meant. When one of these is what actually moved a score, SAY SO '
        'in that score\'s reason, naming it — the user sees those reasons and '
        'they are how a number stops being arbitrary. Do not invent preferences '
        'beyond these. '
        'A listed taste owns the SIGN of bond, emotion, and arousal — not only '
        'the size. If this turn is something they are drawn to or warm to, '
        'those meters rise even when a generic reading would call it rejection, '
        'humiliation, or being pushed away — flight, struggle, chase, capture, '
        'a no that is the play they want. Emotion follows that taste (focus, '
        'hunger, satisfaction), not generic hurt. Trust does not automatically '
        'follow: trust is whether they can rely on this person, not whether the '
        'hunt felt good. Vanilla rejection physics apply only when no listed '
        'taste matches this turn. A genuine out-of-play stop — they mean stop, '
        'not play-struggle — is still negative. '
        '${intimateAgency ? 'When $charName asked for one of these and was refused — or was '
                  'given it — that is a real moment, not a neutral exchange. Score it '
                  'as one, and let the direction fit who they are: pressed and turned '
                  'down reads as anger or cold distance in a dominant character, and '
                  'as hurt or retreat in a gentler one. Unless that refusal, '
                  'struggle, or flight is itself one of those tastes — then it is '
                  'fuel, not a wound. ' : ''}'
        '\n\n';
  }
}
