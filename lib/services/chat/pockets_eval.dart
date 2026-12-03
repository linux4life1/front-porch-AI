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

import 'package:front_porch_ai/services/chat/pockets.dart';

class PocketsEval {
  final Future<String?> Function({
    required String debugLabel,
    required List<Map<String, dynamic>> tools,
    required String Function({required bool toolsMode}) buildPrompt,
  })
  fire;

  const PocketsEval({required this.fire});

  static List<Map<String, dynamic>> get tools => [
    {
      'type': 'function',
      'function': {
        'name': kPocketsTool,
        'description': 'Report changes to what the character is wearing or carrying.',
        'parameters': {
          'type': 'object',
          'properties': {
            'inventory_ops': {
              'type': 'array',
              'description': 'Every change this reply made. Empty when nothing changed.',
              'items': {
                'type': 'object',
                'properties': {
                  'op': {
                    'type': 'string',
                    'enum': [for (final k in PocketOpKind.values) k.name],
                  },
                  'item': {'type': 'string'},
                  'to': {'type': 'string', 'description': 'Who received it (give only).'},
                  'state': {'type': 'string', 'description': 'New condition (update), or what it became (transform).'},
                  'where': {
                    'type': 'string',
                    'description':
                        'Where it was put, if the scene says (setdown/drop): '
                        '"on the nightstand", "by the door".',
                  },
                },
                'required': ['op', 'item'],
              },
            },
          },
          'required': ['inventory_ops'],
        },
      },
    },
  ];

  static const kPocketsTool = 'report_inventory';

  static String wardrobeContext(String charName, Pockets current) {
    String list(String label, List<PocketItem> items) =>
        items.isEmpty ? '' : '$label: ${items.map((i) => i.display).join(', ')}\n';

    return 'You are keeping track of what $charName is wearing and carrying.\n\n'
        '${list('Currently wearing', current.worn)}'
        '${list('Currently carrying', current.carrying)}'
        '${current.setAside.isEmpty ? '' : 'Set aside nearby (still $charName\'s): '
                  '${current.setAside.map((e) => e.item.display).join(', ')}\n'}';
  }

  static String opsRubric({List<String> others = const []}) =>
      '\nWhat changed? Report ONLY changes that actually happened in the '
      'reply or the recent exchange below — not things they merely mentioned, '
      'remembered, wanted, or were offered and did not take. If nothing '
      'changed, report an empty list; that is the common answer and it is '
      'the right one.\n\n'
      'Each change is one op:\n'
      '  wear / remove — clothing put on or taken off. Undressing (for bed, '
      'a bath, a shower) is one remove per worn item, named as listed above — '
      'or a single remove of "clothes" to mean all of it. Wearing nothing is '
      'that remove — never a wear of an item named nothing, nude, or naked. '
      'Changing clothes is a remove for each thing that came off plus a wear '
      'for each thing that went on\n'
      '  pickup / drop — something taken up; or gone for GOOD (thrown away, '
      'lost, destroyed, given up). Taking back something set aside is a '
      'pickup; so is accepting something handed over — by the person they '
      'are talking to or by anyone else\n'
      '  setdown — put down nearby but still theirs: on the table, the '
      'nightstand, by the door. It can be taken back later. Use drop only '
      'when it is gone for good. Include "where" when the scene says '
      '("where": "on the nightstand")\n'
      '${others.isEmpty ? '  give — handed to someone else\n' : '  give — handed to someone else. Put their name in "to", spelled EXACTLY '
                'as it appears here: ${others.join(', ')}. If it went to anyone '
                'else — the person you are talking to, a passer-by, nobody in '
                'particular — leave "to" empty rather than guessing a name from '
                'that list.\n'}'
      '  update — the same item, new condition. Weather, wear and damage '
      'all count, not just food: ("state": "half-eaten"), a dress caught in '
      'the rain ("state": "rain-soaked"), armour after a fight '
      '("state": "dented"), boots after a road ("state": "mud-caked")\n'
      '  transform — the item BECAME something else ("item": "candy bar", '
      '"state": "sweet wrapper")\n\n'
      'Name items the way they are already listed above when they appear '
      'there, so the same thing is not recorded twice.\n\n';

  static String buildPrompt({
    required String charName,
    required Pockets current,
    required String reply,
    required String recentExchange,
    required bool toolsMode,
    List<String> others = const [],
  }) {
    return '${wardrobeContext(charName, current)}'
        '${opsRubric(others: others)}'
        'The reply:\n$reply\n\n'
        '${recentExchange.trim().isEmpty ? '' : 'Recent exchange for context:\n$recentExchange\n\n'}'
        '${toolsMode ? 'Report by calling the $kPocketsTool tool. Use ONLY the tool — no plain-text reply.' : 'Respond with ONLY a flat JSON object containing "inventory_ops" (an array). '
                  'Do NOT use markdown code blocks — return raw JSON only.'}';
  }

  static List<PocketOpReport> parseOps(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    Object? decoded;
    final firstBrace = raw.indexOf('{');
    final firstBracket = raw.indexOf('[');
    final objectFirst = firstBrace != -1 && (firstBracket == -1 || firstBrace < firstBracket);
    for (final pattern in objectFirst ? [r'\{[\s\S]*\}', r'\[[\s\S]*\]'] : [r'\[[\s\S]*\]', r'\{[\s\S]*\}']) {
      final m = RegExp(pattern).firstMatch(raw);
      if (m == null) continue;
      try {
        decoded = jsonDecode(m.group(0)!);
        break;
      } catch (_) { /* no-op */ }
    }
    if (decoded == null) return const [];
    final list = decoded is Map ? decoded['inventory_ops'] : decoded;
    return [for (final e in list is List ? list : const []) ?PocketOpReport.fromJson(e)];
  }

  Future<List<String>> evaluateAndApply({
    required String charName,
    required Pockets pockets,
    required String reply,
    required String recentExchange,
    List<String> others = const [],
    void Function(String to, PocketItem item)? onTransfer,
    int day = 0,
    List<PocketEvent>? events,
  }) async {
    if (reply.trim().isEmpty) return const [];
    pockets.expireSetAside(day);
    try {
      final raw = await fire(
        debugLabel: 'pockets',
        tools: tools,
        buildPrompt: ({required bool toolsMode}) => buildPrompt(
          charName: charName,
          current: pockets,
          reply: reply,
          recentExchange: recentExchange,
          toolsMode: toolsMode,
          others: others,
        ),
      );
      final ops = parseOps(raw);
      if (ops.isEmpty) return const [];
      return applyPocketOps(pockets, ops, onTransfer: onTransfer, day: day, events: events);
    } catch (e) {
      debugPrint('[Pockets] eval failed, record unchanged: $e');
      return const [];
    }
  }
}
