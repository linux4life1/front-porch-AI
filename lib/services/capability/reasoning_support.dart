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
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/capability/lmstudio_gguf.dart';
import 'package:front_porch_ai/services/capability/model_capabilities.dart';
import 'package:front_porch_ai/services/reasoning_effort.dart';
import 'package:front_porch_ai/utils/gguf_reader.dart';

enum ThinkingSupport { none, toggle, graded, always }

const List<String> _kThinkMarkers = ['<think>', '</think>', '<|channel|>analysis', 'reasoning_content'];

ThinkingSupport detectThinkingFromChatTemplate(String chatTemplate) {
  if (chatTemplate.isEmpty) return ThinkingSupport.none;
  final t = chatTemplate.toLowerCase();
  if (t.contains('reasoning_effort')) return ThinkingSupport.graded;
  if (t.contains('enable_thinking')) return ThinkingSupport.toggle;
  for (final marker in _kThinkMarkers) {
    if (t.contains(marker)) return ThinkingSupport.always;
  }
  return ThinkingSupport.none;
}

final _hardOnThinkingSet = RegExp(r'\{%-?\s*set\s+enable_thinking\s*=\s*true\s*-?%\}', caseSensitive: false);

bool chatTemplateHardEnablesThinking(String chatTemplate) =>
    chatTemplate.isNotEmpty && _hardOnThinkingSet.hasMatch(chatTemplate);

Set<String> effortsForThinkingSupport(ThinkingSupport support) => switch (support) {
  ThinkingSupport.graded => const {'none', 'low', 'medium', 'high'},
  ThinkingSupport.toggle || ThinkingSupport.always || ThinkingSupport.none => const {'none'},
};

ThinkingSupport? detectThinkingFromOmlxEntry({required String? chatTemplate, required Object? thinkingDefault}) {
  final classified = thinkingDefault is bool;
  if (chatTemplate != null && chatTemplate.isNotEmpty) {
    final fromTemplate = detectThinkingFromChatTemplate(chatTemplate);
    if (fromTemplate == ThinkingSupport.none && classified) {
      return ThinkingSupport.toggle;
    }
    return fromTemplate;
  }
  return classified ? ThinkingSupport.toggle : null;
}

class ReasoningSupportResolver {
  ReasoningSupportResolver._();
  static final ReasoningSupportResolver instance = ReasoningSupportResolver._();

  final Map<String, ThinkingSupport?> _cache = {};
  final Map<String, Future<ThinkingSupport?>> _inFlight = {};

  @visibleForTesting
  http.Client Function() httpClientFactory = http.Client.new;

  ThinkingSupport? peek(String key) => _cache[key];

  bool isResolved(String key) => _cache.containsKey(key);

  Future<ThinkingSupport?> resolveLocalGguf(String modelPath) async {
    if (modelPath.isEmpty) return null;
    if (_cache.containsKey(modelPath)) return _cache[modelPath];

    ThinkingSupport? support;
    String? template;
    try {
      template = await readChatTemplate(modelPath);
      if (template != null) {
        support = detectThinkingFromChatTemplate(template);
      }
    } catch (_) {
      support = null; // unreadable file → unknown, chips stay generic
    }
    _cache[modelPath] = support;
    if (support != null) {
      _remember(modelPath, support, chatTemplate: template);
    }
    return support;
  }

  Future<ThinkingSupport?> resolveOmlx({required String apiUrl, required String modelName, String apiKey = ''}) {
    if (modelName.isEmpty || apiUrl.isEmpty) return Future.value(null);
    if (_cache.containsKey(modelName)) {
      return Future.value(_cache[modelName]);
    }
    final pending = _inFlight[modelName];
    if (pending != null) return pending;
    final run = _resolveOmlx(apiUrl: apiUrl, modelName: modelName, apiKey: apiKey);
    _inFlight[modelName] = run;
    return run.whenComplete(() => _inFlight.remove(modelName));
  }

  Future<ThinkingSupport?> _resolveOmlx({
    required String apiUrl,
    required String modelName,
    required String apiKey,
  }) async {
    final entry = await _fetchOmlxStatusEntry(apiUrl: apiUrl, modelName: modelName, apiKey: apiKey);
    if (entry == null) return null; // no verdict — no cache

    final path = entry['model_path']?.toString() ?? '';
    String? template;
    if (path.isNotEmpty) {
      template = await readChatTemplateFromModelDir(path);
    }
    final support = detectThinkingFromOmlxEntry(chatTemplate: template, thinkingDefault: entry['thinking_default']);
    _cache[modelName] = support;
    if (support != null) {
      _remember(modelName, support, chatTemplate: template);
    }
    return support;
  }

