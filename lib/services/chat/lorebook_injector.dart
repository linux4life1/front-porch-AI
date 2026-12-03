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

import 'dart:math';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/lorebook_collection.dart';
import 'package:front_porch_ai/services/chat/lorebook_matcher.dart';
import 'package:front_porch_ai/services/storage/settings/lorebook_settings.dart';

class LoreDepthEntry {
  final int depth;
  final int? role;
  final String content;
  const LoreDepthEntry({required this.depth, required this.content, this.role});
}

const int kDepthLoreMaxFromEnd = 8;

List<String> spliceDepthLore(List<String> lines, List<LoreDepthEntry> depthLore) {
  final split = spliceDepthLoreSplit(lines, depthLore, tailCount: 0);
  return [...split.body, ...split.tail];
}

({List<String> body, List<String> tail}) spliceDepthLoreSplit(
  List<String> lines,
  List<LoreDepthEntry> depthLore, {
  required int tailCount,
}) {
  final cut = lines.length - tailCount.clamp(0, lines.length);
  if (depthLore.isEmpty) {
    return (body: lines.sublist(0, cut), tail: lines.sublist(cut));
  }
  final atFromEnd = <int, List<String>>{};
  for (final d in depthLore) {
    final maxFromEnd = lines.length < kDepthLoreMaxFromEnd ? lines.length : kDepthLoreMaxFromEnd;
    final clamped = d.depth > maxFromEnd ? maxFromEnd : d.depth;
    atFromEnd.putIfAbsent(clamped, () => []).add(d.content);
  }
  final out = <String>[];
  var split = 0;
  for (var i = 0; i <= lines.length; i++) {
    final insert = atFromEnd[lines.length - i];
    if (insert != null) out.addAll(insert);
    if (i == cut) split = out.length;
    if (i < lines.length) out.add(lines[i]);
  }
  return (body: out.sublist(0, split), tail: out.sublist(split));
}

class LoreInjectionResult {
  final String beforeChar;
  final String afterChar;
  final String authorNoteTop;
  final String authorNoteBottom;
  final String examplesTop;
  final String examplesBottom;
  final List<LoreDepthEntry> depthEntries;

  final List<String> overflowDropped;

  final List<String> injected;

  final int budgetTokens;

  const LoreInjectionResult({
    this.beforeChar = '',
    this.afterChar = '',
    this.authorNoteTop = '',
    this.authorNoteBottom = '',
    this.examplesTop = '',
    this.examplesBottom = '',
    this.depthEntries = const [],
    this.overflowDropped = const [],
    this.injected = const [],
    this.budgetTokens = 0,
  });

  int get approxTokens {
    var chars =
        beforeChar.length +
        afterChar.length +
        authorNoteTop.length +
        authorNoteBottom.length +
        examplesTop.length +
        examplesBottom.length;
    for (final d in depthEntries) {
      chars += d.content.length;
    }
    return (chars / 4).ceil();
  }

  bool get isEmpty =>
      beforeChar.isEmpty &&
      afterChar.isEmpty &&
      authorNoteTop.isEmpty &&
      authorNoteBottom.isEmpty &&
      examplesTop.isEmpty &&
      examplesBottom.isEmpty &&
      depthEntries.isEmpty;
}

class LorebookInjector {
  final List<LoreEntryRef> Function() getEntryRefs;
  final LorebookSettings Function() getSettings;

  final bool Function(LorebookEntry entry) isStickyActive;

  LorebookInjector({required this.getEntryRefs, required this.getSettings, this.isStickyActive = _never});

  static bool _never(LorebookEntry e) => false;

  List<LoreEntryRef> _activeRefs() {
    final seen = <LorebookEntry>{};
    return [
      for (final ref in getEntryRefs())
        if ((ref.entry.enabled && (ref.entry.isTriggered || ref.entry.constant || isStickyActive(ref.entry))) &&
            seen.add(ref.entry))
          ref,
    ];
  }

  List<LorebookEntry> activeEntries({required String sessionSeed}) {
    return [for (final ref in _groupFiltered(_activeRefs(), sessionSeed)) ref.entry];
  }

  List<LoreEntryRef> _groupFiltered(List<LoreEntryRef> active, String sessionSeed) {
    final groups = <String, List<LoreEntryRef>>{};
    for (final ref in active) {
      if (ref.entry.group.isEmpty) continue;
      for (final g in ref.entry.group.split(',')) {
        final name = g.trim();
        if (name.isEmpty) continue;
        groups.putIfAbsent(name, () => []).add(ref);
      }
    }
    if (groups.isEmpty) return active;

    final excluded = <LorebookEntry>{};
    groups.forEach((name, members) {
      if (members.length < 2) return;
      final winner = _pickGroupWinner(name, members, sessionSeed);
      for (final m in members) {
        if (!identical(m.entry, winner.entry)) excluded.add(m.entry);
      }
    });

    return [
      for (final ref in active)
        if (!excluded.contains(ref.entry)) ref,
    ];
  }

  LoreEntryRef _pickGroupWinner(String groupName, List<LoreEntryRef> members, String sessionSeed) {
    LoreEntryRef highestOrder(Iterable<LoreEntryRef> refs) =>
        refs.reduce((a, b) => b.entry.order > a.entry.order ? b : a);

    final sticky = members.where((m) => isStickyActive(m.entry));
    if (sticky.isNotEmpty) return highestOrder(sticky);

    members = _collapseChainRanks(groupName, members, sessionSeed);
    if (members.length == 1) return members.single;

    return _pickGroupWinnerTail(groupName, members, sessionSeed);
  }

