// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/episode_crumb_minter.dart' show WorkFields;
import 'package:front_porch_ai/services/chat/group_member_realism.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';

class GroupRealismStore {
  GroupRealismStore({
    required this.isGroup,
    required this.groupCharacters,
    required this.characterIdFor,
    required this.hostId,
    required this.activeCharacter,
    required this.isGenerating,
    required this.nextCharacter,
    required this.workFieldsFor,
    this.chatRealism,
    this.chatNeeds,
    this.chatObjectives,
    this.chatBb,
  });

  final bool Function()? chatRealism;
  final bool Function()? chatNeeds;
  final bool Function()? chatObjectives;

  final bool Function()? chatBb;

  final bool Function() isGroup;
  final List<CharacterCard> Function() groupCharacters;
  final String Function(CharacterCard) characterIdFor;

  final String Function() hostId;
  final CharacterCard? Function() activeCharacter;
  final bool Function() isGenerating;

  final CharacterCard? Function() nextCharacter;
  final WorkFields Function(CharacterCard) workFieldsFor;

  Map<String, GroupMemberRealism> members = {};

  bool afterglowOn = true;

  Future<void> memberExtWrites = Future<void>.value();

  bool afterglowOnFor(String? id) {
    final own = id == null ? null : members[id]?.afterglowSwitch;
    if (own != null) return own;
    if (!afterglowOn) return false;
    for (final c in groupCharacters()) {
      if (characterIdFor(c) == id) {
        return c.frontPorchExtensions?.afterglowEnabled ?? true;
      }
    }
    return true;
  }

  bool realismOnFor(String? id) => (id == null ? null : members[id]?.realismSwitch) ?? chatRealism?.call() ?? true;
  bool needsOnFor(String? id) => (id == null ? null : members[id]?.needsSwitch) ?? chatNeeds?.call() ?? true;
  bool bbOnFor(String? id) => (id == null ? null : members[id]?.bbSwitch) ?? chatBb?.call() ?? true;
  bool objectivesOnFor(String? id) =>
      (id == null ? null : members[id]?.objectivesSwitch) ?? chatObjectives?.call() ?? true;

  Future<T> asSpeakerAsync<T>(String id, Future<T> Function() body) async {
    if (id.isEmpty || !isGroup()) return body();
    final before = turnSpeakerId;
    turnSpeakerId = id;
    try {
      return await body();
    } finally {
      turnSpeakerId = before;
    }
  }

  T asSpeaker<T>(String id, T Function() body) {
    if (id.isEmpty || !isGroup()) return body();
    final before = turnSpeakerId;
    turnSpeakerId = id;
    try {
      return body();
    } finally {
      turnSpeakerId = before;
    }
  }

  String? turnSpeakerId;

  String currentSpeakerId() {
    final cast = groupCharacters();
    if (!isGroup() || cast.isEmpty) {
      return hostId();
    }
    final pinned = turnSpeakerId;
    if (pinned != null && cast.any((c) => characterIdFor(c) == pinned)) {
      return pinned;
    }
    if (isGenerating()) return pinned ?? '';
    final next = nextCharacter();
    if (next != null) {
      return characterIdFor(next);
    }
    return characterIdFor(cast.first);
  }

  CharacterCard? workSpeakerCard() {
    if (!isGroup()) return activeCharacter();
    final sid = currentSpeakerId();
    for (final c in groupCharacters()) {
      if (characterIdFor(c) == sid) return c;
    }
    return null;
  }

  WorkFields workFieldsForCurrentSpeaker() {
    final card = workSpeakerCard();
    if (card == null) {
      return (occupation: '', hours: '', occupationBrief: '', workDays: null);
    }
    return workFieldsFor(card);
  }

  GroupMemberRealism memberForWrite(String charId) {
    if (!isGroup()) return GroupMemberRealism();
    return members.putIfAbsent(charId, GroupMemberRealism.new);
  }

  int intOr(String charId, String key, int defaultValue) => switch (members[charId]?.valueFor(key)) {
    final num v => v.toInt(),
    _ => defaultValue,
  };

  Map<String, int> needsOf(String charId) => NeedsSimulation.storedNeedsOrEmpty(members[charId]?.needs);

  void setNeeds(String charId, Map<String, int> needs) {
    memberForWrite(charId).needs = needs;
  }
}
