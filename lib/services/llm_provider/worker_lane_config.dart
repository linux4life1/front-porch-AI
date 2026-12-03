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

import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_provider/lane_ids.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/open_router_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/worker_backend.dart';
import 'package:front_porch_ai/utils/utils.dart' show LocalModelKeys;

class WorkerLaneConfig {
  WorkerLaneConfig({required StorageService storage, required KoboldService kobold})
    : _storage = storage,
      _kobold = kobold;

  final StorageService _storage;
  final KoboldService _kobold;

  final OpenRouterService remote = OpenRouterService();

  String? _lastIdentity;

  LocalModelKeys? _modelKeys;

  bool sync() {
    final type = _storage.workerBackendType;
    final url = resolvedLaneApiUrl(type, _storage.workerRemoteApiUrl);
    final model = _storage.workerRemoteModelName;
    final key = (type == 'openRouter' || type == 'omlx') ? _storage.remoteApiKeyFor(url) : '';
    final identity =
        '${_storage.backendSettings.backendType}|${_storage.backendSettings.remoteApiUrl}|'
        '$type|$url|$model|$key|${mouthSwapModelId(_storage)}|'
        '${workerSwapModelId(_storage)}|${koboldKcppsId(_storage, worker: false)}|'
        '${koboldKcppsId(_storage, worker: true)}';
    if (identity == _lastIdentity) return false;
    _lastIdentity = identity;
    if (type == 'openRouter' || type == 'omlx') {
      remote.configure(apiUrl: url, apiKey: key, modelName: model);
    }
    return true;
  }

  String evalIdentity({required LLMService service, String? modelKey}) {
    final type = _storage.workerBackendType;
    final url = resolvedLaneApiUrl(type, _storage.workerRemoteApiUrl);
    final local = type == 'kobold';
    return workerEvalIdentityFor(
      backendName: service.backendName,
      remoteApiUrl: url,
      remoteModelName: local ? '' : _storage.workerRemoteModelName,
      modelPath: local
          ? modelKey ??
                (_modelKeys ??= LocalModelKeys()).of(
                  _storage.resolvedWorkerKoboldModelPath(),
                  stamp: _kobold.residentGeneration,
                )
          : null,
    );
  }
}
