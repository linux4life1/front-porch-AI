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

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/chat/body_clock.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';

List<String> needsOffOf(CharacterCard? c) => c?.frontPorchExtensions?.needsOff ?? const [];

List<String> enabledNeedKeys(CharacterCard? c) => needsThatAreOn(NeedsSimulation.needKeys, needsOffOf(c));

Map<String, int> visibleNeedsFor(Map<String, int> vector, CharacterCard? c) => visibleNeeds(vector, needsOffOf(c));

String needTitle(String key) {
  if (key.isEmpty) return key;
  return '${key[0].toUpperCase()}${key.substring(1)}';
}
