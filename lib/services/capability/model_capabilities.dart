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

import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';
import 'package:front_porch_ai/utils/gguf_vision.dart';

enum VisionSource { ggufEmbedded, ggufWithMmproj, apiMetadata, probe, none, unknown }

class VisionSupport {
  final bool supported;
  final VisionSource source;

  const VisionSupport(this.supported, this.source);

  static const VisionSupport none = VisionSupport(false, VisionSource.none);

  static const VisionSupport unknown = VisionSupport(false, VisionSource.unknown);

  factory VisionSupport.fromGguf(GgufVisionInfo? info, {required bool mmprojConfigured}) {
    if (info?.hasEmbeddedProjector ?? false) {
      return const VisionSupport(true, VisionSource.ggufEmbedded);
    }
    if (mmprojConfigured) {
      return const VisionSupport(true, VisionSource.ggufWithMmproj);
    }
    return VisionSupport.none;
  }

  factory VisionSupport.fromApi(ModelApiCapabilities? caps) {
    if (caps != null && caps.vision) {
      return const VisionSupport(true, VisionSource.apiMetadata);
    }
    return VisionSupport.none;
  }

  @override
  String toString() => 'VisionSupport(supported: $supported, source: $source)';
}

class ModelApiCapabilities {
  final bool vision;
  final bool toolCalling;

  final bool advertisesTools;

  const ModelApiCapabilities({this.vision = false, this.toolCalling = false, bool? advertisesTools}) : advertisesTools = advertisesTools ?? toolCalling;

  factory ModelApiCapabilities.fromOpenRouterEntry(Map<dynamic, dynamic> entry) {
    bool vision = false;
    final arch = entry['architecture'];
    if (arch is Map) {
      final modalities = arch['input_modalities'];
      if (modalities is List) {
        vision = modalities.map((e) => e.toString().toLowerCase()).contains('image');
      }
    }

    var advertisesTools = false;
    var tools = false;
    final params = entry['supported_parameters'];
    if (params is List) {
      final supported = params.map((e) => e.toString().toLowerCase()).toSet();
      advertisesTools = supported.contains('tools');
      tools = advertisesTools && supported.contains('tool_choice');
    }

    return ModelApiCapabilities(vision: vision, toolCalling: tools, advertisesTools: advertisesTools);
  }

  factory ModelApiCapabilities.fromNanoGptEntry(Map<dynamic, dynamic> entry) {
    final caps = entry['capabilities'];
    if (caps is Map) {
      final tools = caps['tool_calling'] == true;
      return ModelApiCapabilities(vision: caps['vision'] == true, toolCalling: tools, advertisesTools: tools);
    }
    return const ModelApiCapabilities();
  }

  factory ModelApiCapabilities.fromLmStudioEntry(Map<dynamic, dynamic> entry) {
    final caps = entry['capabilities'];
    final capList = caps is List ? caps.map((e) => e.toString().toLowerCase()).toList() : const <String>[];
    final vision = entry['type']?.toString().toLowerCase() == 'vlm' || capList.contains('vision');
    final tools = capList.contains('tool_use');
    return ModelApiCapabilities(vision: vision, toolCalling: tools, advertisesTools: tools);
  }
}

bool isNanoGptUrl(String apiUrl) => apiUrl.toLowerCase().contains('nano-gpt');

bool isCapabilityMetadataProviderUrl(String apiUrl) =>
    apiUrl.toLowerCase().contains('openrouter.ai') || isNanoGptUrl(apiUrl) || remoteApiUrlIsTrustedRouter(apiUrl);

Uri? originEndpointUri(String apiUrl, String endpointPath) {
  final uri = Uri.tryParse(apiUrl.trim());
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
  var path = uri.path;
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  if (path.toLowerCase().endsWith('/v1')) {
    path = path.substring(0, path.length - 3);
  }
  return Uri(scheme: uri.scheme, host: uri.host, port: uri.hasPort ? uri.port : null, path: '$path/$endpointPath');
}

ModelApiCapabilities? omlxCapabilitiesFromStatusEntry(Map<dynamic, dynamic> entry) {
  final engineType = (entry['engine_type'] ?? entry['type'])?.toString().toLowerCase();
  switch (engineType) {
    case 'vlm':
      return const ModelApiCapabilities(vision: true);
    case 'llm':
    case 'text':
      return const ModelApiCapabilities();
    default:
      return null;
  }
}

ModelApiCapabilities? koboldCapabilitiesFromVersionBody(String body) {
  final Object? json;
  try {
    json = jsonDecode(body);
  } on FormatException {
    return null; // Not JSON, so not KoboldCpp.
  }
  if (json is! Map || json['result'] != 'KoboldCpp') return null;
  final vision = json['vision'];
  return vision is bool ? ModelApiCapabilities(vision: vision) : null;
}
