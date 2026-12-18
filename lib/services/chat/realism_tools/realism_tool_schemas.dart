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

import 'package:front_porch_ai/services/chat/realism_tools/bogey_beat_tool_schema.dart';
import 'package:front_porch_ai/services/chat/realism_tools/realism_tool_names.dart';
import 'package:front_porch_ai/services/chat/realism_tools/place_mint_tool_schema.dart';
import 'package:front_porch_ai/services/chat/realism_tools/afterglow_tool_schemas.dart';
import 'package:front_porch_ai/services/chat/realism_tools/skip_reader_tool_schema.dart';
import 'package:front_porch_ai/utils/utils.dart';

Map<String, dynamic> _intField(String description) => {
  'type': 'integer',
  'description': description,
};
Map<String, dynamic> _strField(String description) => {
  'type': 'string',
  'description': description,
};

final Map<String, Map<String, dynamic>> _relationshipFields = {
  'relationship_delta': _intField(
    'Warmth shift this turn, by the character\'s own standards.',
  ),
  'bond_reason': _strField(
    'One brief in-character thought explaining the shift, or "none".',
  ),
  'trust_delta': _intField('Trust shift from the user\'s behavior this turn.'),
  'trust_reason': _strField(
    'One brief in-character thought about why, or "none".',
  ),
};

final Map<String, Map<String, dynamic>> _emotionalFields = {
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
  ...kDesireToolFields,
};

final Map<String, Map<String, dynamic>> _narrativeFields = {
  'proposed_objective': _strField(
    'A goal the character independently wants to pursue, or "none".',
  ),
  'serves_ambition': _strField(
    'The number of the ambition the proposed objective is a step toward, or '
    '"none". Only asked for when the character has ambitions.',
  ),
  'fixation_topic': _strField(
    'An intrusive thought the character keeps returning to, or "none".',
  ),
};

