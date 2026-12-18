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

import 'package:front_porch_ai/services/chat/realism_tools/realism_tool_names.dart';
import 'package:front_porch_ai/services/chat/realism_tools/realism_tool_schemas.dart';

Map<String, dynamic> _intField(String description) => {
  'type': 'integer',
  'description': description,
};
Map<String, dynamic> _strField(String description) => {
  'type': 'string',
  'description': description,
};

final Map<String, Map<String, dynamic>> kDesireToolFields = {
  'arousal_delta': _intField(
    'Physical desire shift this turn (only when asked for in the prompt).',
  ),
  'arousal_reason': _strField(
    'One brief in-character thought explaining the desire shift, or "none".',
  ),
  'contact': _strField(
    'Sexual contact the character receives this turn: none, teasing, '
    'intimate or intense (only when asked for in the prompt).',
  ),
};

final Map<String, Map<String, dynamic>> kDirectorMoodFields = {
  'emotion': _strField('The dominant emotional state, one nuanced word.'),
  'emotion_intensity': {
    'type': 'string',
    'enum': ['mild', 'moderate', 'strong'],
  },
  'emotion_cause': _strField(
    'Why the character feels this, in at most twelve words, in their own '
    'terms; "none" when neutral.',
  ),
  'emotion_change': {
    'type': 'string',
    'enum': ['held', 'stoked', 'moved'],
    'description':
        'held: the same feeling carrying on. stoked: the same feeling, '
        'freshly fed by this turn. moved: a different feeling now.',
  },
};

final Map<String, Map<String, dynamic>> kDirectorStateToolFields = {
  ...kDirectorMoodFields,
  ...kDesireToolFields,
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

final Map<String, Map<String, dynamic>> kClimaxFields = {
  'is_climax': {
    'type': 'boolean',
    'description': 'True ONLY when the character themselves reached climax.',
  },
  'refractory_turns': _intField(
    'Cooldown turns (0-12, 0 = no cooldown needed) when is_climax is '
    'true, else 0.',
  ),
  'user_climaxed': {
    'type': 'boolean',
    'description':
        'True only if the user also climaxed in this reply. Judge it '
        'independently of the character answer.',
  },
};

final List<Map<String, dynamic>> kClimaxEvalTools = [
  _tool(
    kClimaxToolName,
    'Report whether the character reached climax.',
    kClimaxFields,
    const ['is_climax', 'refractory_turns', 'user_climaxed'],
  ),
];

List<Map<String, dynamic>> kDesireEvalToolsFor({required bool scoreDesire}) => [
  _tool(
    kDesireToolName,
    scoreDesire
        ? 'Report the character\'s mood this turn and how the scene shifted '
              'their physical desire.'
        : 'Report the character\'s mood this turn.',
    {...kDirectorMoodFields, if (scoreDesire) ...kDesireToolFields},
    [
      'emotion',
      'emotion_intensity',
      'emotion_change',
      if (scoreDesire) 'arousal_delta',
    ],
  ),
];

final List<Map<String, dynamic>> kDesireEvalTools = kDesireEvalToolsFor(
  scoreDesire: true,
);

final Map<String, Map<String, dynamic>> kReplyFactsFields = {
  ...kClimaxFields,
  ...kPocketsFields,
  'posture': _strField(
    'Current physical position and location (brief phrase), or "none".',
  ),
};

List<Map<String, dynamic>> kReplyFactsToolsFor({
  required bool askClimax,
  required bool askPockets,
  required bool askPosture,
}) => [
  _tool(
    kReplyFactsToolName,
    'Report the scene facts this reply changed (climax / inventory / '
    'posture).',
    kReplyFactsFields,
    [
      if (askClimax) ...['is_climax', 'refractory_turns', 'user_climaxed'],
      if (askPockets) 'inventory_ops',
      if (askPosture) 'posture',
    ],
  ),
];
