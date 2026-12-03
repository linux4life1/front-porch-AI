// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/group_member_realism.dart';
import 'package:front_porch_ai/services/chat/item_card_journal.dart';
import 'package:front_porch_ai/services/chat/pending_item_intro.dart';
import 'package:front_porch_ai/services/chat/pockets.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';
import 'package:front_porch_ai/services/storage/settings/memory_settings.dart';

class PocketsLedger {
  PocketsLedger(
    this._scope, {
    required this.hostRecord,
    required this.setHostRecord,
    required this.originLibraryCardFor,
    required this.currentSessionId,
    required this.storyDayCount,
    required this.memorySettings,
    required this.itemCards,
    required this.chatSwitch,
  });

  final RealismScope _scope;

  final Pockets? Function() hostRecord;
  final void Function(Pockets) setHostRecord;
  final CharacterCard? Function(CharacterCard) originLibraryCardFor;
  final String? Function() currentSessionId;

  final bool Function() chatSwitch;

  final int Function() storyDayCount;
  final MemorySettings Function() memorySettings;
  final ItemCardJournal Function() itemCards;

  final Map<String, List<PendingItemIntro>> _pendingItemIntros = {};

  GroupChat? get _activeGroup => _scope.session.activeGroup;
  CharacterCard? get _activeCharacter => _scope.session.activeCharacter;
  List<CharacterCard> get _groupCharacters => _scope.session.groupCharacters;

  bool get pocketsFeatureEnabled => _scope.realismSettings().pocketsEnabled;

  Pockets? pocketsFor(String characterId) {
    if (!pocketsEnabledFor(characterId)) return null;
    if (_activeGroup == null) return hostRecord();
    return _scope.groups.members[characterId]?.pockets;
  }

  List<({String item, bool gift, PocketSection section})> takePendingIntros(String charId) {
    final list = _pendingItemIntros[charId]?.where((n) => n.session == currentSessionId()).toList();
    if (list == null || list.isEmpty) {
      return const <({String item, bool gift, PocketSection section})>[];
    }
    for (final n in list) {
      n.included = true;
    }
    return [for (final n in list) (item: n.item, gift: n.gift, section: n.section)];
  }

  bool pocketsEnabledFor(String characterId) {
    if (!pocketsFeatureEnabled) return false;
    CharacterCard? card;
    if (_activeGroup == null) {
      return chatSwitch();
    }
    for (final c in _groupCharacters) {
      if (_scope.characterIdFor(c) == characterId) {
        card = c;
        break;
      }
    }
    final seeded = _scope.groups.members[characterId]?.pocketsSwitch;
    if (seeded != null) return seeded;
    return cardPocketsDefault(card);
  }

  bool cardPocketsDefault(CharacterCard? card) {
    final ext = card?.frontPorchExtensions;
    if (ext != null) return ext.pocketsEnabled;
    if (card != null) {
      final library = originLibraryCardFor(card);
      final libExt = library?.frontPorchExtensions;
      if (libExt != null) return libExt.pocketsEnabled;
    }
    return true;
  }

  void seedMemberSwitchDefaults({required bool groupDefault}) {
    for (final c in _groupCharacters) {
      final id = _scope.characterIdFor(c);
      final bag = _scope.groups.members[id];
      if (bag != null && bag.pocketsSwitch != null) continue;
      _scope.groups.memberForWrite(id).pocketsSwitch = groupDefault && cardPocketsDefault(c);
    }
  }

  List<String> pocketTransferRoster(String speakerId) {
    if (!(_scope.realismSettings().pocketTransfersEnabled && _activeGroup != null)) {
      return const [];
    }
    return [
      for (final c in _groupCharacters)
        if (_scope.characterIdFor(c) != speakerId && pocketsEnabledFor(_scope.characterIdFor(c))) c.name,
    ];
  }

  bool pocketsWriteAllowed(String characterId) => !pocketsFeatureEnabled || pocketsEnabledFor(characterId);

