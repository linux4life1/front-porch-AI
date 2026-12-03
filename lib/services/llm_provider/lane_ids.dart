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

import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/worker_backend.dart';
import 'package:front_porch_ai/services/worker_gpu_swap.dart';

String mouthSwapModelId(StorageService storage) {
  final b = storage.backendSettings;
  if (b.backendType == 'kobold') {
    return b.lastUsedModelPath?.trim() ?? '';
  }
  return b.remoteModelName;
}

String workerSwapModelId(StorageService storage) {
  if (storage.workerBackendType == 'kobold') {
    return storage.resolvedWorkerKoboldModelPath();
  }
  return storage.workerRemoteModelName;
}

String koboldKcppsId(StorageService storage, {required bool worker}) {
  if (worker) return storage.resolvedWorkerKoboldKcppsPath();
  return storage.backendSettings.activeKcppsPath?.trim() ?? '';
}

String mouthLaneApiKey(StorageService storage) => storage.remoteApiKeyFor(
  resolvedLaneApiUrl(storage.backendSettings.backendType, storage.backendSettings.remoteApiUrl),
);

String workerLaneApiKey(StorageService storage) =>
    storage.remoteApiKeyFor(resolvedLaneApiUrl(storage.workerBackendType, storage.workerRemoteApiUrl));

bool savedPairSupportsGpuSwap(StorageService storage) => workerGpuSwapSupported(
  mouthType: storage.backendSettings.backendType,
  mouthUrl: storage.backendSettings.remoteApiUrl,
  mouthModel: mouthSwapModelId(storage),
  workerType: storage.workerBackendType,
  workerUrl: storage.workerRemoteApiUrl,
  workerModel: workerSwapModelId(storage),
  mouthKcpps: koboldKcppsId(storage, worker: false),
  workerKcpps: koboldKcppsId(storage, worker: true),
);

bool savedLanesShareResident(StorageService storage) => workerLanesShareResident(
  mouthType: storage.backendSettings.backendType,
  mouthUrl: storage.backendSettings.remoteApiUrl,
  mouthModel: mouthSwapModelId(storage),
  workerType: storage.workerBackendType,
  workerUrl: storage.workerRemoteApiUrl,
  workerModel: workerSwapModelId(storage),
  mouthKcpps: koboldKcppsId(storage, worker: false),
  workerKcpps: koboldKcppsId(storage, worker: true),
);