  List<LoreEntryRef> _collapseChainRanks(String groupName, List<LoreEntryRef> members, String sessionSeed) {
    final byChain = <String, List<LoreEntryRef>>{};
    for (final m in members) {
      final chainId = m.chainId;
      if (chainId == null || m.placeRank == null) continue;
      byChain.putIfAbsent(chainId, () => []).add(m);
    }
    final contested = byChain.values.where((g) => g.length >= 2).toList();
    if (contested.isEmpty) return members;
    final survivors = <LoreEntryRef>{};
    for (final chain in contested) {
      var best = chain.first.placeRank!;
      for (final m in chain.skip(1)) {
        if (m.placeRank! < best) best = m.placeRank!;
      }
      final nearest = chain.where((m) => m.placeRank == best).toList();
      if (nearest.length == 1) {
        survivors.add(nearest.single);
      } else {
        survivors.add(_pickGroupWinnerTail(groupName, nearest, sessionSeed));
      }
    }
    return [
      for (final m in members)
        if (m.chainId == null || survivors.contains(m)) m,
    ];
  }

  LoreEntryRef _pickGroupWinnerTail(String groupName, List<LoreEntryRef> members, String sessionSeed) {
    final override = members.where((m) => m.entry.groupOverride);
    if (override.isNotEmpty) {
      return override.reduce((a, b) => b.entry.order > a.entry.order ? b : a);
    }
    final scoring = members.where((m) => m.entry.useGroupScoring ?? false);
    if (scoring.isNotEmpty) {
      var best = members.first;
      for (final m in members.skip(1)) {
        if (m.entry.lastMatchScore > best.entry.lastMatchScore) best = m;
      }
      return best;
    }
    final membershipKey = (members.map((m) => loreEntryHash(m.entry)).toList()..sort()).join(',');
    final rng = Random(fnv1a32('$sessionSeed|$groupName|$membershipKey'));
    final totalWeight = members.fold<int>(0, (sum, m) => sum + (m.entry.groupWeight > 0 ? m.entry.groupWeight : 1));
    var roll = rng.nextInt(totalWeight);
    for (final m in members) {
      roll -= m.entry.groupWeight > 0 ? m.entry.groupWeight : 1;
      if (roll < 0) return m;
    }
    return members.last;
  }

  LoreInjectionResult buildInjection({required String sessionSeed, required int contextSize}) {
    final settings = getSettings();
    final pctBudgetEarly = (contextSize * settings.budgetPercent / 100).round();
    final effectiveBudget = settings.budgetCap > 0 ? min(pctBudgetEarly, settings.budgetCap) : pctBudgetEarly;
    final filtered = _groupFiltered(_activeRefs(), sessionSeed);
    if (filtered.isEmpty) {
      return LoreInjectionResult(budgetTokens: effectiveBudget);
    }

    final fillOrder = List<LoreEntryRef>.of(filtered)
      ..sort((a, b) {
        final sa = isStickyActive(a.entry) ? 1 : 0;
        final sb = isStickyActive(b.entry) ? 1 : 0;
        if (sa != sb) return sb - sa;
        return b.entry.order.compareTo(a.entry.order);
      });

    final budget = effectiveBudget;

    final included = <LoreEntryRef>[];
    final overflow = <String>[];
    final seenContent = <String>{};
    final perBookUsed = <Lorebook, int>{};
    var used = 0;
    for (final ref in fillOrder) {
      final content = ref.entry.injectableContent;
      if (content.isEmpty) continue;
      if (!seenContent.add(content)) continue; // legacy content dedup
      final tokens = (content.length / 4).ceil();
      if (!ref.entry.ignoreBudget) {
        final bookCap = ref.book.tokenBudget;
        final bookUsed = perBookUsed[ref.book] ?? 0;
        if (used + tokens > budget || (bookCap != null && bookUsed + tokens > bookCap)) {
          overflow.add(ref.entry.displayName);
          continue;
        }
        used += tokens;
        perBookUsed[ref.book] = bookUsed + tokens;
      }
      included.add(ref);
    }

    final byPosition = <int, List<LoreEntryRef>>{};
    for (final ref in included) {
      final pos = ref.entry.position == 7 ? 0 : ref.entry.position;
      byPosition.putIfAbsent(pos, () => []).add(ref);
    }
    List<String> bucket(int pos) {
      final refs = byPosition[pos];
      if (refs == null) return const [];
      final stable = List<LoreEntryRef>.of(refs);
      final indexed = stable.asMap().entries.toList()
        ..sort((a, b) {
          final byOrder = a.value.entry.order.compareTo(b.value.entry.order);
          return byOrder != 0 ? byOrder : a.key.compareTo(b.key);
        });
      return [for (final e in indexed) e.value.entry.injectableContent];
    }

    String joined(int pos, {String frame = ''}) {
      final parts = bucket(pos);
      if (parts.isEmpty) return '';
      final body = parts.join('\n');
      return frame.isEmpty ? '$body\n' : '$frame\n$body\n';
    }

    return LoreInjectionResult(
      beforeChar: joined(0, frame: 'Context Info:'),
      afterChar: joined(1),
      authorNoteTop: joined(2),
      authorNoteBottom: joined(3),
      examplesTop: joined(5),
      examplesBottom: joined(6),
      depthEntries: [
        for (final ref in (byPosition[4] ?? const <LoreEntryRef>[]))
          LoreDepthEntry(
            depth: ref.entry.depth < 0 ? 0 : ref.entry.depth,
            role: ref.entry.role,
            content: ref.entry.injectableContent,
          ),
      ],
      overflowDropped: overflow,
      injected: [for (final ref in included) '${ref.entry.displayName} (${ref.sourceLabel})'],
      budgetTokens: effectiveBudget,
    );
  }
}
