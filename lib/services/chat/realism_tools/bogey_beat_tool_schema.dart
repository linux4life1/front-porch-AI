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

final Map<String, Map<String, dynamic>> kBogeyBeatFields = {
  'hook': _strField(
    'The listed flaw number the last line opens. A compliment, a test, a dare, '
    'an unfinished attempt, a place, or a task is an opening. "none" only when '
    'the line opens none of the flaws.',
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
