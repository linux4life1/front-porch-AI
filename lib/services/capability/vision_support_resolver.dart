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

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:front_porch_ai/services/capability/model_capabilities.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';
import 'package:front_porch_ai/utils/gguf_vision.dart';

class VisionSupportResolver {
  VisionSupportResolver._();
  static final VisionSupportResolver instance = VisionSupportResolver._();

  @visibleForTesting
  http.Client Function() httpClientFactory = http.Client.new;

  final Map<String, VisionSupport> _remoteCache = {};
  final Map<String, GgufVisionInfo?> _ggufCache = {};

  final Map<String, ModelApiCapabilities?> _capsCache = {};

  static const String _probePngB64 =
      'iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAAAAACPAi4CAAAAKUlEQVR42u3MQREA'
      'AAwCIFtb3xD77SAA6VEEAoFAIBAIBAKBQCAQfA8Gmt9wakTxR5IAAAAASUVORK5CYII=';

  void clear() {
    _remoteCache.clear();
    _ggufCache.clear();
    _capsCache.clear();
  }

  Future<VisionSupport> recheckRemote({required String apiUrl, required String apiKey, required String modelName}) {
    _remoteCache.remove('$apiUrl::$modelName');
    _capsCache.remove('$apiUrl::$modelName');
    return resolveRemote(apiUrl: apiUrl, apiKey: apiKey, modelName: modelName);
  }

  Future<ModelApiCapabilities?> capabilitiesForRemote({required String apiUrl, required String apiKey, required String modelName}) async {
    if (apiUrl.isEmpty || modelName.isEmpty) return null;
    if (!isCapabilityMetadataProviderUrl(apiUrl)) return null;
    final key = '$apiUrl::$modelName';
    if (_capsCache.containsKey(key)) return _capsCache[key];
    final isNanoGpt = isNanoGptUrl(apiUrl);
    final isTrustedRouter = remoteApiUrlIsTrustedRouter(apiUrl);
    final base = apiUrl.endsWith('/') ? apiUrl.substring(0, apiUrl.length - 1) : apiUrl;
    final modelsUrl = isNanoGpt
        ? '$base/models?detailed=true'
        : isTrustedRouter
        ? '$base/models?output_modalities=text'
        : '$base/models';
    final entry = await _fetchModelEntry(uri: Uri.parse(modelsUrl), apiUrl: apiUrl, apiKey: apiKey, modelName: modelName);
    final caps = entry == null ? null : (isNanoGpt ? ModelApiCapabilities.fromNanoGptEntry(entry) : ModelApiCapabilities.fromOpenRouterEntry(entry));
    _capsCache[key] = caps;
    return caps;
  }

  Future<GgufVisionInfo?> resolveLocalGgufInfo(String modelPath) async {
    if (_ggufCache.containsKey(modelPath)) return _ggufCache[modelPath];
    GgufVisionInfo? info;
    try {
      info = await GgufVisionParser.getVisionInfo(modelPath);
    } catch (_) {
      info = null;
    }
    _ggufCache[modelPath] = info;
    return info;
  }

  Future<VisionSupport> resolveRemote({required String apiUrl, required String apiKey, required String modelName}) async {
    if (modelName.isEmpty || apiUrl.isEmpty) return VisionSupport.none;
    final key = '$apiUrl::$modelName';
    final cached = _remoteCache[key];
    if (cached != null) return cached;

    final caps = await capabilitiesForRemote(apiUrl: apiUrl, apiKey: apiKey, modelName: modelName);
    if (caps != null) {
      final verdict = VisionSupport.fromApi(caps);
      _remoteCache[key] = verdict;
      return verdict;
    }

    if (!isCapabilityMetadataProviderUrl(apiUrl)) {
      final kobold = await _koboldVersionVision(apiUrl, apiKey);
      if (kobold != null) {
        _remoteCache[key] = kobold;
        return kobold;
      }

      final lmUri = originEndpointUri(apiUrl, 'api/v0/models');
      if (lmUri != null) {
        final entry = await _fetchModelEntry(uri: lmUri, apiKey: apiKey, modelName: modelName, timeout: const Duration(seconds: 6));
        if (entry != null && (entry['type'] != null || entry['capabilities'] != null)) {
          final verdict = VisionSupport.fromApi(ModelApiCapabilities.fromLmStudioEntry(entry));
          _remoteCache[key] = verdict;
          return verdict;
        }
      }

      final omlxUri = originEndpointUri(apiUrl, 'v1/models/status');
      if (omlxUri != null) {
        final entry = await _fetchModelEntry(uri: omlxUri, apiKey: apiKey, modelName: modelName, timeout: const Duration(seconds: 6));
        final omlxCaps = entry == null ? null : omlxCapabilitiesFromStatusEntry(entry);
        if (omlxCaps != null) {
          final verdict = VisionSupport.fromApi(omlxCaps);
          _remoteCache[key] = verdict;
          return verdict;
        }
      }
    }

    final probed = await _probeVision(apiUrl: apiUrl, apiKey: apiKey, modelName: modelName);
    if (probed == null) return VisionSupport.unknown; // no verdict — no cache
    final verdict = probed ? const VisionSupport(true, VisionSource.probe) : VisionSupport.none;
    _remoteCache[key] = verdict;
    return verdict;
  }

