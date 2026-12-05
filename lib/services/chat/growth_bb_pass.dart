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

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/llm_service.dart' show LlmToolCall;

import 'growth_boons_bogies.dart';
import 'growth_ops.dart';

class GrowthCope {
  const GrowthCope({required this.handle, this.sourcePositions = const []});

  final int handle;
  final List<int> sourcePositions;
}

typedef GrowthPassReply = ({List<GrowthOp> ops, List<GrowthCope> copes});

const GrowthPassReply kEmptyGrowthReply = (ops: [], copes: []);

final RegExp _ringTag = RegExp(r'<ring\b([^>]*?)(?:/>|>[\s\S]*?</ring>)', caseSensitive: false);
final RegExp _attr = RegExp('''(\\w+)\\s*=\\s*(?:"([^"]*)"|'([^']*)'|([^\\s"'/>]+))''');

const Set<String> _copeActions = {'cope', 'coped', 'coping', 'resist', 'resisted', 'overcame_moment'};

List<GrowthCope> parseGrowthCopes(String raw) {
  final copes = <GrowthCope>[];
  for (final match in _ringTag.allMatches(raw)) {
    final attrs = <String, String>{};
    for (final a in _attr.allMatches(match.group(1) ?? '')) {
      final value = a.group(2) ?? a.group(3) ?? a.group(4) ?? '';
      attrs[a.group(1)!.toLowerCase()] = value.trim();
    }
    final action = (attrs['action'] ?? '').trim().toLowerCase();
    if (!_copeActions.contains(action)) continue;
    final handle = int.tryParse(attrs['id'] ?? '');
    if (handle == null) continue;
    copes.add(GrowthCope(handle: handle, sourcePositions: parseGrowthPositions(attrs['src'])));
  }
  return copes;
}

const Map<String, dynamic> kGrowthCopeTool = {
  'type': 'function',
  'function': {
    'name': 'cope_with_ring',
    'description':
        'A bogey (flaw) had its moment in a NEW message in this window and '
        'the character handled it. Cite that message. Do not call this for a '
        'flaw the scene simply never touched.',
    'parameters': {
      'type': 'object',
      'properties': {
        'id': {'type': 'integer', 'description': 'The [N] handle of the bogey.'},
        'src': {
          'type': 'array',
          'items': {'type': 'integer'},
          'description': 'The #numbered message positions that show it.',
        },
      },
      'required': ['id', 'src'],
    },
  },
};

List<GrowthCope> parseGrowthToolCopes(List<LlmToolCall> calls) {
  final copes = <GrowthCope>[];
  for (final call in calls) {
    if (call.name != 'cope_with_ring') continue;
    final rawId = call.arguments['id'];
    final handle = rawId is int ? rawId : int.tryParse('$rawId'.trim());
    if (handle == null) continue;
    final src = call.arguments['src'];
    copes.add(
      GrowthCope(
        handle: handle,
        sourcePositions: src is List
            ? src.map((m) => m is int ? m : int.tryParse('$m')).whereType<int>().toList()
            : parseGrowthPositions(src is String ? src : null),
      ),
    );
  }
  return copes;
}

Map<String, List<int>> resolveGrowthCopes(
  List<GrowthCope> copes,
  List<GrowthRingData> activeRings, {
  required int windowStart,
  required int windowLength,
  required bool rewound,
}) {
  if (rewound) return const {};
  final end = windowStart + windowLength;
  final ids = <String, List<int>>{};
  for (final cope in copes) {
    if (cope.handle < 1 || cope.handle > activeRings.length) continue;
    final ring = activeRings[cope.handle - 1];
    if (!BoonsBogies.isBogey(ring)) continue;
    final inWindow = [
      for (final p in cope.sourcePositions)
        if (p >= windowStart && p < end) p,
    ];
    if (inWindow.isNotEmpty) {
      (ids[ring.id] ??= <int>[]).addAll(inWindow);
    }
  }
  return ids;
}

typedef GrowthBbView = ({List<GrowthRingData> shown, Set<String> frozenIds});

GrowthBbView growthBbView(List<GrowthRingData> allRings, {required bool bbOn}) {
  final active = allRings.where((r) => !r.retired);
  if (bbOn) return (shown: active.toList(), frozenIds: const {});
  return (
    shown: active.where((r) => !BoonsBogies.isBoonOrBogey(r)).toList(),
    frozenIds: {
      for (final r in active)
        if (BoonsBogies.isBoonOrBogey(r)) r.id,
    },
  );
}

List<GrowthOp> growthOpsForFrozen(List<GrowthOp> ops) => [
  for (final op in ops)
    if (!(op.action == GrowthOpAction.add && op.category == BoonsBogies.kCategoryBogey)) op,
];
