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

Future<bool?> measureSystemRole(
  String identity,
  int attempt,
  Future<int?> Function(String system, String user) arm,
) async {
  try {
    final baseline = await arm(kSystemRoleProbeMarker, _kProbePing);
    final inSystem = baseline == null || baseline <= 0
        ? null
        : await arm('$kSystemRoleProbeMarker\n$kSystemRoleProbeFiller', _kProbePing);
    final inUser = inSystem == null
        ? null
        : await arm(kSystemRoleProbeMarker, '$kSystemRoleProbeFiller\n\n$_kProbePing');
    if (baseline == null || inSystem == null || inUser == null) {
      debugPrint(
        '[SystemRole] Probe inconclusive on $identity — assuming the '
        'system message works (attempt $attempt)',
      );
      return null;
    }
    final sysCost = inSystem - baseline;
    final refCost = inUser - baseline;
    if (refCost < kSystemRoleProbeMinRefTokens) {
      debugPrint(
        '[SystemRole] $identity reports unusable prompt_tokens '
        '(baseline $baseline, filler in user cost $refCost) — leaving it '
        'untested (attempt $attempt)',
      );
      return null;
    }
    final delivered = sysCost / refCost;
    if (delivered <= kSystemRoleDroppedRatio) {
      debugPrint(
        '[SystemRole] $identity DROPS the system message — the same filler '
        'cost $sysCost tokens in the system role vs $refCost in the user '
        'role (${(delivered * 100).round()}% delivered). Folding it into '
        'the user message so the character card still reaches the model',
      );
      return false;
    }
    if (delivered >= kSystemRoleHonoredRatio) {
      debugPrint(
        '[SystemRole] $identity delivers the system message '
        '($sysCost vs $refCost prompt tokens for the same filler)',
      );
      return true;
    }
    debugPrint(
      '[SystemRole] $identity delivered only '
      '${(delivered * 100).round()}% of the system filler — ambiguous, '
      'leaving it untested (attempt $attempt)',
    );
    return null;
  } catch (e) {
    debugPrint('[SystemRole] Probe failed on $identity: $e');
    return null;
  }
}

Future<int?> systemRoleProbePromptTokens(String baseUrl, SystemRoleProbeRun run, String system, String user) async {
  if (run.cancelled) return null;
  final client = http.Client();
  run.client = client;
  try {
    final response = await client
        .post(
          Uri.parse('$baseUrl/v1/chat/completions'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'model': 'koboldcpp',
            'stream': false,
            'max_tokens': 1,
            'temperature': 0.1,
            'messages': [
              {'role': 'system', 'content': system},
              {'role': 'user', 'content': user},
            ],
          }),
        )
        .timeout(kSystemRoleProbeTimeout);
    if (response.statusCode != 200) return null;
    final json = jsonDecode(response.body);
    if (json is! Map) return null;
    final usage = json['usage'];
    if (usage is! Map) return null;
    return (usage['prompt_tokens'] as num?)?.toInt();
  } finally {
    if (identical(run.client, client)) run.client = null;
    client.close();
  }
}

class SystemRoleProbeRun {
  bool cancelled = false;

  http.Client? client;

  void cancel() {
    cancelled = true;
    client?.close();
    client = null;
  }
}

String systemRoleIdentityFor({
  required String backendName,
  required String remoteModelName,
  required String? modelPath,
}) => '$backendName|$remoteModelName|${modelPath ?? ''}';

const String kSystemRoleProbeMarker =
    'This is an automated capability check from Front Porch AI. It measures '
    'whether this model actually receives system messages. No reply is '
    'needed and nothing here is part of any conversation.';

final String kSystemRoleProbeFiller = _kFiller * 10;

const String _kFiller =
    'The warden keeps a ring of iron keys and remembers every face that has '
    'passed the threshold of the hall. ';

const String _kProbePing = 'Reply with ok.';

const double kSystemRoleDroppedRatio = 0.25;
const double kSystemRoleHonoredRatio = 0.75;

const int kSystemRoleProbeMinRefTokens = 50;

const int kSystemRoleProbeMaxAttempts = 3;

const Duration kSystemRoleProbeRetryBackoff = Duration(seconds: 3);

const Duration kSystemRoleProbeTimeout = Duration(seconds: 60);

Object foldSystemIntoUserContent(String system, Object userContent) {
  if (userContent is String) return '$system\n\n$userContent';
  if (userContent is List) {
    final parts = List<Object?>.from(userContent);
    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      if (part is Map && part['type'] == 'text') {
        parts[i] = <String, Object>{...part.cast<String, Object>(), 'text': '$system\n\n${part['text'] ?? ''}'};
        return parts;
      }
    }
    return [
      <String, Object>{'type': 'text', 'text': system},
      ...parts,
    ];
  }
  return userContent;
}
