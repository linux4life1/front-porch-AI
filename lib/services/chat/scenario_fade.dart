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

class ScenarioFade {
  ScenarioFade._();

  static const int kMaxStrength = 10;

  static const int kUserMessagesPerStrengthStep = 6;

  static int get dropAfterUserMessages => kMaxStrength * kUserMessagesPerStrengthStep;

  static int strengthForUserMessageCount(int userMessageCount) {
    final n = userMessageCount < 0 ? 0 : userMessageCount;
    final dropped = n ~/ kUserMessagesPerStrengthStep;
    final s = kMaxStrength - dropped;
    if (s <= 0) return 0;
    if (s > kMaxStrength) return kMaxStrength;
    return s;
  }

  static String wrapForChat(String scenario, List<ChatMessage> messages) =>
      wrapScenario(scenario, strengthForUserMessageCount(messages.where((m) => m.isUser).length));

  static String wrapScenario(String scenario, int strength) {
    final text = scenario.trim();
    if (text.isEmpty || strength <= 0) return '';

    if (strength >= 8) {
      return 'Scenario: $text\n';
    }
    if (strength >= 4) {
      return 'Scenario (background — the story may already have moved on): '
          '$text\n';
    }
    return 'Opening premise only (no longer current unless the scene still '
        'fits — prefer recent history and Where we are): $text\n';
  }
}