  Future<void> addPocketItem(
    String characterId, {
    required PocketSection section,
    required String name,
    bool gift = false,
    bool correction = false,
  }) async {
    if (!pocketsEnabledFor(characterId)) return;
    final item = PocketItem.parseDisplay(name);
    if (item.isEmpty || isEmptyWardrobeRef(item.name)) return;
    final p = pocketsFor(characterId) ?? Pockets();
    p.expireSetAside(storyDayCount());
    final target = (!correction && gift) ? PocketSection.carrying : section;
    switch (target) {
      case PocketSection.worn:
        p.worn.add(item);
        while (p.worn.length > kMaxWorn) {
          p.worn.removeAt(0);
        }
      case PocketSection.carrying:
        p.carrying.add(item);
        while (p.carrying.length > kMaxCarrying) {
          p.carrying.removeAt(0);
        }
      case PocketSection.setAside:
        p.setAside.add(SetAsideItem(item, clothing: false, day: storyDayCount()));
        while (p.setAside.length > kMaxSetAside) {
          p.setAside.removeAt(0);
        }
    }
    setPocketsFor(characterId, p);
    if (!correction) {
      final queue = _pendingItemIntros[characterId] ??= [];
      queue.add(PendingItemIntro(item.display, gift: gift, section: target, session: currentSessionId()));
      while (queue.length > 3) {
        queue.removeAt(0);
      }
    }
    await _scope.saveChat();
    _scope.notify();
  }

  void dropConsumedItemIntros() {
    for (final list in _pendingItemIntros.values) {
      list.removeWhere((n) => n.included);
    }
  }

  Future<void> removePocketItem(String characterId, {required PocketSection section, required int index}) async {
    final p = pocketsFor(characterId);
    if (p == null) return;
    p.expireSetAside(storyDayCount());
    final String itemName;
    switch (section) {
      case PocketSection.worn:
        if (index < 0 || index >= p.worn.length) return;
        itemName = p.worn[index].name;
        p.worn.removeAt(index);
      case PocketSection.carrying:
        if (index < 0 || index >= p.carrying.length) return;
        itemName = p.carrying[index].name;
        p.carrying.removeAt(index);
      case PocketSection.setAside:
        if (index < 0 || index >= p.setAside.length) return;
        itemName = p.setAside[index].item.name;
        p.setAside.removeAt(index);
    }
    setPocketsFor(characterId, p);
    final queue = _pendingItemIntros[characterId];
    if (queue != null && itemName.isNotEmpty) {
      queue.removeWhere((n) {
        if (n.session != null && n.session != currentSessionId()) {
          return false;
        }
        return n.item == itemName || PocketItem.parseDisplay(n.item).name == itemName;
      });
    }
    await _scope.saveChat();
    if (itemName.isNotEmpty && memorySettings().journalEnabled && currentSessionId() != null) {
      try {
        await itemCards().retireFor(characterId, itemName);
      } catch (e) {
        debugPrint('[Journal] eraser item-card retire skipped: $e');
      }
    }
    _scope.notify();
  }

  void setPocketsFor(String characterId, Pockets p) {
    if (_activeGroup == null) {
      setHostRecord(p);
      return;
    }
    (_scope.groups.members[characterId] ??= GroupMemberRealism()).pockets = p;
  }

  static Pockets startingPocketsFor(CharacterCard c) => Pockets.fromJson(c.frontPorchExtensions?.inventory);

  void seedPocketsFromCards() {
    if (!pocketsFeatureEnabled) return;

    final speakers = _activeGroup == null ? [?_activeCharacter] : _groupCharacters;

    for (final c in speakers) {
      final id = _scope.characterIdFor(c);
      if (!pocketsEnabledFor(id)) continue;
      if (pocketsFor(id) != null) continue;
      final seed = startingPocketsFor(c);
      if (seed.isEmpty) continue;
      setPocketsFor(id, seed);
    }
  }
}
