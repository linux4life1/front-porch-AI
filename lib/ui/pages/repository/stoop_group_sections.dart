// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:front_porch_ai/ui/pages/repository/stoop_card_sections.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_collapsible.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_glass.dart';

List<Widget> stoopGroupOverview(BuildContext context, Map<String, dynamic> card, String name) {
  final to = (card['turn_order'] ?? card['turnOrder'] ?? 'roundRobin').toString();
  final mode = to == 'random' ? 'Random' : 'Round Robin';
  final rawMembers = card['raw_member_data'];
  final altMembers = card['members'];
  final members = rawMembers is List
      ? rawMembers
      : altMembers is List
      ? altMembers
      : const [];
  String s(String key) => stoopResolveMacros((card[key] ?? '').toString(), name);
  return [
    stoopTextSection(context, 'Group', '$mode · ${members.length} character${members.length == 1 ? '' : 's'}'),
    stoopTextSection(context, 'Group scenario', s('scenario')),
    stoopTextSection(context, 'Group greeting', s('first_message')),
    stoopGroupDynamicsSection(context, card),
    _groupLorebookSection(context, card, name),
    stoopTextSection(context, 'Group system prompt', s('system_prompt')),
  ];
}

Widget stoopGroupDynamicsSection(BuildContext context, Map<String, dynamic> card) {
  final blob =
      _asMap(card['default_member_realism_state']) ??
      _asMap(card['baseline_realism_state']) ??
      _asMap(card['realism_state']);
  final perChar = _asMap(blob?['perChar']);
  if (perChar == null || perChar.isEmpty) return const SizedBox.shrink();
  final names = _groupMemberNames(card);
  String nm(String id) => names[id] ?? id;

  final rows = <Widget>[];
  for (final entry in perChar.entries) {
    final b = _asMap(entry.value) ?? const {};
    final bond = b['affection'] ?? b['short_term_bond'] ?? b['bond'] ?? 0;
    final trust = b['trust'] ?? b['trust_level'] ?? 0;
    final emotion = (b['emotion'] ?? '').toString();
    final rel = _asMap(b['relationships']) ?? const {};
    rows.add(
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              nm(entry.key),
              style: TextStyle(color: stoopCream2(context), fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 2),
            Text(
              'Bond $bond · Trust $trust'
              '${emotion.isNotEmpty ? ' · $emotion' : ''}',
              style: TextStyle(color: stoopMute(context), fontSize: 13),
            ),
            for (final r in rel.entries)
              Padding(
                padding: const EdgeInsets.only(left: 12, top: 2),
                child: Text(
                  '→ ${nm(r.key)}: ${_relationshipText(r.value)}',
                  style: TextStyle(color: stoopMute(context), fontSize: 12.5),
                ),
              ),
          ],
        ),
      ),
    );
  }
  return StoopCollapsible(
    title: 'Group dynamics (pre-seeded)',
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows),
  );
}

Widget _groupLorebookSection(BuildContext context, Map<String, dynamic> card, String name) {
  final lb = _asMap(card['group_lorebook']);
  final rawEntries = lb?['entries'];
  final entries = rawEntries is List ? rawEntries.whereType<Map>().toList() : const <Map>[];
  if (entries.isEmpty) return const SizedBox.shrink();
  return stoopLorebookEntries(context, 'Group lorebook (${entries.length})', entries, name);
}

String _relationshipText(dynamic v) {
  final m = _asMap(v);
  if (m != null) {
    final feeling = m['feeling'] ?? m['affection'] ?? m['bond'] ?? m['value'];
    return feeling?.toString() ?? m.toString();
  }
  return v?.toString() ?? '';
}

Map<String, String> _groupMemberNames(Map<String, dynamic> card) {
  final out = <String, String>{};
  final rmd = card['raw_member_data'];
  if (rmd is List) {
    for (final m in rmd) {
      if (m is Map) {
        final id = (m['_original_stable_id'] ?? '').toString();
        final nm = (m['name'] ?? '').toString();
        if (id.isNotEmpty && nm.isNotEmpty) out[id] = nm;
      }
    }
  }
  return out;
}

Map<String, dynamic>? _asMap(dynamic v) {
  if (v is Map) return Map<String, dynamic>.from(v);
  if (v is String && v.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(v);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) { /* no-op */ }
  }
  return null;
}
