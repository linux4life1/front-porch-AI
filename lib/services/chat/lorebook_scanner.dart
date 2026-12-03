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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/lorebook_collection.dart';
import 'package:front_porch_ai/services/chat/lorebook_matcher.dart';
import 'package:front_porch_ai/services/chat/lorebook_timed_effects.dart';

class LorebookScanner {
  final VoidCallback onNotify;
  final List<LoreEntryRef> Function() getEntryRefs;

  final List<String> Function(int count) getRecentMessages;

  final int Function() getGlobalScanDepth;

  final bool Function() getRecursiveScan;

  final int Function() getMaxRecursionSteps;

  final LorebookTimedEffects? timedEffects;

  final int Function() getChatLength;

  final String Function(String key)? resolveKeyMacros;

  static const int _kRecursionHardCap = 10;

  final Random _rng;

  LorebookScanner({
    required this.onNotify,
    required this.getEntryRefs,
    this.getRecentMessages = _noMessages,
    this.getGlobalScanDepth = _defaultScanDepth,
    this.getRecursiveScan = _falseFn,
    this.getMaxRecursionSteps = _zeroFn,
    this.timedEffects,
    this.getChatLength = _zeroFn,
    this.resolveKeyMacros,
    Random? rng,
  }) : _rng = rng ?? Random();

  static List<String> _noMessages(int count) => const [];
  static int _defaultScanDepth() => 1;
  static bool _falseFn() => false;
  static int _zeroFn() => 0;

  List<LoreEntryRef> _distinctRefs() {
    final seen = <LorebookEntry>{};
    return [
      for (final ref in getEntryRefs())
        if (seen.add(ref.entry)) ref,
    ];
  }

  void scanLatest() {
    final buffers = <int, String>{};
    String bufferFor(int depth) => buffers.putIfAbsent(depth, () => getRecentMessages(depth).join('\n'));

    final refs = _distinctRefs();
    final chatLength = getChatLength();
    timedEffects?.tick(chatLength, [for (final r in refs) r.entry]);

    final failedRolls = <LorebookEntry>{};

    bool changed = false;
    for (final ref in refs) {
      final entry = ref.entry;

      if (entry.enabled && timedEffects != null && timedEffects!.isStickyActive(entry, chatLength)) {
        if (!entry.isTriggered) {
          entry.isTriggered = true;
          changed = true;
        }
        if (entry.remainingDepth < entry.stickyDepth) {
          entry.remainingDepth = entry.stickyDepth;
        }
        continue;
      }

      final depth = entry.scanDepth ?? ref.book.scanDepth ?? getGlobalScanDepth();
      if (depth <= 0) continue;
      if (_scanEntryAgainst(entry, bufferFor(depth.clamp(1, 100)), failedRolls: failedRolls, chatLength: chatLength)) {
        changed = true;
      }
    }

    if (_runRecursionSweeps(refs, failedRolls)) changed = true;

    if (changed) {
      onNotify();
    }
  }

  bool _runRecursionSweeps(List<LoreEntryRef> refs, Set<LorebookEntry> failedRolls) {
    final globalOn = getRecursiveScan();
    bool eligibleBook(LoreEntryRef ref) => globalOn || (ref.book.recursiveScanning ?? false);
    if (!refs.any(eligibleBook)) return false;

    final maxSteps = getMaxRecursionSteps();
    final cap = maxSteps <= 0 ? _kRecursionHardCap : (maxSteps > _kRecursionHardCap ? _kRecursionHardCap : maxSteps);

    final delayedLevels = refs.map((r) => r.entry.delayUntilRecursion).where((l) => l > 0).toSet().toList()..sort();

    bool anyActivated = false;
    var level = 1;
    for (var step = 0; step < cap; step++) {
      final buffer = [
        for (final ref in refs)
          if (ref.entry.enabled && (ref.entry.isTriggered || ref.entry.constant) && !ref.entry.preventRecursion)
            ref.entry.injectableContent,
      ].join('\n');
      if (buffer.isEmpty) break;

      bool sweepActivated = false;
      final chatLength = getChatLength();
      for (final ref in refs) {
        final e = ref.entry;
        if (!eligibleBook(ref)) continue;
        if (e.isTriggered || e.constant) continue;
        if (e.excludeRecursion) continue;
        if (e.delayUntilRecursion > level) continue;
        if (_scanEntryAgainst(e, buffer, failedRolls: failedRolls, recursionLevel: level, chatLength: chatLength)) {
          sweepActivated = true;
        }
      }

      if (sweepActivated) {
        anyActivated = true;
        continue;
      }
      final next = delayedLevels.where((l) => l > level).fold<int>(0, (a, l) => a == 0 ? l : a);
      if (next == 0) break;
      level = next;
    }
    return anyActivated;
  }

