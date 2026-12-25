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

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/opencode/opencode_paths.dart';
import 'package:front_porch_ai/services/opencode/opencode_history_plugin.dart';

const kOpenCodeCompatibleNpm = '@ai-sdk/openai-compatible';

const kOpenCodePorchProvider = 'porch';
const kOpenCodePorchModelSlot = 'current';

String historyPluginPath(OpenCodeCloset closet) =>
    p.join(closet.configDir, 'waifu-history.js');

/// A provider declaration beyond the shared "porch" backend: one per remote
/// backend a teammate routed their coding turns to. Merged into the config's
/// provider map so a per-turn model override can resolve it.
class OpenCodeExtraProvider {
  const OpenCodeExtraProvider({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.apiKey,
    required this.models,
  });

  final String id;
  final String name;
  final String baseUrl;
  final String apiKey;
  final List<String> models;
}

Future<void> writeHistoryPlugin(
  OpenCodeCloset closet, {
  required bool preserveThinking,
  bool chatty = false,
}) async {
  await closet.ensureLayout();
  await File(historyPluginPath(closet)).writeAsString(
    waifuHistoryPlugin(preserveThinking: preserveThinking, chatty: chatty),
  );
  // Earlier builds auto-loaded a second, tool-less voice turn on every idle.
  for (final dir in [closet.configDir, p.join(closet.configDir, 'plugins')]) {
    final stale = File(p.join(dir, 'waifu-voice.js'));
    if (await stale.exists()) await stale.delete();
  }
}

Map<String, dynamic> buildOpenCodeConfigMap({
  required String agentPrompt,
  required String baseUrl,
  required String apiKey,
  required String modelId,
  required Map<String, dynamic> permission,
  String defaultAgent = 'waifu',
  Map<String, dynamic>? mcp,
  Map<String, dynamic>? skills,
  required int contextBudget,
  int? outputLimit,
  String? pluginPath,
  String? planPrompt,
  Map<String, dynamic>? planPermission,
  List<OpenCodeExtraProvider> extraProviders = const [],
}) {
  final slot = modelId.isEmpty ? kOpenCodePorchModelSlot : modelId;
  final context = contextBudget > 1 ? contextBudget : 8192;
  final output = (outputLimit ?? 4096).clamp(1, context ~/ 4);
  final porchModel = '$kOpenCodePorchProvider/$slot';
  return {
    '\$schema': 'https://opencode.ai/config.json',
    'autoupdate': false,
    'share': 'disabled',
    'plugin': [if (pluginPath != null && pluginPath.isNotEmpty) pluginPath],
    'default_agent': defaultAgent,
    'model': porchModel,
    'enabled_providers': [
      kOpenCodePorchProvider,
      for (final e in extraProviders) e.id,
    ],
    'provider': {
      kOpenCodePorchProvider: {
        'npm': kOpenCodeCompatibleNpm,
        'name': 'Front Porch',
        'options': {'baseURL': baseUrl, 'apiKey': apiKey, 'includeUsage': true},
        'models': {
          slot: {
            'id': slot,
            'name': slot,
            'tool_call': true,
            'limit': {'context': context, 'output': output},
          },
        },
      },
      for (final e in extraProviders)
        e.id: {
          'npm': kOpenCodeCompatibleNpm,
          'name': e.name,
          'options': {
            'baseURL': e.baseUrl,
            'apiKey': e.apiKey,
            'includeUsage': true,
          },
          'models': {
            for (final m in e.models)
              m: {
                'id': m,
                'name': m,
                'tool_call': true,
                'limit': {'context': context, 'output': output},
              },
          },
        },
    },
    'agent': {
      'waifu': {
        'description': 'Sit-down coworker',
        'mode': 'primary',
        'model': porchModel,
        'prompt': agentPrompt,
        'permission': permission,
      },
      'plan': {
        'description': 'Read-only planning',
        'mode': 'primary',
        'model': porchModel,
        'prompt': planPrompt ?? agentPrompt,
        'permission': planPermission ?? permission,
      },
    },
    'permission': permission,
    if (mcp != null && mcp.isNotEmpty) 'mcp': mcp,
    if (skills != null && skills.isNotEmpty) 'skills': skills,
  };
}

Future<void> writeOpenCodeConfigFile(
  OpenCodeCloset closet,
  Map<String, dynamic> config,
) async {
  await closet.ensureLayout();
  await File(closet.configFilePath)
      .writeAsString(const JsonEncoder.withIndent('  ').convert(config));
}

Map<String, dynamic> openCodePermissionMap({
  required bool folderJail,
  required bool yolo,
}) {
  final askOrAllow = yolo ? 'allow' : 'ask';
  return {
    // Reading and planning never touch the project, so they never ask.
    'read': 'allow',
    'glob': 'allow',
    'grep': 'allow',
    'list': 'allow',
    'todowrite': 'allow',
    'skill': 'allow',
    'edit': askOrAllow,
    'bash': {
      '*': askOrAllow,
      for (final pattern in kOpenCodeBashDeny) pattern: 'deny',
    },
    'external_directory': folderJail ? 'deny' : askOrAllow,
  };
}

const kOpenCodeBashDeny = [
  'rm -rf *',
  'rm -fr *',
  'rm -r -f *',
  'sudo *',
  'git push --force*',
  'git push -f*',
  'git reset --hard*',
  'git clean -f*',
];

Map<String, dynamic> openCodePlanPermissionMap({required bool folderJail}) {
  return {
    'read': 'allow',
    'glob': 'allow',
    'grep': 'allow',
    'list': 'allow',
    'todowrite': 'allow',
    'skill': 'allow',
    'edit': 'deny',
    'bash': 'deny',
    'task': 'deny',
    'external_directory': folderJail ? 'deny' : 'ask',
  };
}
