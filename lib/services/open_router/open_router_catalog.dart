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
import 'package:front_porch_ai/services/gen_presets/catalog_sampler_defaults.dart';
import 'package:front_porch_ai/services/openrouter_structured_eval.dart';
import 'package:front_porch_ai/services/openrouter_tool_support.dart';
import 'package:front_porch_ai/services/reasoning_effort.dart';
import 'package:front_porch_ai/services/remote_model_info.dart';
import 'package:front_porch_ai/services/remote_reachability.dart';
import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';

bool isTextOutputModelEntry(Map<dynamic, dynamic> entry) {
  final arch = entry['architecture'];
  if (arch is Map) {
    final outputs = arch['output_modalities'];
    if (outputs is List) {
      return outputs.any((e) => e.toString().toLowerCase() == 'text');
    }
    final modality = arch['modality']?.toString().toLowerCase();
    if (modality != null && modality.contains('->')) {
      return modality.split('->').last.contains('text');
    }
  }
  return true;
}

Future<List<RemoteModelInfo>> fetchOpenAiModelCatalog({
  required String url,
  required String key,
  http.Client Function()? clientFactory,
  void Function({required String apiUrl, required String apiKey})? onReachable,
}) async {
  if (url.isEmpty) return [];
  final isTrustedRouter = remoteApiUrlIsTrustedRouter(url);
  if (key.isEmpty && !isLocalRemoteUrl(url) && !isTrustedRouter) return [];

  final client = clientFactory?.call() ?? http.Client();
  final owned = clientFactory == null;
  var batched = false;
  try {
    final base = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
    final uri = Uri.parse(isTrustedRouter ? '$base/models?output_modalities=text' : '$base/models');
    debugPrint('[OpenRouter] Fetching models from: $uri');
    final response = await client
        .get(
          uri,
          headers: remoteRequestHeaders(apiUrl: url, apiKey: key),
        )
        .timeout(const Duration(seconds: 15));

    debugPrint('[OpenRouter] Response status: ${response.statusCode}');
    if (response.statusCode != 200) {
      debugPrint('[OpenRouter] Error body: ${response.body}');
      return [];
    }

    if (!isTrustedRouter) onReachable?.call(apiUrl: url, apiKey: key);

    final body = jsonDecode(response.body);
    debugPrint('[OpenRouter] Response keys: ${body.keys.toList()}');
    final data = (body['data'] as List<dynamic>?) ?? (body['models'] as List<dynamic>?) ?? [];
    debugPrint('[OpenRouter] Found ${data.length} model entries');
    if (data.isNotEmpty) {
      debugPrint('[OpenRouter] First entry type: ${data.first.runtimeType}');
      debugPrint('[OpenRouter] First entry: ${data.first}');
    }
    beginReasoningEffortCatalogBatch();
    batched = true;
    final models = <RemoteModelInfo>[];

    for (final m in data) {
      String id = '';
      String name = '';

      if (m is String) {
        id = m;
        name = m;
      } else if (m is Map) {
        if (isTrustedRouter && !isTextOutputModelEntry(m)) continue;
        id = m['id']?.toString() ?? m['key']?.toString() ?? m['name']?.toString() ?? m['model']?.toString() ?? '';
        name = m['display_name']?.toString() ?? m['name']?.toString() ?? m['id']?.toString() ?? id;
      }
      if (id.isEmpty) continue;
      if (m is Map) {
        rememberReasoningProfileFromCatalog(id, m['reasoning']);
        CatalogSamplerDefaults.instance.remember(id, m['default_parameters']);
        if (isOpenRouterApiUrl(url)) {
          final advertised = toolsAdvertisedFromParameters(m['supported_parameters']);
          if (advertised != null) {
            OpenRouterToolSupport.instance.rememberFromCatalog(id, advertised: advertised);
          }
        }
      }
      final pricing = m is Map ? m['pricing'] : null;

      double? promptCost;
      double? completionCost;
      if (pricing is Map) {
        final promptRaw = double.tryParse(pricing['prompt']?.toString() ?? '');
        final completionRaw = double.tryParse(pricing['completion']?.toString() ?? '');
        if (promptRaw != null) promptCost = promptRaw * 1000000;
        if (completionRaw != null) completionCost = completionRaw * 1000000;
      }

      models.add(RemoteModelInfo(id: id, name: name, promptCostPerMillion: promptCost, completionCostPerMillion: completionCost));
    }

    debugPrint('[OpenRouter] Parsed ${models.length} models');
    models.sort((a, b) => a.id.compareTo(b.id));
    return models;
  } catch (e) {
    debugPrint('[OpenRouter] Error fetching models: $e');
    return [];
  } finally {
    if (batched) endReasoningEffortCatalogBatch();
    if (owned) client.close();
  }
}
