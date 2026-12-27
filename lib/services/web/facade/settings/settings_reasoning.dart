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

import 'package:front_porch_ai/services/capability/capability.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';

class SettingsReasoning {
  SettingsReasoning(this._storage, this._llm);

  final StorageService _storage;
  final LLMProvider _llm;

  static String? _seededCatalogUrl;

  String get modelKey {
    if (!_llm.isLocal) return _storage.backendSettings.remoteModelName;
    final path = _storage.backendSettings.lastUsedModelPath ?? '';
    return ReasoningSupportResolver.instance.peek(path) == null ? '' : path;
  }

  bool get usesTemplateResolve => _llm.activeBackend == BackendType.omlx || isLocalRemoteUrl(_storage.backendSettings.remoteApiUrl);

  ThinkingSupport? get _localThinkingSupport {
    if (_llm.isLocal) {
      final path = _storage.backendSettings.lastUsedModelPath ?? '';
      if (path.isEmpty) return null;
      if (!ReasoningSupportResolver.instance.isResolved(path)) {
        unawaited(ReasoningSupportResolver.instance.resolveLocalGguf(path));
        return null;
      }
      return ReasoningSupportResolver.instance.peek(path);
    }
    if (!usesTemplateResolve) return null;
    final name = _storage.backendSettings.remoteModelName;
    if (name.isEmpty) return null;
    if (!ReasoningSupportResolver.instance.isResolved(name)) {
      unawaited(resolveTemplate(name));
      return null;
    }
    return ReasoningSupportResolver.instance.peek(name);
  }

  Future<void> resolveTemplate(String name) {
    final b = _storage.backendSettings;
    if (_llm.activeBackend == BackendType.omlx) {
      return ReasoningSupportResolver.instance.resolveOmlx(apiUrl: kOmlxApiV1, modelName: name, apiKey: b.remoteApiKeyFor(kOmlxApiV1));
    }
    return ReasoningSupportResolver.instance.resolveLmStudio(apiUrl: b.remoteApiUrl, modelName: name, apiKey: b.remoteApiKeyFor(b.remoteApiUrl));
  }

  Future<void> ensureResolved() async {
    if (_llm.isLocal) {
      final path = _storage.backendSettings.lastUsedModelPath ?? '';
      if (path.isEmpty) return;
      await ReasoningSupportResolver.instance.resolveLocalGguf(path);
      return;
    }
    final name = _storage.backendSettings.remoteModelName;
    if (name.isEmpty) return;
    if (usesTemplateResolve) {
      await resolveTemplate(name);
      return;
    }
    final b = _storage.backendSettings;
    await probeReasoningEfforts(model: name, apiUrl: b.remoteApiUrl, apiKey: b.remoteApiKey);
  }

  void seedCatalog() {
    if (_llm.isLocal) return;
    final b = _storage.backendSettings;
    final url = _llm.activeBackend == BackendType.omlx ? kOmlxApiV1 : b.remoteApiUrl;
    if (b.remoteApiKeyFor(url).isEmpty && !isLocalRemoteUrl(url) && !remoteApiUrlIsTrustedRouter(url)) return;
    if (_seededCatalogUrl == url) return;
    _seededCatalogUrl = url;
    unawaited(_llm.openRouterService.fetchAvailableModels());
  }

  void kickRemoteEffortProbe() {
    if (_llm.isLocal || usesTemplateResolve) return;
    final b = _storage.backendSettings;
    if (b.remoteModelName.isEmpty || b.remoteApiUrl.isEmpty) return;
    kickReasoningEffortProbe(model: b.remoteModelName, apiUrl: b.remoteApiUrl, apiKey: b.remoteApiKey);
  }

  void refreshAfterRemoteChange() {
    final b = _storage.backendSettings;
    if (usesTemplateResolve) {
      unawaited(resolveTemplate(b.remoteModelName));
    } else {
      kickReasoningEffortProbe(model: b.remoteModelName, apiUrl: b.remoteApiUrl, apiKey: b.remoteApiKey);
    }
  }

  String? get thinkingSupportName {
    final local = _localThinkingSupport;
    if (local != null) return local.name;
    if (reasoningEffortIsToggleOnly(modelKey)) {
      return ThinkingSupport.toggle.name;
    }
    return null;
  }
}
