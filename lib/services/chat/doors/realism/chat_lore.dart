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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/storage_service.dart';

class ChatLore {
  ChatLore(this._g);

  final RealismGraph _g;

  final LorebookTimedEffects timedEffects = LorebookTimedEffects();

  Lorebook? _cachedGroupBook;
  String? _cachedGroupBookJson;
  bool _groupLorebookUnreadable = false;

  ChatSessionState get _session => _g.session;
  StorageService get _storageService => _g.deps.services.storage;

  late final LorebookScanner scanner = LorebookScanner(
    onNotify: _g.deps.notify,
    getEntryRefs: () => collectLoreRefs(inheritOverride: true),
    getRecentMessages: (count) {
      final includeNames = _storageService.lorebookSettings.includeNames;
      // Recency activation scans the speaker's view when one is set, so a
      // missed line cannot key a lore entry into their prompt.
      final source = _g.turnTranscript ?? _session.messages;
      final start = source.length > count ? source.length - count : 0;
      return [
        for (final m in source.sublist(start))
          if (!m.isStatusBanner)
            m.characterId == '__director__'
                ? m.toPromptHistoryLine()
                : (includeNames ? m.toPromptHistoryLine() : m.promptText),
      ];
    },
    getGlobalScanDepth: () => _storageService.lorebookSettings.scanDepth,
    getRecursiveScan: () => _storageService.lorebookSettings.recursiveScan,
    getMaxRecursionSteps: () =>
        _storageService.lorebookSettings.maxRecursionSteps,
    timedEffects: timedEffects,
    getChatLength: () => _session.messages.length,
    resolveKeyMacros: (key) {
      final ch =
          _session.activeCharacter ??
          (_session.groupCharacters.isNotEmpty
              ? _session.groupCharacters.first
              : null);
      if (ch == null) return key;
      return _g.deps.services.macros.resolve(
        key,
        _g.deps.doors.prompts().macroContext(ch),
        section: 'lorekeys',
      );
    },
  );

  late final LorebookInjector injector = LorebookInjector(
    getEntryRefs: () => collectLoreRefs(),
    getSettings: () => _storageService.lorebookSettings,
    isStickyActive: (e) =>
        timedEffects.isStickyActive(e, _session.messages.length),
  );

  List<LorebookEntry> activeGroupLoreEntries() {
    if (_session.activeGroup == null) return const [];
    final seen = <String>{};
    return [
      for (final e in injector.activeEntries(
        sessionSeed: _session.currentSessionId ?? '',
      ))
        if (seen.add(e.content)) e,
    ];
  }

  Lorebook? get _activeGroupLorebook {
    final raw = _session.activeGroup?.groupLorebook ?? '';
    if (_cachedGroupBookJson != raw) {
      _cachedGroupBookJson = raw;
      _groupLorebookUnreadable = false;
      try {
        _cachedGroupBook = parseGroupLorebookJson(raw);
      } catch (e) {
        _cachedGroupBook = null;
        _groupLorebookUnreadable = true;
        debugPrint(
          '[Lorebook] group "${_session.activeGroup?.name}" lorebook could '
          'not be read; its entries are left out: $e',
        );
      }
    }
    return _cachedGroupBook;
  }

  bool get groupLorebookUnreadable =>
      _activeGroupLorebook == null && _groupLorebookUnreadable;

  List<LorebookEntry> get groupLorebookEntries =>
      _activeGroupLorebook?.entries ?? const [];

  List<LoreEntryRef> collectLoreRefs({bool? inheritOverride}) {
    final group = _session.activeGroup;
    final worlds = _g.deps.services.worlds;
    final slots = _g.places.slots;
    final inherit =
        inheritOverride ?? (group?.inheritCharacterLorebooks ?? true);
    final scanning = inheritOverride == true;
    var characters = group != null
        ? _session.groupCharacters
        : (_session.activeCharacter != null
              ? [_session.activeCharacter!]
              : const <CharacterCard>[]);
    CharacterCard? speaker;
    if (!scanning && group != null) {
      speaker = _g.groups.workSpeakerCard();
      if (speaker == null) characters = const [];
    }
    return collectLoreEntryRefs(
      characters: characters,
      chatLorebook: timedEffects.chatLorebook,
      groupLorebook: _activeGroupLorebook,
      chatWorldIds: slots.allIds,
      settingChain: slots.primaryId == null
          ? const []
          : worlds.chainFor(slots.primaryId!),
      groupWorldNames: const [],
      resolveWorld: worlds.resolveWorld,
      inherit: inherit,
      speaker: speaker,
    );
  }
}
