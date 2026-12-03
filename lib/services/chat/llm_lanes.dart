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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/chat/doors/realism/eval_transport.dart';
import 'package:front_porch_ai/services/chat/pass_support.dart';
import 'package:front_porch_ai/services/chat/tool_eval_spec.dart';
import 'package:front_porch_ai/services/chat/tool_support_tester.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/worker_backend.dart';

class LlmLanes {
  LlmLanes({
    required KoboldService Function() kobold,
    required this.provider,
    required this.testMouth,
    required this.testWorker,
    required this.testIsLocal,
    required this.isGenerating,
    required this.transport,
    required this.notify,
  }) : _kobold = kobold;

  final KoboldService Function() _kobold;
  final LLMProvider? Function() provider;

  final LLMService? Function() testMouth;
  final LLMService? Function() testWorker;
  final bool Function() testIsLocal;

  final bool Function() isGenerating;

  final EvalTransport Function() transport;
  final void Function() notify;

  KoboldService get _koboldService => _kobold();

  LLMService get mouth => testMouth() ?? provider()?.activeService ?? _koboldService;

  LLMService get sideLane => testWorker() ?? testMouth() ?? provider()?.sideLaneService ?? _koboldService;

  bool get mouthIsLocal => testMouth() != null ? testIsLocal() : (provider()?.isLocal ?? true);

  bool get mouthModelIsLocal => testMouth() != null ? testIsLocal() : (provider()?.modelIsLocal ?? true);

  bool get evalModelIsLocal {
    if (!workerLaneActive) return mouthModelIsLocal;
    final worker = testWorker();
    if (worker == null) return provider()?.workerModelIsLocal ?? true;
    return evalLaneIsHomeNetwork(
      worker is KoboldService ? 'kobold' : 'openRouter',
      worker is LlmApiEndpoint ? (worker as LlmApiEndpoint).apiUrl : '',
    );
  }

  bool get sideLaneIsKobold {
    if (testWorker() != null) return false;
    if (testMouth() != null) return testIsLocal();
    return provider()?.sideLaneIsKobold ?? false;
  }

  bool get workerLaneActive => testWorker() != null || (testMouth() == null && (provider()?.workerService != null));

  Stream<String> mouthGenerateStream(GenerationParams params) async* {
    final p = provider();
    if (p != null) await p.waitForWorkerLaneIdle(pinSpeech: true);
    try {
      yield* mouth.generateStream(params);
    } finally {
      p?.endMouthSpeech();
    }
  }

  Future<T> withWorkerLane<T>(Future<T> Function() work) {
    if (testWorker() != null) return work();
    final p = provider();
    if (p == null || p.workerService == null) return work();
    return p.withWorkerLane(work);
  }

  Future<void> openWorkerLane() {
    if (testWorker() != null) return Future<void>.value();
    final p = provider();
    if (p == null || p.workerService == null) return Future<void>.value();
    return p.openWorkerLane();
  }

  Future<void> closeWorkerLane() {
    if (testWorker() != null) return Future<void>.value();
    final p = provider();
    if (p == null || p.workerService == null) return Future<void>.value();
    return p.closeWorkerLane();
  }

  Future<void>? mouthIdle() => provider()?.koboldService.waitForIdle();

  bool dropWaitingReplies() {
    try {
      return mouth.dropStoppedReplies();
    } catch (e) {
      debugPrint('[Chat] taking a stopped reply out of the line failed: $e');
      return false;
    }
  }

  void abortAll() {
    final m = mouth;
    final side = sideLane;
    try {
      m.abortGeneration();
    } catch (_) { /* no-op */ }
    if (!identical(side, m)) {
      try {
        side.abortGeneration();
      } catch (_) { /* no-op */ }
    }
  }

  LLMService? _studioLlm;
  String _studioRemoteModel = '';
  ToolSupportTester? _studioTester;

  StudioToolCheck toolCheckFor({LLMService? via, String remoteModel = '', bool autoAsk = true}) {
    final tester = _studioToolTesterFor(via, remoteModel);
    if (autoAsk) tester.onBackendMaybeChanged();
    return (
      support: transport().probe.supportFor(_studioToolIdentity),
      testing: tester.isTesting,
      backendReady: _studioToolLlm.isReady,
    );
  }

  Future<void> retestToolsFor({LLMService? via, String remoteModel = ''}) =>
      _studioToolTesterFor(via, remoteModel).test(force: true);

  LLMService get _studioToolLlm => _studioLlm ?? mouth;

  String get _studioToolIdentity => transport().mouthIdentity(remoteModel: _studioRemoteModel);

  ToolSupportTester _studioToolTesterFor(LLMService? via, String remoteModel) {
    _studioLlm = via;
    _studioRemoteModel = remoteModel;
    return _studioTester ??= ToolSupportTester(
      probe: transport().probe,
      fireToolEval: (ToolEvalSpec spec) =>
          transport().fireToolEvalUnheld(spec, via: _studioToolLlm, identity: _studioToolIdentity),
      getBackendIdentity: () => _studioToolIdentity,
      isBackendReady: () => _studioToolLlm.isReady,
      modelKnown: () =>
          _studioLlm != null ||
          !(mouthIsLocal && _koboldService.isProcessRunning && (transport().localModelPath ?? '').isEmpty),
      isBusy: () => isGenerating() || (provider()?.gpuSwapBusy ?? false),
      onNotify: notify,
      onForcedRetest: () {
        final service = _studioToolLlm;
        if (service is KoboldService) service.toolCrashGuard.clear();
      },
    );
  }

  void dispose() => _studioTester?.dispose();
}
