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

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/waifu/waifu_coworker_prompt.dart';
import 'package:front_porch_ai/services/waifu/waifu_jail.dart';
import 'package:front_porch_ai/services/waifu/waifu_member_model.dart';
import 'package:front_porch_ai/services/waifu/waifu_sit_down.dart';
import 'package:front_porch_ai/services/waifu/waifu_session.dart';
import 'package:front_porch_ai/services/waifu/waifu_skills.dart';

class OpenCodePorchBackend {
  const OpenCodePorchBackend({
    required this.baseUrl,
    required this.apiKey,
    required this.modelId,
  });

  final String baseUrl;
  final String apiKey;
  final String modelId;
}

bool openCodeBackendSame(OpenCodePorchBackend a, OpenCodePorchBackend b) =>
    a.baseUrl == b.baseUrl && a.apiKey == b.apiKey && a.modelId == b.modelId;

OpenCodePorchBackend openCodeBackendFromProvider(LLMService svc) {
  if (svc is OpenRouterService) {
    return OpenCodePorchBackend(
      baseUrl: svc.apiUrl,
      apiKey: svc.apiKey.isEmpty ? 'x' : svc.apiKey,
      modelId: svc.modelName.isEmpty ? 'current' : svc.modelName,
    );
  }
  if (svc is KoboldService) {
    var url = svc.baseUrl;
    if (!url.endsWith('/v1')) url = '$url/v1';
    return OpenCodePorchBackend(baseUrl: url, apiKey: 'x', modelId: 'local');
  }
  throw StateError('No OpenAI-compatible backend for OpenCode');
}

String openCodeAgentForMode(WaifuMode mode) =>
    mode == WaifuMode.plan ? 'plan' : 'waifu';

List<Map<String, dynamic>> openCodePromptParts({
  required String text,
  Uint8List? imagePng,
}) {
  return [
    {'type': 'text', 'text': text},
    if (imagePng != null)
      {
        'type': 'file',
        'mime': 'image/png',
        'filename': 'photo.png',
        'url': 'data:image/png;base64,${base64Encode(imagePng)}',
      },
  ];
}

Future<void> writeWaifuOpenCodeConfig({
  required OpenCodeCloset closet,
  required CharacterCard coworker,
  required OpenCodePorchBackend backend,
  required WaifuPathMode pathMode,
  required WaifuMode mode,
  Map<String, dynamic>? mcp,
  WaifuInteraction interaction = WaifuInteraction.pair,
  int contextBudget = 8192,
  int? outputLimit,
  bool preserveThinking = false,
  Directory? skillsDir,
  List<WaifuTeamProvider> teamProviders = const [],
}) async {
  await writeHistoryPlugin(
    closet,
    preserveThinking: preserveThinking,
    chatty: interaction == WaifuInteraction.chatty,
  );
  return writeOpenCodeConfigFile(
    closet,
    buildWaifuOpenCodeConfigMap(
      closet: closet,
      coworker: coworker,
      backend: backend,
      pathMode: pathMode,
      mode: mode,
      mcp: mcp,
      interaction: interaction,
      contextBudget: contextBudget,
      outputLimit: outputLimit,
      skillsDir: skillsDir,
      teamProviders: teamProviders,
    ),
  );
}

Map<String, dynamic> buildWaifuOpenCodeConfigMap({
  required OpenCodeCloset closet,
  required CharacterCard coworker,
  required OpenCodePorchBackend backend,
  required WaifuPathMode pathMode,
  required WaifuMode mode,
  Map<String, dynamic>? mcp,
  WaifuInteraction interaction = WaifuInteraction.pair,
  int contextBudget = 8192,
  int? outputLimit,
  Directory? skillsDir,
  List<WaifuTeamProvider> teamProviders = const [],
}) {
  final jailed = pathMode == WaifuPathMode.folderJail;
  final config = buildOpenCodeConfigMap(
    agentPrompt: buildWaifuOpenCodeAgentPrompt(
      coworker,
      pathMode: pathMode,
      interaction: interaction,
    ),
    planPrompt: buildWaifuPlanAgentPrompt(
      coworker,
      pathMode: pathMode,
      interaction: interaction,
    ),
    contextBudget: contextBudget,
    outputLimit: outputLimit,
    pluginPath: Uri.file(historyPluginPath(closet)).toString(),
    baseUrl: backend.baseUrl,
    apiKey: backend.apiKey,
    modelId: backend.modelId,
    permission: openCodePermissionMap(folderJail: jailed, yolo: false),
    planPermission: openCodePlanPermissionMap(folderJail: jailed),
    defaultAgent: openCodeAgentForMode(mode),
    mcp: mcp,
    skills: skillsDir == null ? null : openCodeSkillsConfig(skillsDir),
    extraProviders: [
      for (final t in teamProviders)
        OpenCodeExtraProvider(
          id: t.id,
          name: t.name,
          baseUrl: t.baseUrl,
          apiKey: t.apiKey,
          models: t.models,
        ),
    ],
  );
  // Custom OpenCode agents default to denying questions. Enable the dialog
  // only for interactive speakers, leaving the global and report rules alone.
  for (final agent in ['waifu', 'plan']) {
    final settings = config['agent'][agent] as Map<String, dynamic>;
    settings['permission'] = <String, dynamic>{
      ...settings['permission'] as Map<String, dynamic>,
      'question': 'allow',
    };
  }
  // A silent tool turn may need one closing line. Never replay the task.
  config['agent']['waifu-report'] = <String, Object>{
    'description': 'Describe completed work without taking actions',
    'mode': 'primary',
    'model': config['agent']['waifu']['model'],
    'prompt': buildWaifuCardPersona(coworker),
    'permission': {'*': 'deny'},
  };
  return config;
}

Future<OpenCodeSessionInfo> waifuOpenCodeSitDown({
  required OpenCodeManager manager,
  required OpenCodeClient Function(Uri base, String directory) clientOf,
  required CharacterCard coworker,
  required String folderRoot,
  required WaifuPathMode pathMode,
  required WaifuMode mode,
  required OpenCodePorchBackend backend,
  Map<String, dynamic>? mcp,
  WaifuInteraction interaction = WaifuInteraction.pair,
  int contextBudget = 8192,
  int? outputLimit,
  bool preserveThinking = false,
  Directory? skillsDir,
  String? resumeSessionId,
  List<WaifuTeamProvider> teamProviders = const [],
}) async {
  await writeWaifuOpenCodeConfig(
    closet: manager.closet,
    coworker: coworker,
    backend: backend,
    pathMode: pathMode,
    mode: mode,
    mcp: mcp,
    interaction: interaction,
    contextBudget: contextBudget,
    outputLimit: outputLimit,
    preserveThinking: preserveThinking,
    skillsDir: skillsDir,
    teamProviders: teamProviders,
  );
  await manager.stop();
  await manager.start(workingDirectory: folderRoot);
  final client = clientOf(manager.baseUri, folderRoot);
  final resume = resumeSessionId;
  if (resume != null && resume.isNotEmpty) {
    try {
      final known = await client.getSession(resume);
      if (known != null) return known;
    } catch (e) {
      debugPrint('[waifu] could not resume OpenCode session $resume: $e');
    }
  }
  return client.createSession(
    title: coworker.name,
    agent: openCodeAgentForMode(mode),
  );
}

String? waifuTurnStartAssistantId(List<OpenCodeMessageInfo> messages) {
  String? start;
  for (final m in messages.reversed) {
    if (m.role == 'assistant' && m.agent != 'voice') {
      start = m.id;
    } else if (start != null) {
      break;
    }
  }
  return start;
}
