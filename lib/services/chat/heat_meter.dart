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

enum HeatContact { none, teasing, intimate, intense }

class HeatMeter {
  HeatMeter._();

  static const int maxHeat = 100;

  static const int edge = 85;

  static const int softAfterClimax = 50;

  static HeatContact? parseContact(String? raw) {
    if (raw == null) return null;
    final s = raw.trim().toLowerCase();
    if (s.isEmpty) return null;
    for (final c in HeatContact.values) {
      if (c.name == s) return c;
    }
    return HeatContact.none;
  }

  static int basePoints(HeatContact c) => switch (c) {
    HeatContact.none => 0,
    HeatContact.teasing => 4,
    HeatContact.intimate => 10,
    HeatContact.intense => 16,
  };

  static double lustPace(int lust) {
    if (lust <= 15) return 0.5;
    if (lust <= 40) return 1.0;
    if (lust <= 70) return 1.25;
    return 1.5;
  }

  static int next({
    required int heat,
    required HeatContact contact,
    required int lust,
    required int lustDelta,
    required bool hardLock,
  }) {
    if (contact == HeatContact.none) {
      final half = heat ~/ 2;
      return half < 5 ? 0 : half;
    }
    if (hardLock || lustDelta < 0 || lust <= -20) return heat;
    final gain = (basePoints(contact) * lustPace(lust)).floor();
    return (heat + gain).clamp(0, maxHeat);
  }

  static int afterClimax({required int heat, required bool soft}) =>
      soft ? (heat < softAfterClimax ? heat : softAfterClimax) : 0;

  static String tierName(int heat) {
    if (heat <= 0) return 'Cool';
    if (heat < 20) return 'Warming';
    if (heat < 40) return 'Building';
    if (heat < 70) return 'Climbing';
    if (heat < edge) return 'Close';
    return 'On the edge';
  }

  static String contactRubric(
    String charName,
    String userName, {
    bool offStage = false,
  }) =>
      '- "contact": the sexual contact ${offStage ? 'the scene brings' : '$userName\'s message brings'} to '
      '$charName THIS turn — exactly one of "none", "teasing", "intimate", '
      '"intense". none: no sexual touch (talk, flirting, a look, a hug, food, '
      'work). teasing: light sexual touch — kissing with intent, wandering '
      'hands, touching through clothes. intimate: direct sexual contact. '
      'intense: sustained, explicit stimulation.\n'
      '${offStage ? '  Judge only what physically happens to $charName in the scene or the stage directions, not how much $charName wants it — that is arousal_delta.\n' : '  Judge only what physically happens to $charName, not how much $charName wants it — that is arousal_delta.\n'}';

  static String bodyLine(String name, int heat) {
    if (heat <= 0) return '';
    if (heat < 40) {
      return 'Body: $name is just getting started — warming, nowhere near '
          'release. Do not narrate $name\'s orgasm this reply.';
    }
    if (heat < 70) {
      return 'Body: $name is climbing — breath and focus going, release '
          'still a way off. Do not narrate $name\'s orgasm this reply.';
    }
    if (heat < edge) {
      return 'Body: $name is close — if it keeps up like this, release is '
          'near.';
    }
    return 'Body: $name is on the edge. If stimulation keeps up, let $name '
        'tip over naturally, in $name\'s own voice, without waiting for '
        'permission.';
  }
}
