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

export 'package:front_porch_ai/utils/think_tags.dart' show stripThinkBlocks;

String applyCharMacro(String field, String name) {
  final full = name.trim();
  if (full.isEmpty) return field;

  final targets = <String>[full];
  for (final part in full.split(RegExp(r'\s+'))) {
    if (part.length >= 3 && !targets.contains(part)) targets.add(part);
  }

  var out = field;
  for (final t in targets) {
    out = out.replaceAll(RegExp('\\b${RegExp.escape(t)}\\b', caseSensitive: false), '{{char}}');
  }
  return out;
}

void applyCharMacroToCard(CharacterCard card, String name) {
  if (name.trim().isEmpty) return;
  card.description = applyCharMacro(card.description, name);
  card.personality = applyCharMacro(card.personality, name);
  card.scenario = applyCharMacro(card.scenario, name);
  card.firstMessage = applyCharMacro(card.firstMessage, name);
  card.mesExample = applyCharMacro(card.mesExample, name);
  card.alternateGreetings = card.alternateGreetings.map((g) => applyCharMacro(g, name)).toList();
}

final RegExp _singleBraceDynamicMacro = RegExp(
  r'(?<!\{)\{(roll|pick|random|dice)\b([^{}]*)\}(?!\})',
  caseSensitive: false,
);

String fixDynamicMacroBraces(String content) =>
    content.replaceAllMapped(_singleBraceDynamicMacro, (m) => '{{${m[1]!.toLowerCase()}${m[2]}}}');
