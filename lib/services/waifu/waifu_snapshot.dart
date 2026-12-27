// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';

import 'waifu_session.dart';

Map<String, dynamic> waifuCoworkerSnapshot(CharacterCard c) => {
  'name': c.name,
  if (c.isLite) 'lite': true,
  'personality': c.personality,
  'description': c.description,
  'systemPrompt': c.systemPrompt,
  'mesExample': c.mesExample,
  if (c.mesExample.trim().isEmpty && c.firstMessage.isNotEmpty) 'firstMessage': String.fromCharCodes(c.firstMessage.runes.take(1600)),
  if (c.isBotCard) ...{'botScope': c.scenario, 'botBehaviorInstructions': c.behaviorInstructions},
  if (c.imagePath != null) 'imagePath': c.imagePath,
  if (c.dbId != null) 'dbId': c.dbId,
};

Map<String, dynamic> waifuSessionSnapshot(WaifuSession session) => {
  'title': session.title,
  'folderRoot': session.folderRoot,
  'mode': session.mode.name,
  'pathMode': session.pathMode.name,
  'honestyAccepted': true,
  'mcpOptIn': session.mcpOptIn,
  'interaction': session.interaction.name,
  'teamDynamics': session.dynamics.toJson(),
  'teamProgress': session.dynamics.progressToJson(),
  'teamMemories': session.dynamics.memoriesToJson(),
  'preserveThinking': session.preserveThinking,
  'openCodeSessionId': ?session.openCodeSessionId,
  'toolsSupported': session.toolsSupported,
  'autoLearn': session.autoLearn,
  'approvedJobs': session.approvals.save(),
  'lessons': [for (final l in session.lessons) l.toJson()],
  'showTokenCounts': session.showTokenCounts,
  'tokensUsed': session.tokensUsed,
  'contextBudget': session.contextBudget,
  'tokensFromApi': session.tokensFromApi,
  'compactPasses': session.compactPasses,
  'themeOverrides': session.themeOverrides.toJson(),
  if (session.genSettings.hasOverrides) 'genSettings': session.genSettings.toJson(),
  'coworker': waifuCoworkerSnapshot(session.member(0)),
  'teamSettings': session.teamSettings,
  'members': [for (var i = 1; i < session.memberCount; i++) waifuCoworkerSnapshot(session.member(i))],
  'activeMember': session.activeMember,
  'twilight': session.twilight,
  'rain': session.rain,
  'glassBlur': session.glassBlur,
  'glassOpacity': session.glassOpacity,
  'tasks': [
    for (final t in session.tasks)
      {
        'title': t.title,
        'owner': t.owner,
        'lane': t.lane.name,
        'reviewer': ?t.reviewer,
        if (t.reviewCredited) 'reviewCredited': true,
        if (t.turns.isNotEmpty) 'turns': t.turns.map((turn) => turn.toJson()).toList(),
      },
  ],
  'transcript': [
    for (final m in session.transcript)
      {
        'kind': m.kind.name,
        if (m.speaker != 0) 'speaker': m.speaker,
        'isUser': m.isUser,
        'text': m.text,
        if (m.reasoning.isNotEmpty) 'reasoning': m.reasoning,
        if (m.imagePath != null) 'imagePath': m.imagePath,
        if (m.hidden) 'hidden': true,
        if (m.toolName != null) 'toolName': m.toolName,
        if (m.toolOk != null) 'toolOk': m.toolOk,
        if (m.toolPath != null) 'toolPath': m.toolPath,
        if (m.toolCallId != null) 'toolCallId': m.toolCallId,
        if (m.toolArgs != null) 'toolArgs': m.toolArgs,
        if (m.detail != null) 'detail': m.detail,
      },
  ],
};
