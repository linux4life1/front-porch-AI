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

class TraitKitEntry {
  const TraitKitEntry._raw({
    required this.kind,
    required this.text,
    required this.tier,
    required this.pinned,
    this.linkedTo,
  });

  factory TraitKitEntry({
    required String kind,
    required String text,
    String tier = tierEmerging,
    bool pinned = false,
    String? linkedTo,
  }) => TraitKitEntry._raw(
    kind: kind,
    text: text,
    tier: tier == tierEstablished ? tierDeveloping : tier,
    pinned: pinned,
    linkedTo: linkedTo,
  );

  static const String kindBoon = 'boon';
  static const String kindBogey = 'bogey';
  static const String tierEmerging = 'emerging';
  static const String tierDeveloping = 'developing';

  static const String tierEstablished = 'established';

  static const int maxEntries = 6;

  static const int maxTextChars = 160;

  final String kind;

  final String text;

  final String tier;

  final bool pinned;

  final String? linkedTo;

  bool get isBogey => kind == kindBogey;

  static String seedTierNameFor(String tier) => switch (tier) {
    tierDeveloping => 'Skilled',
    tierEstablished => 'Skilled',
    _ => 'Novice',
  };

  String get seedTierName => seedTierNameFor(tier);

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'text': text,
    'tier': tier,
    'pinned': pinned,
    if (linkedTo != null) 'linkedTo': linkedTo,
  };

  static Object? encode(List<TraitKitEntry> kit) => kit.isEmpty ? null : [for (final e in kit) e.toJson()];

  static List<TraitKitEntry> parse(Object? raw) {
    if (raw is! List) return const [];
    final kit = <TraitKitEntry>[];
    for (final v in raw) {
      if (kit.length >= maxEntries) break;
      if (v is! Map) continue;
      final kind = '${v['kind']}'.trim().toLowerCase();
      if (kind != kindBoon && kind != kindBogey) continue;
      var text = v['text'] is String ? (v['text'] as String).trim() : '';
      if (text.isEmpty) continue;
      if (text.length > maxTextChars) text = text.substring(0, maxTextChars);
      final rawTier = '${v['tier']}'.trim().toLowerCase();
      final tier = rawTier == tierDeveloping || rawTier == tierEstablished ? rawTier : tierEmerging;
      final linked = v['linkedTo'] is String ? (v['linkedTo'] as String).trim() : '';
      kit.add(
        TraitKitEntry(
          kind: kind,
          text: text,
          tier: tier,
          pinned: v['pinned'] is bool ? v['pinned'] as bool : kind == kindBogey && tier != tierEmerging,
          linkedTo: linked.isEmpty ? null : linked,
        ),
      );
    }
    return List.unmodifiable(kit);
  }

  String get kindLabel => isBogey ? 'Bogey' : 'Boon';

  static String? reviewLine(List<TraitKitEntry> kit) {
    if (kit.isEmpty) return null;
    return 'Boons & Bogies: ${kit.map((e) => '${e.kindLabel} ${e.text} (${e.seedTierName})').join('; ')}';
  }

  static String? groupWizardLine(List<TraitKitEntry> kit) {
    if (kit.isEmpty) return null;
    final bogies = kit.where((e) => e.isBogey).length;
    final boons = kit.length - bogies;
    String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    return 'Boons & Bogies: ${count(boons, 'boon', 'boons')}, '
        '${count(bogies, 'bogey', 'bogies')} — edit in the character editor';
  }

  static const String newChatsOffLine = 'New chats start with Boons & Bogies off.';
}