final Map<String, Map<String, dynamic>> _oneShotFields = {
  ..._relationshipFields,
  ..._emotionalFields,
  ..._narrativeFields,
  'reason': _strField(
    'One brief sentence naming the key relationship change, or "none".',
  ),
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

final List<Map<String, dynamic>> kRelationshipEvalTools = [
  _tool(
    kRelationshipTool,
    'Report how this exchange landed for the character (bond + trust).',
    _relationshipFields,
    const ['relationship_delta', 'trust_delta'],
  ),
];

final List<Map<String, dynamic>> kEmotionalEvalTools = [
  _tool(
    kEmotionalTool,
    'Report what the character truly feels right now.',
    _emotionalFields,
    const ['emotion', 'emotion_intensity', 'emotion_change'],
  ),
];

final List<Map<String, dynamic>> kNarrativeEvalTools = [
  _tool(
    kNarrativeTool,
    'Report what the character now wants and what lingers with them.',
    _narrativeFields,
    const [],
  ),
];

final List<Map<String, dynamic>> kJudgeEvalTools = [
  ...kRelationshipEvalTools,
  ...kEmotionalEvalTools,
  ...kNarrativeEvalTools,
];

final List<Map<String, dynamic>> kOneShotEvalTools = [
  _tool(
    kOneShotTool,
    'Report the full realism evaluation for this exchange in one call.',
    _oneShotFields,
    const [
      'relationship_delta',
      'trust_delta',
      'emotion',
      'emotion_intensity',
      'emotion_change',
    ],
  ),
];

final Map<String, Map<String, dynamic>> _needsImpactFields = {
  for (final k in const [
    'hunger',
    'energy',
    'hygiene',
    'fun',
    'social',
    'bladder',
    'comfort',
  ])
    '${k}_delta': _intField('Net signed effect on $k.'),
  'reason': _strField('Brief grounded reason for the deltas.'),
};

final List<Map<String, dynamic>> kNeedsImpactEvalTools = [
  _tool(
    kNeedsImpactTool,
    'Report the scene\'s net signed effects on the character\'s needs.',
    _needsImpactFields,
    const [
      'hunger_delta',
      'energy_delta',
      'hygiene_delta',
      'fun_delta',
      'social_delta',
      'bladder_delta',
      'comfort_delta',
      'reason',
    ],
  ),
];

final Map<String, Map<String, dynamic>> _sceneTimeFields = {
  'minutes_elapsed': _intField(
    'In-story minutes the latest completed exchange took (1-180). Never 0 '
    'for a finished spoken reply; use continuous_instant for the same moment.',
  ),
  'continuous_instant': {
    'type': 'boolean',
    'description':
        'True ONLY when the scene is one continuous instant (mid-action, '
        'same moment). A finished spoken reply is never this.',
  },
  'new_day': {
    'type': 'boolean',
    'description':
        'True ONLY if the conversation explicitly transitioned to the next '
        'day (slept, woke up, scene break). Merely mentioning yesterday or '
        'tomorrow does NOT count.',
  },
  'posture': _strField(
    'Current physical position and location (brief phrase), or "none".',
  ),
  'days_elapsed': _intField(
    'Whole days skipped ONLY when the reply explicitly narrates a jump of '
    'days or more ("a week later"). 0 otherwise.',
  ),
  'new_place_name': _strField(
    'Only with scene_place "new": the exact NAME of the place the '
    'narration arrived at ("the Salt Garden"). Blank if it has no name.',
  ),
  'new_place_descriptor': _strField(
    'Only with scene_place "new": one line on what the place is, drawn '
    'from the narration. Blank when there is nothing to say.',
  ),
  'scene_place': _strField(
    'Where the reply leaves the scene: "same", or one of the place ids '
    'listed in the prompt. Report a move ONLY when the narration actually '
    'arrives there; a plan or a mention is "same". Only asked for when '
    'the setting has connected places.',
  ),
};

final List<Map<String, dynamic>> kSceneTimeEvalTools = [
  _tool(
    kSceneTimeTool,
    'Report the character\'s current physical position and stance.',
    _sceneTimeFields,
    const ['posture'],
  ),
];

final List<Map<String, dynamic>> kSceneTimeOnlyEvalTools = [
  _tool(
    kSceneTimeTool,
    'Report how much in-story time the latest exchange took.',
    {
      'minutes_elapsed': _sceneTimeFields['minutes_elapsed']!,
      'continuous_instant': _sceneTimeFields['continuous_instant']!,
      'new_day': _sceneTimeFields['new_day']!,
      'days_elapsed': _sceneTimeFields['days_elapsed']!,
      ...kJudgedJumpFields,
      'scene_place': _sceneTimeFields['scene_place']!,
      'new_place_name': _sceneTimeFields['new_place_name']!,
      'new_place_descriptor': _sceneTimeFields['new_place_descriptor']!,
    },
    const ['minutes_elapsed'],
  ),
];

final Map<String, dynamic> _todaySentenceField = _strField(
  'One sentence of what they are doing or planning today, or "none".',
);

final List<Map<String, dynamic>> kSceneTimeOnlyEvalToolsWithToday = [
  _tool(
    kSceneTimeTool,
    'Report how much in-story time the latest exchange took, and today\'s plan.',
    {
      'minutes_elapsed': _sceneTimeFields['minutes_elapsed']!,
      'continuous_instant': _sceneTimeFields['continuous_instant']!,
      'new_day': _sceneTimeFields['new_day']!,
      'days_elapsed': _sceneTimeFields['days_elapsed']!,
      ...kJudgedJumpFields,
      'scene_place': _sceneTimeFields['scene_place']!,
      'new_place_name': _sceneTimeFields['new_place_name']!,
      'new_place_descriptor': _sceneTimeFields['new_place_descriptor']!,
      'today_sentence': _todaySentenceField,
    },
    const ['minutes_elapsed', 'today_sentence'],
  ),
];

final List<Map<String, dynamic>> kOneShotEvalToolsWithToday = kOneShotEvalTools;

final Map<String, Map<String, dynamic>> _expressionFields = {
  'label': {
    'type': 'string',
    'enum': EmotionLabels.all,
    'description': 'The standard expression label the emotion maps to.',
  },
};

final List<Map<String, dynamic>> kExpressionEvalTools = [
  _tool(
    kExpressionTool,
    'Classify the emotion into exactly one standard expression label.',
    _expressionFields,
    const ['label'],
  ),
];

final Map<String, Map<String, dynamic>> _castDetectFields = {
  'name': _strField(
    'The recurring named character\'s proper name. OMIT this field entirely '
    'when there is no such character.',
  ),
  'descriptor': _strField('A short phrase describing who they are.'),
};

final List<Map<String, dynamic>> kCastDetectEvalTools = [
  _tool(
    kCastDetectTool,
    'Report a newly-introduced recurring named side character, or call with '
    'no name when there is none.',
    _castDetectFields,
    const [],
  ),
];

final Map<String, Map<String, dynamic>> kWithUserFields = {
  'with_user': {
    'type': 'boolean',
    'description':
        'True ONLY when the character and the user are physically in the '
        'same place right now. Phone / their own home / another room = false.',
  },
};

final List<Map<String, dynamic>> kWithUserEvalTools = [
  _tool(
    kWithUserToolName,
    'Report whether the character is physically with the user.',
    kWithUserFields,
    const ['with_user'],
  ),
];

final List<Map<String, dynamic>> kInSceneEvalTools = [
  _tool(
    kWithUserToolName,
    'Report whether the character is still in the scene with the cast.',
    {
      'with_user': {
        'type': 'boolean',
        'description':
            'True when the character is still in the scene, in the same '
            'place as the rest of the cast. False only when they have left '
            'it (home, work, another room, phone only).',
      },
    },
    const ['with_user'],
  ),
];

/// Regular-group twin of [kWithUserEvalTools]: same function and field. The
/// user is in the shared scene even when they have been silent for the last
/// few Next turns, so the anchor is the scene, not "did the user just speak".
final List<Map<String, dynamic>> kGroupWithUserEvalTools = [
  _tool(
    kWithUserToolName,
    'Report whether the character is still in the scene with the cast and '
    'the user.',
    {
      'with_user': {
        'type': 'boolean',
        'description':
            'True when the character is still in the scene, in the same '
            'place as the rest of the cast and the user. The user may not '
            'have spoken this turn. False only when they have left it (home, '
            'work, another room, phone only).',
      },
    },
    const ['with_user'],
  ),
];

/// Quiet-pulse twin of [kGroupWithUserEvalTools]: the member is Away, and
/// the only question is whether these lines show them back in the scene.
/// A cast-only window must stay Away; "not mentioned" is not a return.
final List<Map<String, dynamic>> kGroupPulseEvalTools = [
  _tool(
    kWithUserToolName,
    'Report whether these lines show the character has rejoined the scene.',
    {
      'with_user': {
        'type': 'boolean',
        'description':
            'True ONLY when the recent lines or last known position show '
            'the character back in the scene with the cast and the user. '
            'False when they are simply not mentioned, or the lines still '
            'show them away (home, work, another room, phone only).',
      },
    },
    const ['with_user'],
  ),
];

final Map<String, Map<String, dynamic>> kPocketsFields = {
  'inventory_ops': {
    'type': 'array',
    'items': {'type': 'object'},
    'description': 'Every change this reply made to worn/carried items.',
  },
};

final Map<String, Map<String, dynamic>> kCastFeelingsFields = {
  'feelings': {
    'type': 'array',
    'items': {'type': 'object'},
    'description':
        'One {"name", "delta"} per character whose relationship with the '
        'speaker this reply moved; delta is an int from -4 to 4.',
  },
};

final List<Map<String, dynamic>> kCastFeelingsEvalTools = [
  _tool(
    kCastFeelingsToolName,
    'Report how the reply changed the speaker\'s feelings toward the other '
    'characters (empty list when it changed none).',
    kCastFeelingsFields,
    const ['feelings'],
  ),
];

final Map<String, Map<String, Map<String, dynamic>>> realismToolFieldsByTool = {
  kRelationshipTool: _relationshipFields,
  kEmotionalTool: _emotionalFields,
  kNarrativeTool: _narrativeFields,
  kOneShotTool: {..._oneShotFields, 'today_sentence': _todaySentenceField},
  kNeedsImpactTool: _needsImpactFields,
  kSceneTimeTool: {
    ..._sceneTimeFields,
    ...kJudgedJumpFields,
    'today_sentence': _todaySentenceField,
  },
  kExpressionTool: _expressionFields,
  kCastDetectTool: _castDetectFields,
  kClimaxToolName: kClimaxFields,
  kDesireToolName: kDirectorStateToolFields,
  kPocketsToolName: kPocketsFields,
  kReplyFactsToolName: kReplyFactsFields,
  kWithUserToolName: kWithUserFields,
  kCastFeelingsToolName: kCastFeelingsFields,
  kPlaceMintTool: kPlaceMintFields,
  kSkipReaderTool: kSkipReaderFields,
  kBogeyBeatToolName: kBogeyBeatFields,
};
