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

library;

import 'dart:convert';

import 'package:front_porch_ai/services/services.dart' show LlmToolCall;

import 'package:front_porch_ai/services/chat/realism_tools/realism_tools.dart';

export 'package:front_porch_ai/services/chat/realism_tools/realism_tools.dart';

bool toolIsRegistered(String toolName) => realismToolFieldsByTool.containsKey(toolName);

String? realismToolCallToJson(String toolName, List<LlmToolCall> calls) {
  final fields = realismToolFieldsByTool[toolName];
  if (fields == null) return null;
  for (final call in calls) {
    if (call.name != toolName) continue;
    final out = <String, dynamic>{};
    for (final entry in call.arguments.entries) {
      final spec = fields[entry.key];
      if (spec == null) continue; // unknown key — drop
      final v = entry.value;
      if (v == null) continue;
      switch (spec['type']) {
        case 'integer':
          final n = v is num ? v.round() : int.tryParse(v.toString().trim());
          if (n != null) out[entry.key] = n;
          break;
        case 'boolean':
          if (v is bool) {
            out[entry.key] = v;
          } else {
            final s = v.toString().trim().toLowerCase();
            if (s == 'true' || s == 'false') out[entry.key] = s == 'true';
          }
          break;
        case 'array':
          final itemType = (spec['items'] as Map?)?['type'];
          if (v is List && itemType == 'object') {
            out[entry.key] = [
              for (final e in v)
                if (e is Map) Map<String, dynamic>.from(e),
            ];
          } else if (v is List) {
            out[entry.key] = v.map((e) => e.toString()).toList();
          } else if (v.toString().trim().isNotEmpty) {
            out[entry.key] = [v.toString().trim()];
          }
          break;
        default:
          final s = v.toString().trim();
          if (s.isNotEmpty ||
              entry.key == 'today_sentence' ||
              entry.key == 'short_description' ||
              entry.key == 'new_place_name' ||
              entry.key == 'new_place_descriptor') {
            out[entry.key] = s;
          }
      }
    }
    if (toolName == kCastDetectTool && (out['name'] as String? ?? '').isEmpty) {
      return '{"name":null}'; // matched call, no name → explicit no-detection
    }
    if (out.isNotEmpty) return jsonEncode(out);
  }
  return null;
}
