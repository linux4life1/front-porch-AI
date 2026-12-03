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

import 'package:front_porch_ai/services/capability/vision_support_resolver.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/open_router_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/worker_backend.dart';
import 'package:front_porch_ai/utils/utils.dart';

typedef StructuredEvalFire =
    Future<String?> Function({
      required String debugLabel,
      required List<Map<String, dynamic>> tools,
      required String Function({required bool toolsMode}) buildPrompt,
    });

class EvalTransport {
  EvalTransport(this._g);

  final RealismGraph _g;

  final ToolTransportProbe probe = ToolTransportProbe();

  final LocalModelKeys _modelKeys = LocalModelKeys();

  StorageService get _storageService => _g.deps.services.storage;
  KoboldService get _koboldService => _g.deps.services.kobold;
  LLMProvider? get _llmProvider => _g.deps.services.llmProvider();

  StructuredEvalFire structured(String toolChoice, String label) =>
      ({required debugLabel, required tools, required buildPrompt}) => fireStructuredEval(
        probe: probe,
        backendIdentity: backendIdentity,
        debugLabel: debugLabel,
        tools: tools,
        buildPrompt: buildPrompt,
        callToText: (resp) => realismToolCallToJson(toolChoice, resp.calls),
        fireToolEval: fireToolEval,
        toolChoice: toolChoice,
        getPreferTextEvals: () => _storageService.realismSettings.preferTextEvals,
        fireTextEval: (p, {onChunk}) =>
            _g.transport.fireLLMEval(p, repeatPenalty: kScalarEvalRepeatPenalty, label: label),
      );

  Future<String?> fireLLMEval(
    String prompt, {
    void Function(String)? onChunk,
    double repeatPenalty = 1.15,
    String label = 'eval',
    bool salvageReasoning = true,
    int? maxLength,
    Duration? wallClockTimeout,
    bool abortClientOnStop = false,
    bool Function(String accumulated)? stopWhen,
    void Function()? onGuardAbort,
  }) => _g.lanes.withWorkerLane(
    () => _g.llmEvalEngine.fireLLMEval(
      prompt,
      onChunk: onChunk,
      repeatPenalty: repeatPenalty,
      label: label,
      salvageReasoning: salvageReasoning,
      maxLength: maxLength,
      wallClockTimeout: wallClockTimeout,
      abortClientOnStop: abortClientOnStop,
      stopWhen: stopWhen,
      onGuardAbort: onGuardAbort,
    ),
  );

  Future<LlmToolResponse?> fireToolEval(ToolEvalSpec spec) async {
    var reached = false;
    try {
      return await _g.lanes.withWorkerLane(() {
        reached = true;
        return fireToolEvalUnheld(spec);
      });
    } catch (e) {
      if (reached || isToolTransportFailure(e)) rethrow;
      throw LlmToolTransportException('$e');
    }
  }

  Future<LlmToolResponse?> fireToolEvalUnheld(ToolEvalSpec spec, {LLMService? via, String? identity}) async {
    final service = via ?? _g.lanes.sideLane;
    final id = identity ?? backendIdentity;
    final trafficWatch = Stopwatch()..start();
    void recordTraffic(LlmToolResponse? resp) => EvalTraffic.current.record(
      label: spec.toolChoice ?? 'tool',
      lane: 'tools',
      promptChars: spec.prompt.length,
      outputChars: resp == null ? 0 : resp.text.length + resp.calls.fold(0, (a, c) => a + c.arguments.length * 16),
      ms: trafficWatch.elapsedMilliseconds,
    );
    final named = spec.toolChoice != null && spec.toolChoice!.isNotEmpty;
    final timeout = named || spec.maxLength > kScalarToolMaxTokens ? kEvalToolCallTimeout : kEvalStreamChunkTimeout;
    try {
      final evalCall = service is OpenRouterService ? service.generateStructuredJson : service.generateWithTools;
      final resp = await evalCall(
        GenerationParams(
          prompt: spec.prompt,
          maxLength: spec.maxLength,
          temperature: 0.1,
          repeatPenalty: spec.repeatPenalty,
          topP: 0.5,
          xtcProbability: 0.0,
          reasoningEnabled: false,
          reasoningMaxTokens: 0,
          salvageReasoning: true,
          stopSequences: const [],
          toolChoice: spec.toolChoice,
          onChunk: spec.onChunk,
          cancel: spec.cancel,
          backendIdentity: id,
          stillWantTools: () => probe.shouldPostAfterIdle(id),
        ),
        spec.tools,
      ).timeout(timeout);
      recordTraffic(resp);
      return resp;
    } on TimeoutException {
      if (service is KoboldService) service.abortGeneration();
      recordTraffic(null);
      rethrow;
    }
  }

