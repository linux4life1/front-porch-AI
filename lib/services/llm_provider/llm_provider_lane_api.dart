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

import 'package:front_porch_ai/services/kobold_speed_test.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/llm_provider/managed_kobold_launcher.dart';
import 'package:front_porch_ai/services/llm_provider/story_lane_hosts.dart';
import 'package:front_porch_ai/services/llm_provider/worker_lane_swap.dart';

class LlmProviderParts {
  LlmProviderParts({required this.lane, required this.launcher});

  final WorkerLaneSwap lane;
  final ManagedKoboldLauncher launcher;

  KoboldSpeedTest? speedTest;

  static final Expando<LlmProviderParts> _byProvider = Expando('fpai.llmProviderParts');

  static LlmProviderParts? of(LLMProvider provider) => _byProvider[provider];

  void attachTo(LLMProvider provider) => _byProvider[provider] = this;
}

extension LLMProviderLaneApi on LLMProvider {
  LlmProviderParts? get _parts => LlmProviderParts.of(this);

  bool get workerGpuSwapAvailable => _parts?.lane.available ?? false;

  Future<T> withWorkerLane<T>(Future<T> Function() work) => _parts?.lane.withLane(work) ?? work();

  Future<void> openWorkerLane() => _parts?.lane.open() ?? Future<void>.value();

  Future<void> closeWorkerLane() => _parts?.lane.close() ?? Future<void>.value();

  bool get isWorkerLaneHeld => _parts?.lane.isHeld ?? false;

  bool get gpuSwapBusy => _parts?.lane.isBusy ?? false;

  bool get workerLaneReadyForAutoPing => _parts?.lane.readyForAutoPing ?? true;

  Future<void> waitForWorkerLaneIdle({bool pinSpeech = false}) =>
      _parts?.lane.waitForIdle(pinSpeech: pinSpeech) ?? Future<void>.value();

  void endMouthSpeech() => _parts?.lane.endMouthSpeech();

  String? get composerConnectionHint {
    if (!hasManagedProcess || composerConnectionReady) return null;
    return _parts?.launcher.refusalHint;
  }

  KoboldSpeedTest? get koboldSpeedTest => _parts?.speedTest;

  String? laneLabel({required String type, required String url, required String model}) => storyLaneHostLabel(
    type: type,
    url: url,
    model: model,
    koboldLaunchPath: (m) {
      final raw = m.trim();
      if (raw.isNotEmpty && raw != 'kobold') return raw;
      return _parts?.launcher.effectiveLaunchPath(m) ?? '';
    },
  );
}