  Set<LorebookEntry> previewTriggers(String draft) {
    final hits = <LorebookEntry>{};
    if (draft.trim().isEmpty) return hits;
    for (final ref in _distinctRefs()) {
      final entry = ref.entry;
      if (!entry.enabled || entry.constant || entry.isTriggered) continue;
      if (entry.delayUntilRecursion > 0) continue;
      bool matches(String rawKey) {
        final key = (resolveKeyMacros != null && rawKey.contains('{{')) ? resolveKeyMacros!(rawKey) : rawKey;
        return keyMatchesText(
          key,
          draft,
          caseSensitive: entry.caseSensitive ?? false,
          matchWholeWords: entry.matchWholeWords,
          forceRegex: entry.useRegex,
        );
      }

      if (entry.keys.any(matches) && secondaryLogicSatisfied(entry, matches)) {
        hits.add(entry);
      }
    }
    return hits;
  }

  void scanLorebook(String text) {
    bool changed = false;
    final failedRolls = <LorebookEntry>{};
    for (final ref in _distinctRefs()) {
      if (_scanEntryAgainst(ref.entry, text, failedRolls: failedRolls)) {
        changed = true;
      }
    }
    if (changed) {
      onNotify();
    }
  }

  bool _scanEntryAgainst(
    LorebookEntry entry,
    String text, {
    required Set<LorebookEntry> failedRolls,
    int recursionLevel = 0,
    int chatLength = 0,
  }) {
    if (!entry.enabled) return false;
    if (entry.delay > 0 && chatLength < entry.delay) return false;
    if (timedEffects != null && timedEffects!.isOnCooldown(entry, chatLength)) {
      return false;
    }
    if (entry.delayUntilRecursion > 0 && recursionLevel == 0) return false;

    bool matches(String rawKey) {
      final key = (resolveKeyMacros != null && rawKey.contains('{{')) ? resolveKeyMacros!(rawKey) : rawKey;
      return keyMatchesText(
        key,
        text,
        caseSensitive: entry.caseSensitive ?? false,
        matchWholeWords: entry.matchWholeWords,
        forceRegex: entry.useRegex,
      );
    }

    if (!entry.keys.any(matches)) return false;
    if (!secondaryLogicSatisfied(entry, matches)) return false;

    if (!entry.isTriggered && entry.useProbability && entry.probability < 100) {
      if (failedRolls.contains(entry)) return false;
      if (_rng.nextInt(100) >= entry.probability) {
        failedRolls.add(entry);
        return false;
      }
    }

    final newlyTriggered = !entry.isTriggered;
    entry.isTriggered = true;
    entry.remainingDepth = entry.stickyDepth;
    entry.lastMatchScore = entry.keys.where(matches).length + entry.secondaryKeys.where(matches).length;
    if (newlyTriggered) {
      timedEffects?.recordActivation(entry, chatLength);
    }
    return newlyTriggered;
  }

  bool matchKeyword(String key, String text) => keyMatchesText(key.toLowerCase(), text.toLowerCase());

  void decrementLoreDepthForEntries(Set<LorebookEntry> entriesToDecrement) {
    if (entriesToDecrement.isEmpty) return;
    bool changed = false;

    for (final entry in entriesToDecrement) {
      if (entry.isTriggered && !entry.constant) {
        entry.remainingDepth--;
        if (entry.remainingDepth <= 0) {
          entry.isTriggered = false;
          changed = true;
        }
      }
    }

    if (changed) {
      onNotify();
    }
  }

  void resetLorebookTriggerState() {
    timedEffects?.reset();
    for (final ref in _distinctRefs()) {
      if (!ref.entry.constant) {
        ref.entry.isTriggered = false;
        ref.entry.remainingDepth = 0;
      }
    }
  }
}
