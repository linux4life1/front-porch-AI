// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/database/database.dart' show JournalMemoryData;
import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'speaker_history.dart';

/// A reversible exclusion on the selected variant. Restoring removes only
/// this card's exclusion and can never grant attendance at a missed scene.
extension PovControls on ChatService {
  // A hand correction supersedes a summary made with the previous card.
  // Leave other owners and the shared transcript untouched.
  Future<void> invalidatePovRecap(String session, String owner) async {
    if (currentSessionId != session || activeGroup == null) return;
    final member = realism.groups.members[owner];
    if (member == null) return;
    turnEngine.bumpMemoryEpoch();
    final state = member.povMemory;
    if (state.remove('journal') != null) {
      member.povMemory = state;
      await sessionStore.save();
    }
  }

  // Deleting or revising a cited card must never silently reveal its
  // sources. Offer an explicit recovery for the surviving exclusions.
  Map<int, Set<String>> orphanedSources(String owner, List<JournalMemoryData> cards) {
    if (activeGroup == null) return {};
    final receipts = {
      for (final card in cards)
        if (card.characterId == owner) card.id: decodeReceiptIds(card.sourceMessageIds).toSet(),
    };
    final lost = <int, Set<String>>{};
    final rows = messages;
    for (var i = 0; i < rows.length; i++) {
      final hidden = rows[i].activeMetadata?['povHidden'];
      final ids = hidden is Map ? hidden[owner] : null;
      if (ids is! List) continue;
      for (final id in ids.whereType<String>()) {
        if (receipts[id]?.contains(i) != true) (lost[i] ??= {}).add(id);
      }
    }
    return lost;
  }

  Future<bool> restoreOrphanedSources(String session, String owner) async {
    bool ready() => session == currentSessionId && activeGroup != null &&
        groupCharacters.any((c) => realism.session.characterIdFor(c) == owner) &&
        !isTurnBusy && !isSummaryGenerating && !isGrowthPassRunning;
    if (!ready()) return false;
    await sessionStore.window.awaitHistoryHydrated();
    final cards = await journalStore.cardsFor(session, owner);
    if (!ready()) return false;
    final lost = orphanedSources(owner, cards);
    if (lost.isEmpty) return false;
    return _updateSources(owner, lost, false);
  }

  bool povHidden(JournalMemoryData card) {
    final rows = messages;
    return decodeReceiptIds(card.sourceMessageIds).any((i) {
      if (i < 0 || i >= rows.length) return false;
      final hidden = rows[i].activeMetadata?['povHidden'];
      final ids = hidden is Map ? hidden[card.characterId] : null;
      return ids is List && ids.contains(card.id);
    });
  }

  Future<bool> setPovHidden(JournalMemoryData card, bool hidden) async {
    final session = card.sessionId;
    final owner = card.characterId;
    bool available() =>
        activeGroup != null &&
        session == currentSessionId &&
        (!hidden || realism.deps.services.storage.memorySettings.groupPresenceContextEnabled) &&
        groupCharacters.any((c) => realism.session.characterIdFor(c) == owner) &&
        !isTurnBusy &&
        !isSummaryGenerating &&
        !isGrowthPassRunning;
    if (!available()) return false;
    await sessionStore.window.awaitHistoryHydrated();
    final live = await journalStore.findCardById(card.id);
    if (!available() ||
        live == null ||
        live.sessionId != session ||
        live.characterId != owner ||
        live.sourceMessageIds != card.sourceMessageIds ||
        live.content != card.content) {
      return false;
    }
    final rows = messages;
    final positions = decodeReceiptIds(live.sourceMessageIds);
    if (positions.isEmpty || positions.any((p) => p < 0 || p >= rows.length)) {
      return false;
    }
    final check = SpeakerHistory(
      sessionId: session,
      speakerId: owner,
      messages: rows,
      visible: List.filled(rows.length, true),
    );
    if (hidden && !check.citationsVisible(live.sourceMessageIds, live.metadata)) return false;
    return _updateSources(owner, {for (final p in positions) p: {card.id}}, hidden);
  }

  Future<bool> _updateSources(String owner, Map<int, Set<String>> changes, bool hidden) async {
    turnEngine.bumpMemoryEpoch();
    final rows = messages;
    for (final entry in changes.entries) {
      final p = entry.key;
      final meta = Map<String, dynamic>.of(rows[p].activeMetadata ?? {});
      final old = meta['povHidden'];
      final exclusions = old is Map ? Map<String, dynamic>.from(old) : <String, dynamic>{};
      final ids = exclusions[owner];
      final next = ids is List ? ids.whereType<String>().toSet() : <String>{};
      if (hidden) {
        next.addAll(entry.value);
      } else {
        next.removeAll(entry.value);
      }
      if (next.isEmpty) {
        exclusions.remove(owner);
      } else {
        exclusions[owner] = next.toList();
      }
      if (exclusions.isEmpty) {
        meta.remove('povHidden');
      } else {
        meta['povHidden'] = exclusions;
      }
      rows[p].activeMetadata = meta;
    }
    // The next request validates the changed token prefix. forgetChat
    // is reserved for permanently deleted sessions.
    await sessionStore.save(replaceAll: true);
    realism.deps.notify();
    return true;
  }
}
