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

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:front_porch_ai/services/comfy_ui_service.dart';
import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/storage_service.dart';

import 'image_gen_clients.dart';

class ImageGenLocalAdmin {
  ImageGenLocalAdmin(this._storage, this._clients, {required this.unloadViaService});

  final StorageService _storage;
  final ImageGenClients _clients;
  final Future<bool> Function(String baseUrl) unloadViaService;

  String? lastLoadedCheckpoint;

  Future<bool> testLocalConnection(String baseUrl) async {
    final backendKey = _storage.imageGenSettings.imageGenBackend;

    if (backendKey == 'drawthings') {
      try {
        final grpcService = _clients.drawThingsGrpc;
        return await grpcService.testConnection();
      } catch (e) {
        debugPrint('ImageGen: Draw Things connection test failed: $e');
        return false;
      }
    } else if (backendKey == 'comfyui') {
      return _clients.comfyUi.testConnection();
    } else {
      final client = http.Client();
      try {
        final uri = Uri.parse('${ComfyUiService.ensureHttpScheme(baseUrl)}/sdapi/v1/sd-models');
        final response = await client.get(uri).timeout(const Duration(seconds: 5));
        return response.statusCode == 200;
      } catch (_) {
        return false;
      } finally {
        client.close();
      }
    }
  }

  Future<List<String>> fetchA1111Models(String baseUrl) async {
    final isDrawThings = _storage.imageGenSettings.imageGenBackend == 'drawthings';

    if (isDrawThings) {
      try {
        final grpcService = _clients.drawThingsGrpc;
        return await grpcService.fetchModels();
      } catch (e) {
        debugPrint('ImageGen: fetchDrawThingsModels failed: $e');
        return [];
      }
    } else {
      final client = http.Client();
      try {
        final uri = Uri.parse('${ComfyUiService.ensureHttpScheme(baseUrl)}/sdapi/v1/sd-models');
        final response = await client.get(uri).timeout(const Duration(seconds: 15));
        if (response.statusCode != 200) return [];
        final list = jsonDecode(response.body) as List<dynamic>;
        return list
            .map((m) => (m as Map<String, dynamic>)['title']?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .toList();
      } catch (_) {
        return [];
      } finally {
        client.close();
      }
    }
  }

  Future<List<LoraOption>> fetchA1111Loras(String baseUrl) async {
    final client = http.Client();
    try {
      final uri = Uri.parse('${ComfyUiService.ensureHttpScheme(baseUrl)}/sdapi/v1/loras');
      debugPrint('ImageGen: Fetching LoRAs from $uri');
      final response = await client.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return [];
      final List<dynamic> data = jsonDecode(response.body) as List<dynamic>;
      final out = <LoraOption>[];
      for (final e in data) {
        final m = e as Map<String, dynamic>;
        final alias = m['alias']?.toString() ?? '';
        final name = m['name']?.toString() ?? '';
        final display = alias.isNotEmpty ? alias : name;
        if (display.isEmpty) continue;
        final meta = m['metadata'];
        out.add(ImageModelFamily.classifyLora(display, metadata: meta is Map<String, dynamic> ? meta : null));
      }
      return out;
    } catch (e) {
      debugPrint('ImageGen: fetchA1111Loras failed: $e');
      return [];
    } finally {
      client.close();
    }
  }

  Future<bool> unloadLocalModel(String baseUrl) async {
    final client = http.Client();
    try {
      final uri = Uri.parse('${ComfyUiService.ensureHttpScheme(baseUrl)}/sdapi/v1/unload-checkpoint');
      debugPrint('ImageGen: Requesting model unload at $uri');
      final response = await client
          .post(uri, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 30));
      final ok = response.statusCode == 200;
      debugPrint('ImageGen: Unload ${ok ? "accepted" : "rejected (${response.statusCode}) — may not be supported"}');
      return ok;
    } catch (e) {
      debugPrint('ImageGen: unloadLocalModel failed (ignored): $e');
      return false;
    } finally {
      client.close();
    }
  }

