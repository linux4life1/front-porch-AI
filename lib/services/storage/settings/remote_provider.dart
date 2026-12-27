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

import 'backend_settings.dart';
import 'remote_api_key_vault.dart';

enum RemoteProviderKind { kobold, openRouter, trustedRouter, nanoGpt, xai, lmStudio, omlx, custom }

String? urlForRemoteProvider(RemoteProviderKind kind) => switch (kind) {
  RemoteProviderKind.openRouter => kOpenRouterApiV1,
  RemoteProviderKind.trustedRouter => kTrustedRouterApiV1,
  RemoteProviderKind.nanoGpt => kNanoGptApiV1,
  RemoteProviderKind.xai => kXaiApiV1,
  RemoteProviderKind.lmStudio => kLmStudioApiV1,
  RemoteProviderKind.omlx => kOmlxApiV1,
  RemoteProviderKind.kobold || RemoteProviderKind.custom => null,
};

RemoteProviderKind resolveRemoteProviderKind({required String backendType, required String url}) {
  if (backendType == 'kobold') return RemoteProviderKind.kobold;
  if (backendType == 'omlx') return RemoteProviderKind.omlx;
  if (remoteApiUrlIsOpenRouter(url)) return RemoteProviderKind.openRouter;
  if (remoteApiUrlIsTrustedRouter(url)) return RemoteProviderKind.trustedRouter;
  if (remoteApiUrlIsNanoGpt(url)) return RemoteProviderKind.nanoGpt;
  if (remoteApiUrlIsXai(url)) return RemoteProviderKind.xai;
  if (remoteApiUrlIsLmStudio(url)) return RemoteProviderKind.lmStudio;
  return RemoteProviderKind.custom;
}

bool remoteProviderNeedsApiKey(RemoteProviderKind kind) => switch (kind) {
  RemoteProviderKind.openRouter ||
  RemoteProviderKind.trustedRouter ||
  RemoteProviderKind.nanoGpt ||
  RemoteProviderKind.xai ||
  RemoteProviderKind.custom => true,
  RemoteProviderKind.kobold || RemoteProviderKind.lmStudio || RemoteProviderKind.omlx => false,
};

bool remoteProviderShowsUrlField(RemoteProviderKind kind) => kind == RemoteProviderKind.custom;

String remoteProviderKindLabel(RemoteProviderKind kind) => switch (kind) {
  RemoteProviderKind.kobold => 'KoboldCpp',
  RemoteProviderKind.openRouter => 'OpenRouter',
  RemoteProviderKind.trustedRouter => 'TrustedRouter',
  RemoteProviderKind.nanoGpt => 'Nano-GPT',
  RemoteProviderKind.xai => 'xAI',
  RemoteProviderKind.lmStudio => 'LM Studio',
  RemoteProviderKind.omlx => 'oMLX',
  RemoteProviderKind.custom => 'Custom',
};

String typedRemoteApiKey(BackendSettings b) => b.bearerOverlay?.call(b.remoteApiUrl) == null ? b.remoteApiKey : '';