  Future<VisionSupport> resolveForActiveLlm({required BackendType backend, required StorageService storage}) async {
    switch (backend) {
      case BackendType.kobold:
        final presetModel = storage.backendSettings.kcppsModelPath;
        final presetOwnsModel = presetModel != null && File(presetModel).existsSync();
        final modelPath = presetOwnsModel ? presetModel : (storage.backendSettings.lastUsedModelPath ?? '');
        if (modelPath.isEmpty || !File(modelPath).existsSync()) {
          return VisionSupport.none;
        }
        final info = await resolveLocalGgufInfo(modelPath);
        final mmproj = storage.presetSettings.modelMmprojMap[modelPath];
        final presetMmproj = presetOwnsModel ? storage.backendSettings.kcppsMmprojPath : null;
        return VisionSupport.fromGguf(
          info,
          mmprojConfigured: (mmproj != null && mmproj.isNotEmpty && File(mmproj).existsSync()) || (presetMmproj != null && File(presetMmproj).existsSync()),
        );
      case BackendType.openRouter:
      case BackendType.omlx:
        final (apiUrl, modelName) = _remoteIdentityFor(backend, storage);
        return resolveRemote(apiUrl: apiUrl, apiKey: storage.backendSettings.remoteApiKeyFor(apiUrl), modelName: modelName);
    }
  }

  (String, String) _remoteIdentityFor(BackendType backend, StorageService storage) => backend == BackendType.omlx
      ? ('http://localhost:8000/v1', storage.backendSettings.remoteModelName)
      : (storage.backendSettings.remoteApiUrl, storage.backendSettings.remoteModelName);

  Future<VisionSupport?> peekForActiveLlm({required BackendType backend, required StorageService storage}) async {
    if (backend == BackendType.kobold) {
      return resolveForActiveLlm(backend: backend, storage: storage);
    }
    final (apiUrl, modelName) = _remoteIdentityFor(backend, storage);
    return _remoteCache['$apiUrl::$modelName'];
  }

  Future<Map<dynamic, dynamic>?> _fetchModelEntry({
    required Uri uri,
    String apiUrl = '',
    required String apiKey,
    required String modelName,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final client = httpClientFactory();
    try {
      final response = await client
          .get(
            uri,
            headers: remoteRequestHeaders(apiUrl: apiUrl, apiKey: apiKey),
          )
          .timeout(timeout);
      if (response.statusCode != 200) return null;

      final body = jsonDecode(response.body);
      final List<dynamic> entries;
      if (body is List) {
        entries = body;
      } else if (body is Map) {
        final keyed = body[modelName];
        if (keyed is Map) return keyed;
        final data = body['data'];
        final models = body['models'];
        entries = data is List ? data : (models is List ? models : const []);
      } else {
        return null;
      }
      for (final entry in entries) {
        if (entry is! Map) continue;
        final id = (entry['id'] ?? entry['name'] ?? entry['model'])?.toString() ?? '';
        if (id != modelName) continue;
        return entry;
      }
      return null;
    } catch (e) {
      debugPrint('[VisionResolver] metadata fetch failed ($uri): $e');
      return null;
    } finally {
      client.close();
    }
  }

  Future<VisionSupport?> _koboldVersionVision(String apiUrl, String apiKey) async {
    final uri = originEndpointUri(apiUrl, 'api/extra/version');
    if (uri == null) return null;
    final client = httpClientFactory();
    try {
      final response = await client.get(uri, headers: {if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey'}).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      final caps = koboldCapabilitiesFromVersionBody(response.body);
      return caps == null ? null : VisionSupport.fromApi(caps);
    } catch (e) {
      debugPrint('[VisionResolver] KoboldCpp version check failed ($uri): $e');
      return null;
    } finally {
      client.close();
    }
  }

  Future<bool?> _probeVision({required String apiUrl, required String apiKey, required String modelName}) async {
    if (apiKey.isEmpty && !isLocalRemoteUrl(apiUrl)) return null;
    final client = httpClientFactory();
    try {
      final base = apiUrl.endsWith('/') ? apiUrl.substring(0, apiUrl.length - 1) : apiUrl;
      final uri = Uri.parse('$base/chat/completions');
      final payload = {
        'model': modelName,
        'max_tokens': 1,
        'stream': false,
        'messages': [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': 'ok'},
              {
                'type': 'image_url',
                'image_url': {'url': 'data:image/png;base64,$_probePngB64'},
              },
            ],
          },
        ],
      };
      final response = await client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              ...remoteRequestHeaders(apiUrl: apiUrl, apiKey: apiKey),
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 75));

      if (response.statusCode == 200) return true;
      if (response.statusCode >= 400 && response.statusCode < 500) {
        final lower = response.body.toLowerCase();
        if (lower.contains('image') || lower.contains('vision') || lower.contains('modality') || lower.contains('multimodal')) {
          return false;
        }
      }
      debugPrint(
        '[VisionResolver] probe inconclusive '
        '(${response.statusCode}): ${response.body}',
      );
      return null;
    } catch (e) {
      debugPrint('[VisionResolver] probe unreachable/failed: $e');
      return null;
    } finally {
      client.close();
    }
  }
}
