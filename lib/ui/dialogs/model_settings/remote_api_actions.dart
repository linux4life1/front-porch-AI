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

import 'package:front_porch_ai/services/services.dart';

const kModelSettingsOmlxUrl = 'http://localhost:8000/v1';

String remoteProbeUrl(BackendType activeBackend, String apiUrl) =>
    activeBackend == BackendType.omlx ? kModelSettingsOmlxUrl : apiUrl.trim();

String remoteProbeKey(StorageService storage, {required String typedKey, required String apiUrl}) {
  final typed = typedKey.trim();
  if (typed.isNotEmpty) return typed;
  return storage.backendSettings.remoteApiKeyFor(apiUrl);
}

void saveRemoteApiSettings(
  StorageService storage, {
  required BackendType activeBackend,
  required String apiUrl,
  required String apiKey,
  required String modelName,
}) {
  if (activeBackend != BackendType.omlx) {
    storage.backendSettings.setRemoteApiUrl(apiUrl.trim());
  }
  if (apiKey.trim().isNotEmpty) {
    storage.backendSettings.setRemoteApiKey(apiKey.trim());
  }
  storage.backendSettings.setRemoteModelName(modelName.trim());
}
