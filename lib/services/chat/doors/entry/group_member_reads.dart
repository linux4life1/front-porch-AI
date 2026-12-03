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

import 'entry_door.dart';

class GroupMemberReads {
  GroupMemberReads(this._door, this._d);

  final EntryDoor _door;
  final EntryDeps _d;

  ChatSessionState get _session => _d.session;
  EntryServices get _s => _d.services;
  RealismScope get _scope => _s.realism();
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  GroupRealismStore get _groupStore => _scope.groups;
  Map<String, GroupMemberRealism> get _groupRealism => _groupStore.members;
  ExpressionService get _expression => _s.expression();
  MoodRegisters get _mood => _s.mood();
  bool get _realismEnabled => _scope.realismEnabled();
  bool get _clockRunning => _scope.clockRunning();
  String _getCharacterIdFromCard(CharacterCard c) => _d.shared.characterIdFor(c);

  bool _realismOnFor(CharacterCard character) =>
      (_session.groupManager?.isActive ?? false) &&
      (_scope.realismEnabledFor?.call(_getCharacterIdFromCard(character)) ?? _realismEnabled);

  String spatialStanceForGroupCharacter(CharacterCard character) {
    final id = _getCharacterIdFromCard(character);
    return _groupRealism[id]?.spatialStance ?? '';
  }

  bool? withUserForGroupCharacter(CharacterCard character) {
    final id = _getCharacterIdFromCard(character);
    return _groupRealism[id]?.withUser;
  }

  bool awayHeldForGroupCharacter(CharacterCard character) {
    final id = _getCharacterIdFromCard(character);
    return _groupRealism[id]?.awayHeld ?? false;
  }

  String? getEmotionForGroupCharacter(CharacterCard character) {
    if (!_realismOnFor(character)) return null;
    final id = _getCharacterIdFromCard(character);
    final raw = _groupRealism[id]?.emotion;
    return (raw != null && raw.isNotEmpty) ? raw : null;
  }

  Map<String, dynamic>? getRealismStateForGroupCharacter(CharacterCard character) {
    if (!_realismOnFor(character)) return null;
    final id = _getCharacterIdFromCard(character);
    final data = _groupRealism[id];
    return (data != null && data.isNotEmpty) ? Map.unmodifiable(data.toJson()) : null;
  }

  Map<String, int> getNeedsForGroupCharacter(CharacterCard character) {
    if (!_realismOnFor(character)) return const {};
    return _groupStore.needsOf(_getCharacterIdFromCard(character));
  }

  int getAffectionForGroupCharacter(CharacterCard character) {
    if (!_realismOnFor(character)) return 0;
    final id = _getCharacterIdFromCard(character);
    return _groupRealism[id]?.affection ?? 0;
  }

  int getLongTermForGroupCharacter(CharacterCard character) {
    if (!_realismOnFor(character)) return 0;
    final id = _getCharacterIdFromCard(character);
    final entry = _groupRealism[id];
    return entry?.longTermScore ?? entry?.affection ?? 0;
  }

  int getTrustForGroupCharacter(CharacterCard character) {
    if (!_realismOnFor(character)) return 0;
    final id = _getCharacterIdFromCard(character);
    return _groupRealism[id]?.trust ?? 0;
  }

  String? getFixationForGroupCharacter(CharacterCard character) {
    if (!_realismOnFor(character)) return null;
    final id = _getCharacterIdFromCard(character);
    final raw = _groupRealism[id]?.fixation;
    return (raw != null && raw.isNotEmpty) ? raw : null;
  }

  int getArousalForGroupCharacter(CharacterCard character) {
    if (!_realismOnFor(character)) return 0;
    final id = _getCharacterIdFromCard(character);
    return _groupRealism[id]?.arousal ?? 0;
  }

  int getHeatForGroupCharacter(CharacterCard character) {
    if (!_realismOnFor(character)) return 0;
    final id = _getCharacterIdFromCard(character);
    return _groupRealism[id]?.heat ?? 0;
  }

  ({String chip, bool soft, int minutes}) getRefractoryForGroupCharacter(CharacterCard character) {
    if (!_realismOnFor(character) || !_door.members.afterglowRunsFor(character)) {
      return (chip: '', soft: false, minutes: 0);
    }
    final body = _groupRealism[_getCharacterIdFromCard(character)]?.refractory ?? Refractory.none;
    final words = describeRefractory(
      body.minutes,
      clockRunning: _clockRunning,
      soft: body.soft,
      peaks: body.peaksLastHour,
    );
    return (chip: words.chip, soft: body.soft, minutes: body.minutes);
  }

  bool get expressionsEnabled => _s.storage.expressionSettings.expressionEnabled;

  String? expressionLabelFor(CharacterCard character) {
    if (_activeGroup == null) return _expression.currentExpressionLabel;
    if (_s.storage.expressionSettings.expressionClassificationMode == 'onnx') {
      final live = _expression.currentExpressionLabel;
      final source = _expression.onnxLabelSource;
      final speaker = source == null || source.sender == 'System'
          ? null
          : resolveGroupSpeakerForMessage(_groupCharacters, source, logOnMiss: false);
      if (speaker != null && _getCharacterIdFromCard(speaker) == _getCharacterIdFromCard(character)) {
        return live;
      }
    }
    return _expression.labelForEmotion(getEmotionForGroupCharacter(character) ?? '');
  }

  String? getEmotionIntensityForGroupCharacter(CharacterCard character) {
    if (!_realismOnFor(character)) return null;
    final id = _getCharacterIdFromCard(character);
    final raw = _groupRealism[id]?.emotionIntensity;
    return (raw != null && raw.isNotEmpty) ? raw : null;
  }

  MoodState? getMoodForGroupCharacter(CharacterCard character) {
    if (!_realismOnFor(character)) return null;
    return _mood.memberState(_getCharacterIdFromCard(character));
  }

  int? getFixationLifespanForGroupCharacter(CharacterCard character) {
    if (!_realismOnFor(character)) return null;
    final id = _getCharacterIdFromCard(character);
    return _groupRealism[id]?.fixationLifespan;
  }

  List<(String, int)> getTopUrgentNeedsForGroupCharacter(CharacterCard character, {int count = 2}) {
    final needs = visibleNeeds(
      getNeedsForGroupCharacter(character),
      character.frontPorchExtensions?.needsOff ?? const [],
    );
    if (needs.isEmpty) return const [];

    final sorted = needs.entries.toList()..sort((a, b) => a.value.compareTo(b.value)); // lowest = most urgent

    return sorted.take(count).map((e) => (e.key, e.value)).toList();
  }

  void resetRealismForGroupCharacter(CharacterCard character) {
    if (_activeGroup == null) return;
    final id = _getCharacterIdFromCard(character);
    if (_groupRealism.containsKey(id)) {
      final old = _groupRealism.remove(id); // also clears hidden 'relationships' toward other group members
      if (old != null) {
        _groupRealism[id] = GroupMemberRealism()
          ..realismSwitch = old.realismSwitch
          ..needsSwitch = old.needsSwitch
          ..afterglowSwitch = old.afterglowSwitch
          ..objectivesSwitch = old.objectivesSwitch;
      }
      debugPrint('[GroupRealism] Reset per-character state for $id');
      _d.notify();
    }
  }

  bool get isGroupRealismActive => _realismEnabled && (_session.groupManager?.isActive ?? false);

  bool get shouldTrackInterCharacterRelationships {
    if (_activeGroup == null) return false;
    return shouldTrackInterCharacterAmong(_groupCharacters);
  }
}
