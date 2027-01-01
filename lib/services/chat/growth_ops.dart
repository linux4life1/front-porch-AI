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

import 'package:front_porch_ai/services/llm_service.dart' show LlmToolCall;

import 'growth_physics.dart';

enum GrowthOpAction { add, reinforce, revise, retire }

class GrowthOp {
  final GrowthOpAction action;

  final int? handle;

  final String category;

  final List<int> sourcePositions;

  final String text;

  final int? linkHandle;

  const GrowthOp({required this.action, this.handle, this.category = 'trait', this.sourcePositions = const [], this.text = '', this.linkHandle});
}

const List<String> kGrowthCategories = ['trait', 'stance', 'habit', 'skill', 'scar', 'bogey'];

final RegExp _ringTag = RegExp(r'<ring\b([^>]*?)(?:/>|>([\s\S]*?)</ring>)', caseSensitive: false);
final RegExp _attr = RegExp('''(\\w+)\\s*=\\s*(?:"([^"]*)"|'([^']*)'|([^\\s"'/>]+))''');

List<GrowthOp> parseGrowthOps(String raw) {
  final ops = <GrowthOp>[];
  for (final match in _ringTag.allMatches(raw)) {
    final attrs = <String, String>{};
    for (final a in _attr.allMatches(match.group(1) ?? '')) {
      final value = a.group(2) ?? a.group(3) ?? a.group(4) ?? '';
      attrs[a.group(1)!.toLowerCase()] = value.trim();
    }
    final action = _normalizeAction(attrs['action'], hasText: (match.group(2) ?? '').trim().isNotEmpty);
    if (action == null) continue;

    final handle = int.tryParse(attrs['id'] ?? '');
    var text = (match.group(2) ?? '').trim();
    if (text.length > GrowthPhysics.kRingMaxChars) {
      text = text.substring(0, GrowthPhysics.kRingMaxChars).trim();
    }

    switch (action) {
      case GrowthOpAction.add:
        if (text.isEmpty) continue;
        ops.add(
          GrowthOp(
            action: action,
            category: normalizeGrowthCategory(attrs['category']),
            sourcePositions: parseGrowthPositions(attrs['src']),
            text: text,
            linkHandle: int.tryParse(attrs['against'] ?? ''),
          ),
        );
        break;
      case GrowthOpAction.revise:
        if (handle == null || text.isEmpty) continue;
        ops.add(GrowthOp(action: action, handle: handle, text: text));
        break;
      case GrowthOpAction.reinforce:
        if (handle == null) continue;
        ops.add(GrowthOp(action: action, handle: handle, sourcePositions: parseGrowthPositions(attrs['src'])));
        break;
      case GrowthOpAction.retire:
        if (handle == null) continue;
        ops.add(GrowthOp(action: action, handle: handle));
        break;
    }
  }
  return ops;
}

GrowthOpAction? _normalizeAction(String? raw, {required bool hasText}) {
  switch ((raw ?? '').trim().toLowerCase()) {
    case 'add':
    case 'new':
    case 'create':
      return GrowthOpAction.add;
    case 'reinforce':
    case 'strengthen':
    case 'stronger':
      return GrowthOpAction.reinforce;
    case 'revise':
    case 'update':
    case 'edit':
      return GrowthOpAction.revise;
    case 'retire':
    case 'delete':
    case 'remove':
    case 'outgrown':
      return GrowthOpAction.retire;
    case '':
      return hasText ? GrowthOpAction.add : null;
    default:
      return null;
  }
}

String normalizeGrowthCategory(String? raw) {
  final c = (raw ?? '').trim().toLowerCase().replaceAll('-', '_');
  if (kGrowthCategories.contains(c)) return c;
  switch (c) {
    case 'relationship':
    case 'stance_toward_user':
    case 'attitude':
      return 'stance';
    case 'behavior':
    case 'behaviour':
    case 'routine':
      return 'habit';
    case 'ability':
    case 'boon':
    case 'knowledge':
      return 'skill';
    case 'wound':
    case 'trauma':
    case 'fear':
      return 'scar';
    case 'flaw':
    case 'weakness':
    case 'bogie':
      return 'bogey';
    default:
      return 'trait';
  }
}

List<int> parseGrowthPositions(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  return raw.split(RegExp(r'[,\s#]+')).map((s) => int.tryParse(s.trim())).whereType<int>().toList();
}

final RegExp _charMacro = RegExp(r'\{\{\s*char\s*\}\}', caseSensitive: false);
final RegExp _userMacro = RegExp(r'\{\{\s*user\s*\}\}', caseSensitive: false);