  Future<bool> switchLocalModel(String baseUrl, String modelName) async {
    if (modelName.isEmpty) return false;
    final backendKey = _storage.imageGenSettings.imageGenBackend;
    if (backendKey == 'drawthings' || backendKey == 'comfyui') {
      debugPrint(
        'ImageGen: switchLocalModel: $backendKey backend — recording '
        '$modelName (sent at generate time; no pre-load call)',
      );
      lastLoadedCheckpoint = modelName;
      return true;
    }
    await unloadViaService(baseUrl);
    final client = http.Client();
    try {
      final uri = Uri.parse('${ComfyUiService.ensureHttpScheme(baseUrl)}/sdapi/v1/options');
      debugPrint('ImageGen: Switching checkpoint → $modelName');
      final response = await client
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'sd_model_checkpoint': modelName}),
          )
          .timeout(const Duration(seconds: 120)); // model loads can be slow
      final ok = response.statusCode == 200;
      debugPrint('ImageGen: Checkpoint switch ${ok ? "accepted" : "rejected (${response.statusCode})"}');
      if (!ok) return false;

      final ready = await _waitForModelReady(baseUrl, modelName, client);
      if (ready) {
        lastLoadedCheckpoint = modelName;
      } else {
        debugPrint('ImageGen: Model ready check timed out — proceeding anyway');
        lastLoadedCheckpoint = modelName; // assume it loaded
      }
      return true;
    } catch (e) {
      debugPrint('ImageGen: switchLocalModel failed: $e');
      return false;
    } finally {
      client.close();
    }
  }

  Future<bool> _waitForModelReady(String baseUrl, String expected, http.Client client) async {
    final uri = Uri.parse('${ComfyUiService.ensureHttpScheme(baseUrl)}/sdapi/v1/options');
    const maxAttempts = 30;
    const pollInterval = Duration(seconds: 2);

    for (var i = 0; i < maxAttempts; i++) {
      try {
        final resp = await client.get(uri).timeout(const Duration(seconds: 10));
        if (resp.statusCode == 200) {
          final body = jsonDecode(resp.body) as Map<String, dynamic>;
          final active = body['sd_model_checkpoint']?.toString() ?? '';
          if (active == expected) {
            debugPrint('ImageGen: Model ready confirmed on attempt ${i + 1}');
            return true;
          }
          debugPrint(
            'ImageGen: Waiting for model load… '
            '(active="$active", expected="$expected", attempt ${i + 1}/$maxAttempts)',
          );
        }
      } catch (e) {
        debugPrint('ImageGen: Model ready poll failed (attempt ${i + 1}): $e');
      }
      await Future<void>.delayed(pollInterval);
    }
    return false;
  }

  Future<List<String>> fetchA1111Samplers(String baseUrl) async {
    final client = http.Client();
    try {
      final uri = Uri.parse('${ComfyUiService.ensureHttpScheme(baseUrl)}/sdapi/v1/samplers');
      final response = await client.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return [];
      final List<dynamic> data = jsonDecode(response.body) as List<dynamic>;
      return data.map((e) => (e as Map<String, dynamic>)['name']?.toString() ?? '').where((s) => s.isNotEmpty).toList();
    } catch (e) {
      debugPrint('ImageGen: fetchA1111Samplers failed: $e');
      return [];
    } finally {
      client.close();
    }
  }

  Future<List<String>> fetchA1111Schedulers(String baseUrl) async {
    final client = http.Client();
    try {
      final uri = Uri.parse('${ComfyUiService.ensureHttpScheme(baseUrl)}/sdapi/v1/schedulers');
      final response = await client.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return [];
      final List<dynamic> data = jsonDecode(response.body) as List<dynamic>;
      return data.map((e) => (e as Map<String, dynamic>)['name']?.toString() ?? '').where((s) => s.isNotEmpty).toList();
    } catch (e) {
      debugPrint('ImageGen: fetchA1111Schedulers failed: $e');
      return [];
    } finally {
      client.close();
    }
  }

  Future<List<String>> fetchDrawThingsModels() async {
    try {
      final grpcService = _clients.drawThingsGrpc;
      return await grpcService.fetchModels();
    } catch (e) {
      debugPrint('ImageGen: fetchDrawThingsModels failed: $e');
      return [];
    }
  }

  Future<Map<String, String>> fetchDrawThingsModelVersions() async {
    try {
      return await _clients.drawThingsGrpc.fetchModelVersions();
    } catch (e) {
      debugPrint('ImageGen: fetchDrawThingsModelVersions failed: $e');
      return const {};
    }
  }

  Future<List<LoraOption>> fetchDrawThingsLoras() async {
    try {
      final grpcService = _clients.drawThingsGrpc;
      final rows = await grpcService.fetchLoras();
      return [
        for (final row in rows)
          ImageModelFamily.classifyLora(
            row.file,
            metadata: row.version.isEmpty ? null : {'dt_base_model': row.version},
          ),
      ];
    } catch (e) {
      debugPrint('ImageGen: fetchDrawThingsLoras failed: $e');
      return [];
    }
  }

  Future<List<LoraOption>> fetchComfyLoras() async {
    final comfy = _clients.comfyUi;
    final names = await comfy.fetchLoras();
    final out = <LoraOption>[];
    const batch = 8;
    for (var i = 0; i < names.length; i += batch) {
      final slice = names.skip(i).take(batch);
      final metas = await Future.wait(slice.map(comfy.fetchLoraMetadata));
      var j = 0;
      for (final n in slice) {
        final meta = metas[j++];
        out.add(ImageModelFamily.classifyLora(n, metadata: meta.isEmpty ? null : meta));
      }
    }
    return out;
  }
}

Future<bool> refreshA1111LorasAt(String baseUrl) async {
  final client = http.Client();
  try {
    final uri = Uri.parse('${ComfyUiService.ensureHttpScheme(baseUrl)}/sdapi/v1/refresh-loras');
    final response = await client.post(uri).timeout(const Duration(seconds: 15));
    return response.statusCode == 200;
  } catch (e) {
    debugPrint('ImageGen: refreshA1111Loras failed (ignored): $e');
    return false;
  } finally {
    client.close();
  }
}
