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

import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/llm_lanes.dart';
import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/llm_service.dart';

export 'package:front_porch_ai/services/chat/doors/turn/greeting_eval_gate.dart' show testPostGreetingEvalEntered;

extension ChatServiceTurn on ChatService {
  Stream<String> get tokenStream => turnEngine.progress.tokenBroadcast.stream;

  Stream<String> get sentenceStream => turnEngine.progress.sentenceBroadcast.stream;

  bool get isSettlingTurn => turnEngine.progress.isSettlingTurn;

  Future<void> continueGeneration() => turnEngine.stops.continueGeneration();

  void stopGeneration() => turnEngine.stops.stopGeneration();

  Future<void> cancelRealismEval() => turnEngine.stops.cancelRealismEval();

  Future<bool> resolvePromiseManually({required String characterId, required String cardId, required bool kept}) =>
      turnEngine.promises.resolvePromiseManually(characterId: characterId, cardId: cardId, kept: kept);

  Future<bool> runCastDetectionNow() => turnEngine.entry.runCastDetectionNow();

  @visibleForTesting
  void debugRequestPostGenAbort() => turnEngine.progress.postGenAbortRequested = true;
}

extension ChatServiceLlmLanes on ChatService {
  LlmLanes get _lanes => turnEngine.deps.services.lanes;

  @visibleForTesting
  LLMService get debugMouthLlm => _lanes.mouth;

  @visibleForTesting
  LLMService get debugSideLaneLlm => _lanes.sideLane;

  @visibleForTesting
  String get debugEvalBackendIdentity => realism.transport.backendIdentity;

  @visibleForTesting
  bool get debugOneShotActive => controlsDoor.oneShotActive;

  @visibleForTesting
  void debugMarkEvalToolsSupported() => realism.transport.probe.markSupported(debugEvalBackendIdentity);

  @visibleForTesting
  Future<String?> debugFireSideLaneEval(String prompt) => realism.transport.fireLLMEval(prompt, label: 'test-worker');

  StudioToolCheck toolCheckFor({LLMService? via, String remoteModel = '', bool autoAsk = true}) =>
      _lanes.toolCheckFor(via: via, remoteModel: remoteModel, autoAsk: autoAsk);

  Future<void> retestToolsFor({LLMService? via, String remoteModel = ''}) =>
      _lanes.retestToolsFor(via: via, remoteModel: remoteModel);
}