String resolveGrowthMacros(String text, {String? charName, required String userName}) {
  var out = text;
  if (charName != null && charName.isNotEmpty) {
    out = out.replaceAll(_charMacro, charName);
  }
  if (userName.isNotEmpty) {
    out = out.replaceAll(_userMacro, userName);
  }
  return out;
}

bool hasGrowthMacros(String text) => _charMacro.hasMatch(text) || _userMacro.hasMatch(text);

const List<Map<String, dynamic>> kGrowthTools = [
  {
    'type': 'function',
    'function': {
      'name': 'add_ring',
      'description':
          'Record ONE new way the character has grown or changed: a single '
          'third-person sentence describing a durable change, not a one-off '
          'event.',
      'parameters': {
        'type': 'object',
        'properties': {
          'content': {
            'type': 'string',
            'description':
                'The change, third person with {{char}}/{{user}} macros, at '
                'most 30 words.',
          },
          'category': {
            'type': 'string',
            'enum': kGrowthCategories,
            'description':
                'Follow the enabled categories. Use skill for a repeatable '
                'ability shown in action and bogey for a recurring costly '
                'reaction to a recognizable trigger.',
          },
          'src': {
            'type': 'array',
            'items': {'type': 'integer'},
            'description': 'The #numbered message positions that show it.',
          },
          'against': {
            'type': 'integer',
            'description':
                'Bogey only, optional: the [N] handle of the boon that '
                'pushes against this flaw.',
          },
        },
        'required': ['content', 'category', 'src'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'reinforce_ring',
      'description':
          'Mark an existing ring demonstrated again by the character. '
          'Cite at least one message from this window. For a boon cite '
          'actual use. For a bogey require worsening beyond recurrence.',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {'type': 'integer', 'description': 'The [N] handle of the ring that reappeared.'},
          'src': {
            'type': 'array',
            'items': {'type': 'integer'},
            'description': 'The #numbered message positions that show it.',
          },
        },
        'required': ['id', 'src'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'revise_ring',
      'description': 'Reword an existing ring whose description drifted.',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {'type': 'integer'},
          'content': {'type': 'string'},
        },
        'required': ['id', 'content'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'retire_ring',
      'description':
          'Retire a ring the character has outgrown or that events '
          'contradicted.',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {'type': 'integer'},
        },
        'required': ['id'],
      },
    },
  },
];

List<GrowthOp> parseGrowthToolCalls(List<LlmToolCall> calls) {
  final ops = <GrowthOp>[];

  int? intArg(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is int) return v;
    if (v is String) return int.tryParse(v.trim());
    return null;
  }

  String? strArg(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    return v is String ? v : '$v';
  }

  List<int> positions(dynamic v) {
    if (v is List) {
      return v.map((m) => m is int ? m : int.tryParse('$m')).whereType<int>().toList();
    }
    return parseGrowthPositions(v is String ? v : null);
  }

  for (final call in calls) {
    final args = call.arguments;
    switch (call.name) {
      case 'add_ring':
        var text = (strArg(args, 'content') ?? '').trim();
        if (text.isEmpty) continue;
        if (text.length > GrowthPhysics.kRingMaxChars) {
          text = text.substring(0, GrowthPhysics.kRingMaxChars).trim();
        }
        ops.add(
          GrowthOp(
            action: GrowthOpAction.add,
            category: normalizeGrowthCategory(strArg(args, 'category')),
            sourcePositions: positions(args['src']),
            text: text,
            linkHandle: intArg(args, 'against'),
          ),
        );
        break;
      case 'reinforce_ring':
        final handle = intArg(args, 'id');
        if (handle == null) continue;
        ops.add(GrowthOp(action: GrowthOpAction.reinforce, handle: handle, sourcePositions: positions(args['src'])));
        break;
      case 'revise_ring':
        final handle = intArg(args, 'id');
        var text = (strArg(args, 'content') ?? '').trim();
        if (handle == null || text.isEmpty) continue;
        if (text.length > GrowthPhysics.kRingMaxChars) {
          text = text.substring(0, GrowthPhysics.kRingMaxChars).trim();
        }
        ops.add(GrowthOp(action: GrowthOpAction.revise, handle: handle, text: text));
        break;
      case 'retire_ring':
        final handle = intArg(args, 'id');
        if (handle == null) continue;
        ops.add(GrowthOp(action: GrowthOpAction.retire, handle: handle));
        break;
      default:
        continue; // unknown tool — drop
    }
  }
  return ops;
}
