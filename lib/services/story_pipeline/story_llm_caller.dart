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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/open_router_service.dart';
import 'package:front_porch_ai/services/story/story.dart';
import 'package:front_porch_ai/services/story_pipeline/story_pipeline.dart';
import 'package:front_porch_ai/services/story_stage_params.dart';

class StoryLlmCaller {
  StoryLlmCaller(this._ctx);

  final StoryPipelineContext _ctx;

  LaneHost? _activeLaneHost;

  final Set<String> _toolsRefused = {};

  _Lane _laneFor(StoryProject? project, StoryRole role, {bool escalate = false}) {
    final chat = _Lane(_ctx.llmService, hold: null, host: null);
    if (project == null || escalate) return chat;
    final wanted = switch (role) {
      StoryRole.planning => project.planningLane,
      StoryRole.prose => project.proseLane,
      StoryRole.review => project.reviewLane,
    };
    switch (wanted.lane) {
      case StoryModelLane.main:
        return chat;
      case StoryModelLane.worker:
        final worker = _ctx.lanes?.worker();
        if (worker != null && worker.isReady) {
          return _Lane(worker, hold: _ctx.lanes!.hold, host: null);
        }
        return chat;
      case StoryModelLane.host:
        final host = _ctx.lanes?.host(wanted);
        if (host == null) return chat;
        return _Lane(host.service, hold: host.hold, host: host);
    }
  }

  Future<void> _swapLaneHost(LaneHost? next) async {
    final prev = _activeLaneHost;
    if (prev != null && prev.id != next?.id) {
      await prev.restore();
    }
    _activeLaneHost = next;
  }

  Future<void> restoreLaneHosts() async {
    final prev = _activeLaneHost;
    _activeLaneHost = null;
    if (prev != null) await prev.restore();
  }

  Future<({String text, StoryRunEntry entry})> invoke(
    String prompt, {
    int maxLength = 4096,
    StoryStageParams stage = StoryStageParams.planning,
    StoryProject? project,
    StoryRole role = StoryRole.planning,
    String label = '',
    int attempt = 1,
    bool escalate = false,
    StoryToolSpec? tool,
  }) async {
    if (_ctx.stopRequested) throw StoryStoppedException();
    final lane = _laneFor(project, role, escalate: escalate);
    final service = lane.service;
    if (!service.isReady) {
      throw LlmUnavailableException(
        'The AI backend (${service.backendName}) isn\'t ready. Stories '
        'use the same AI engine as chat — start it and load a model in '
        'Settings (or set up your remote API), then try again.',
      );
    }

    final fullPrompt = 'Do NOT use <think> tags or chain-of-thought reasoning. Respond directly.\n\n$prompt';

    final params = GenerationParams(
      prompt: fullPrompt,
      maxLength: maxLength,
      temperature: stage.temperature,
      topP: stage.topP,
      minP: stage.minP,
      repeatPenalty: stage.repeatPenalty,
    );

    _ctx.streamingText = '';
    _ctx.tokenCount = 0;
    _ctx.notify();

    Future<String> stream() async {
      final buffer = StringBuffer();
      int notifyCounter = 0;
      await for (final token in service.generateStream(params)) {
        buffer.write(token);
        _ctx.streamingText = buffer.toString();
        _ctx.tokenCount++;
        notifyCounter++;
        if (notifyCounter >= 3) {
          notifyCounter = 0;
          _ctx.notify();
        }
      }
      return buffer.toString();
    }

    final started = DateTime.now();
    String text;
    var viaTool = false;
    try {
      await _swapLaneHost(lane.host);
      final hold = lane.hold;
      final toolText = tool == null || !_toolsWelcome(service)
          ? null
          : await (hold == null
                ? _callTool(service, params, tool)
                : hold<String?>(() => _callTool(service, params, tool)));
      if (toolText != null) {
        text = toolText;
        viaTool = true;
      } else {
        text = hold == null ? await stream() : await hold<String>(stream);
      }
    } catch (e) {
      if (_ctx.stopRequested) throw StoryStoppedException();
      if (looksLikeBackendUnreachable(e)) {
        throw LlmUnavailableException(
          'Couldn\'t reach the AI backend (${service.backendName}) — '
          'nothing answered at its address, or it stopped responding '
          'mid-generation. Make sure the engine is running with a model '
          'loaded (stories use the same AI backend as chat), then try again.',
        );
      }
      rethrow;
    }
    if (_ctx.stopRequested) throw StoryStoppedException();
    _ctx.streamingText = text;
    _ctx.notify();
    return (
      text: text,
      entry: StoryRunEntry(
        at: started,
        stage: label,
        role: role.name,
        backend: service.backendName,
        model: service is OpenRouterService ? service.modelName : '',
        attempt: attempt,
        millis: DateTime.now().difference(started).inMilliseconds,
        tokens: _ctx.tokenCount,
        prompt: prompt,
        response: text,
        note: viaTool ? 'tool call' : '',
      ),
    );
  }

  Future<String?> _callTool(LLMService service, GenerationParams params, StoryToolSpec tool) async {
    final resp = await service.generateWithTools(
      GenerationParams(
        prompt: params.prompt,
        maxLength: params.maxLength,
        temperature: params.temperature,
        topP: params.topP,
        minP: params.minP,
        repeatPenalty: params.repeatPenalty,
        toolChoice: tool.name,
      ),
      StoryTools.definitions,
    );
    if (resp == null) {
      _toolsRefused.add(_serviceIdentity(service));
      return null;
    }
    final call = resp.calls.where((c) => c.name == tool.name).firstOrNull;
    if (call == null) {
      final text = resp.text.trim();
      if (text.isNotEmpty && StoryXml.has(text, 'response')) {
        _ctx.tokenCount = resp.completionTokens ?? _ctx.tokenCount;
        return text;
      }
      return null;
    }
    _ctx.tokenCount = resp.completionTokens ?? _ctx.tokenCount;
    final text = StoryTools.toTags(tool, call.arguments);
    _ctx.streamingText = text;
    _ctx.notify();
    return text;
  }

  bool _toolsWelcome(LLMService service) => !_toolsRefused.contains(_serviceIdentity(service));

  String _serviceIdentity(LLMService service) =>
      '${service.backendName}|${service.runtimeType}|${identityHashCode(service)}';

  Future<void> log(StoryProject? project, StoryRunEntry entry) async {
    final id = project?.dbId;
    if (id != null) await _ctx.store.add(id, entry);
  }

  Future<String> callLLM(
    String prompt, {
    int maxLength = 4096,
    StoryStageParams stage = StoryStageParams.planning,
    StoryProject? project,
    StoryRole role = StoryRole.planning,
    String label = '',
    StoryToolSpec? tool,
  }) async {
    final result = await invoke(
      prompt,
      maxLength: maxLength,
      stage: stage,
      project: project,
      role: role,
      label: label,
      tool: tool,
    );
    await log(project, result.entry);
    return result.text;
  }
}

class _Lane {
  const _Lane(this.service, {required this.hold, required this.host});
  final LLMService service;
  final Future<T> Function<T>(Future<T> Function() work)? hold;
  final LaneHost? host;
}
