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

import 'dart:async';

import 'package:front_porch_ai/services/waifu/waifu_model_route.dart';

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';

WaifuStore? waifuStoreForContext(BuildContext context, {WaifuStore? injected}) {
  if (injected != null) return injected;
  try {
    final storage = Provider.of<StorageService>(context, listen: false);
    final root = storage.rootPath;
    if (root == null || root.isEmpty) return null;
    return WaifuStore(waifuStoreDirectory(root));
  } on ProviderNotFoundException {
    return null;
  }
}

int waifuIdleRequestTokens(WaifuSession session, {int mcpToolCount = 0}) {
  final sys = session.mode == WaifuMode.plan
      ? buildWaifuPlanAgentPrompt(
          session.coworker,
          pathMode: session.pathMode,
          interaction: session.interaction,
        )
      : buildWaifuOpenCodeAgentPrompt(
          session.coworker,
          pathMode: session.pathMode,
          interaction: session.interaction,
        );
  final speech = [
    for (final m in session.transcript)
      if (m.kind != WaifuMsgKind.stage) m.text,
  ].join('\n');
  return waifuOpenCodePromptEstimate(
    systemPrompt: '$sys\n${waifuTurnVoice(session)}',
    speech: speech,
    mcpToolCount: mcpToolCount,
  );
}

WaifuHarness? waifuBindSessionHarness({
  required WaifuSession session,
  LLMProvider? provider,
  ModelManager? models,
  StorageService? storage,
  OpenCodeManager? manager,
  WaifuStore? store,
  void Function()? onChanged,
  WaifuAskFn? onAsk,
  WaifuQuestionFn? onQuestion,
  FutureOr<Map<String, dynamic>> Function()? mcpConfigOf,
  Directory? Function()? skillsDirOf,
}) {
  OpenCodePorchBackend? backend;
  OpenCodePorchBackend? Function()? backendOf;
  if (provider != null) {
    backendOf = () {
      try {
        return openCodeBackendFromProvider(provider.activeService);
      } on StateError catch (e) {
        debugPrint('[Waifu] No OpenCode backend for this model: $e');
        return null;
      }
    };
    backend = backendOf();
  }
  if (manager == null && backend == null) return null;
  final route = provider == null
      ? null
      : WaifuModelRoute(
          session,
          provider,
          storage,
          () => models?.models.map((m) => m.path) ?? const <String>[],
        );
  late final WaifuHarness harness;
  return harness = WaifuHarness(
    session: session,
    manager: manager,
    backend: backend,
    backendOf: backendOf,
    keepLoaded: route == null
        ? null
        : (turn) => route.run(turn, (status) {
            session.modelStatus = status;
            harness.onChanged?.call();
          }),
    store: store,
    onChanged: onChanged,
    onAsk: onAsk,
    onQuestion: onQuestion,
    mcpConfigOf: mcpConfigOf,
    skillsDirOf: skillsDirOf,
    remoteKeyFor: storage == null
        ? null
        : (url) => storage.backendSettings.remoteApiKeyFor(url),
  );
}