  Future<Map<dynamic, dynamic>?> _fetchOmlxStatusEntry({
    required String apiUrl,
    required String modelName,
    required String apiKey,
  }) async {
    final uri = originEndpointUri(apiUrl, 'v1/models/status');
    if (uri == null) return null;
    final client = httpClientFactory();
    try {
      final response = await client
          .get(uri, headers: {if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey'})
          .timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;
      final models = decoded['models'];
      if (models is! List) return null;
      for (final entry in models) {
        if (entry is! Map) continue;
        if ((entry['id'] ?? '').toString() == modelName) return entry;
      }
      return null;
    } catch (e) {
      debugPrint('[ReasoningSupport] oMLX status fetch failed ($uri): $e');
      return null;
    } finally {
      client.close();
    }
  }

  void _remember(String key, ThinkingSupport support, {String? chatTemplate}) {
    rememberReasoningEffortsForModel(key, effortsForThinkingSupport(support), persist: false);
    if (support == ThinkingSupport.always) {
      rememberMandatoryReasoning(key, persist: false);
    }
    if (chatTemplate != null && chatTemplateHardEnablesThinking(chatTemplate)) {
      rememberHardOnThinking(key);
    } else {
      forgetHardOnThinking(key);
    }
  }

  Future<ThinkingSupport?> resolveLmStudio({required String apiUrl, required String modelName, String apiKey = ''}) {
    if (modelName.isEmpty || apiUrl.isEmpty) return Future.value(null);
    if (_cache.containsKey(modelName)) {
      return Future.value(_cache[modelName]);
    }
    final pending = _inFlight[modelName];
    if (pending != null) return pending;
    final run = _resolveLmStudio(apiUrl: apiUrl, modelName: modelName, apiKey: apiKey);
    _inFlight[modelName] = run;
    return run.whenComplete(() => _inFlight.remove(modelName));
  }

  Future<ThinkingSupport?> _resolveLmStudio({
    required String apiUrl,
    required String modelName,
    required String apiKey,
  }) async {
    final entry = await _fetchLmStudioModelEntry(apiUrl: apiUrl, modelName: modelName, apiKey: apiKey);
    if (entry == null) return null; // not LMS / down / unknown id — no cache

    final root = lmStudioModelsRoot();
    String? template;
    if (root != null) {
      final gguf = await findLmStudioGguf(
        modelsRoot: root,
        modelId: modelName,
        publisher: entry['publisher']?.toString(),
        quantization: entry['quantization']?.toString(),
      );
      if (gguf != null) template = await readChatTemplate(gguf);
    }
    final support = template == null ? null : detectThinkingFromChatTemplate(template);
    _cache[modelName] = support;
    if (support != null) {
      _remember(modelName, support, chatTemplate: template);
    }
    return support;
  }

  Future<Map<dynamic, dynamic>?> _fetchLmStudioModelEntry({
    required String apiUrl,
    required String modelName,
    required String apiKey,
  }) async {
    final uri = originEndpointUri(apiUrl, 'api/v0/models');
    if (uri == null) return null;
    final client = httpClientFactory();
    try {
      final response = await client
          .get(uri, headers: {if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey'})
          .timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;
      final data = decoded['data'];
      if (data is! List) return null;
      for (final entry in data) {
        if (entry is! Map) continue;
        if ((entry['id'] ?? '').toString() != modelName) continue;
        if (entry['state'] == null && entry['compatibility_type'] == null) {
          return null;
        }
        return entry;
      }
      return null;
    } catch (e) {
      debugPrint('[ReasoningSupport] LM Studio listing failed ($uri): $e');
      return null;
    } finally {
      client.close();
    }
  }

  @visibleForTesting
  void clearForTest() {
    _cache.clear();
    _inFlight.clear();
    httpClientFactory = http.Client.new;
  }
}

Future<String?> readChatTemplate(String modelPath) async {
  final file = File(modelPath);
  if (!await file.exists()) return null;
  final raf = await file.open(mode: FileMode.read);
  try {
    final bytes = await raf.read(4 * 1024 * 1024);
    final meta = GGUFFileReader.parseMetadataBytes(bytes);
    final template = meta?['tokenizer.chat_template'];
    return template is String && template.isNotEmpty ? template : null;
  } catch (_) {
    return null;
  } finally {
    await raf.close();
  }
}

Future<String?> readChatTemplateFromModelDir(String modelPath) async {
  if (modelPath.isEmpty) return null;
  try {
    final jinja = File(p.join(modelPath, 'chat_template.jinja'));
    if (await jinja.exists()) {
      final text = await jinja.readAsString();
      if (text.isNotEmpty) return text;
    }
    final config = File(p.join(modelPath, 'tokenizer_config.json'));
    if (!await config.exists()) return null;
    final decoded = jsonDecode(await config.readAsString());
    if (decoded is Map) {
      final template = decoded['chat_template'];
      if (template is String && template.isNotEmpty) return template;
    }
  } catch (_) {
    return null;
  }
  return null;
}