  String get backendIdentity {
    if (_g.lanes.workerLaneActive) {
      final worker = _g.lanes.testWorker();
      if (worker != null) {
        final url = worker is LlmApiEndpoint ? (worker as LlmApiEndpoint).apiUrl : '';
        return workerEvalIdentityFor(
          backendName: worker.backendName,
          remoteApiUrl: url,
          remoteModelName: 'test-worker',
          modelPath: null,
        );
      }
      final provider = _llmProvider;
      if (provider == null) return '';
      return provider.workerEvalIdentityNamed(modelKey: _workerNamedByEngine ? _localModelKeyNow : null);
    }
    return mouthIdentity();
  }

  String mouthIdentity({String remoteModel = ''}) {
    final service = _g.lanes.mouth;
    final remoteApiUrl = service is LlmApiEndpoint
        ? (service as LlmApiEndpoint).apiUrl
        : (_g.lanes.testMouth() != null && !_g.lanes.testIsLocal() ? _storageService.backendSettings.remoteApiUrl : '');
    final local = _g.lanes.mouthIsLocal;
    return evalBackendIdentityFor(
      backendName: service.backendName,
      remoteApiUrl: remoteApiUrl,
      remoteModelName: local
          ? ''
          : (remoteModel.isNotEmpty ? remoteModel : _storageService.backendSettings.remoteModelName),
      modelPath: local ? _localModelKeyNow : null,
    );
  }

  String? get localModelPath {
    final kobold = _koboldService;
    if (!kobold.isProcessRunning) {
      return _storageService.backendSettings.lastUsedModelPath;
    }
    return kobold.answeringModelPath ?? (kobold.modelReady ? null : kobold.loadedModelPath);
  }

  String get _localModelKeyNow {
    final kobold = _koboldService;
    final path = localModelPath;
    if (path == null || path.isEmpty) {
      return kobold.isProcessRunning ? unknownLocalModelKey(kobold.loadGeneration) : '';
    }
    return _modelKeys.of(path, stamp: kobold.residentGeneration);
  }

  bool get _workerNamedByEngine {
    final provider = _llmProvider;
    return _g.lanes.workerLaneActive &&
        _g.lanes.testWorker() == null &&
        provider != null &&
        provider.workerBackend == BackendType.kobold &&
        !provider.workerGpuSwapAvailable;
  }

  bool get localModelUnknown =>
      (_g.lanes.workerLaneActive ? _workerNamedByEngine : _g.lanes.mouthIsLocal) &&
      _koboldService.isProcessRunning &&
      (localModelPath ?? '').isEmpty;

  void wireToolVerdicts() {
    probe
      ..store = _storageService.toolVerdictSettings
      ..stampFor = (identity) => toolVerdictStamp(
        engineVersion: _identityIsLocalEngine(identity) ? _llmProvider?.backendManager.localVersion : null,
      );
  }

  bool _identityIsLocalEngine(String identity) =>
      identity.startsWith('worker|') ? _llmProvider?.workerBackend == BackendType.kobold : _g.lanes.mouthIsLocal;

  ToolCallSupport get toolCallSupport => _g.toolSupportTester.current;
  bool get isTestingToolSupport => _g.toolSupportTester.isTesting;

  Future<void> testToolCalling() => _g.toolSupportTester.test(force: true);

  bool get toolCallingPaused => probe.isPausedUntilPing(backendIdentity);

  Map<String, dynamic> get toolSupportJson => {
    'state': toolCallSupport.name,
    'testing': isTestingToolSupport,
    'preferText': _storageService.realismSettings.preferTextEvals,
    'paused': toolCallingPaused,
    'checked': _g.toolSupportTester.checkedThisRun,
    'saved': probe.isKept(backendIdentity),
  };
}

extension RealismTransportWiring on RealismGraph {
  EvalTransport buildTransport() => EvalTransport(this);

  ToolSupportTester buildToolSupportTester() {
    final storage = deps.services.storage;
    LLMProvider? provider() => deps.services.llmProvider();
    return ToolSupportTester(
      probe: transport.probe,
      fireToolEval: transport.fireToolEval,
      getBackendIdentity: () => transport.backendIdentity,
      isBackendReady: () => lanes.sideLane.isReady,
      modelKnown: () => !transport.localModelUnknown,
      isBusy: () => deps.doors.turn().progress.isGenerating || (provider()?.gpuSwapBusy ?? false),
      workerLaneReadyForPing: () => provider()?.workerLaneReadyForAutoPing ?? true,
      onNotify: deps.notify,
      onForcedRetest: deps.services.kobold.toolCrashGuard.clear,
      fetchMetadataToolVerdict: () async {
        final workerOn = provider()?.workerService != null;
        final type = workerOn ? provider()!.workerBackend : provider()?.activeBackend;
        if (type != BackendType.openRouter) return null;
        final url = workerOn
            ? resolvedLaneApiUrl(storage.workerBackendType, storage.workerRemoteApiUrl)
            : storage.backendSettings.remoteApiUrl;
        final model = workerOn ? storage.workerRemoteModelName : storage.backendSettings.remoteModelName;
        final caps = await VisionSupportResolver.instance.capabilitiesForRemote(
          apiUrl: url,
          apiKey: storage.remoteApiKeyFor(url),
          modelName: model,
        );
        return caps?.toolCalling;
      },
    );
  }
}
