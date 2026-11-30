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

// The bogey beat judge's tool schema, beside its own builders so
// realism_tool_schemas.dart stays under the size law (the place-mint and
// skip-reader precedent).

import 'realism_tool_names.dart';

Map<String, dynamic> _strField(String description) => {
  'type': 'string',
  'description': description,
};

Map<String, dynamic> _tool(
  String name,
  String description,
  Map<String, Map<String, dynamic>> fields,
  List<String> required,
) => {
  'type': 'function',
  'function': {
    'name': name,
    'description': description,
    'parameters': {
      'type': 'object',
      'properties': fields,
      'required': required,
    },
  },
};

/// The bogey beat judge (`BogeyBeat`): which flaw the story just invited,
/// the situation that invites it, and how the flaw it asked for last reply
/// actually landed.
///
/// `beat` carries no `enum` on purpose. `_matchesEvalSchema` rejects a whole
/// text answer over one out-of-enum word, and a model asked to grade prose
/// invents close calls ("partly_held", "wavered"). The parser reads what it
/// can and an unknown outcome holds the tally, exactly as it does when the
/// field is absent (`2026-10-13-required-tool-field-broke-text-salvage`).
final Map<String, Map<String, dynamic>> kBogeyBeatFields = {
  'hook': _strField(
    'Number of the flaw this moment invites, as it is listed, or "none".',
  ),
  'why': _strField('At most eight words naming the situation, or "none".'),
  'beat': _strField(
    'How the flaw asked for in the last reply landed: "faltered", "held", '
    'or "none".',
  ),
};

final List<Map<String, dynamic>> kBogeyBeatEvalTools = [
  _tool(
    kBogeyBeatToolName,
    'Report which flaw this moment invites and how the last one landed.',
    kBogeyBeatFields,
    const ['hook'],
  ),
];
