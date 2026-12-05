// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';

typedef TurnRotation = ({int index, String? forcedId, String? previewId, String? queuedId});

class GroupTurnManager extends ChangeNotifier {
  GroupChat? _group;
  List<CharacterCard> _characters = [];
  int _turnIndex = 0;
  String? _forcedNextSpeakerId;

  String? _queuedSpeakerId;

  String? _previewId;
  ({int index, String? forcedId, String regenId, String? queuedId})? _regenHold;
  bool _observerMode = false;
  bool _autoPlayActive = false;

  double directorDelaySec = 15.0;

  bool get isActive => _group != null;
  GroupChat? get activeGroup => _group;
  List<CharacterCard> get characters => List.unmodifiable(_characters);

  bool get observerMode => _observerMode;
  bool get autoPlayActive => _autoPlayActive;

  bool get hasForcedSpeaker => _forcedNextSpeakerId != null;

  bool get hasQueuedSpeaker => _queuedSpeakerId != null;

  CharacterCard? get nextSpeaker {
    if (!isActive || _characters.isEmpty) return null;

    if (_queuedSpeakerId != null) {
      final q = _characters
          .where((c) => _getId(c) == _queuedSpeakerId)
          .firstOrNull;
      if (q != null) return q;
    }

    if (_forcedNextSpeakerId != null) {
      return _characters.firstWhere((c) => _getId(c) == _forcedNextSpeakerId, orElse: () => _characters.first);
    }

    if (_group!.turnOrder == TurnOrder.roundRobin) {
      return _characters[_turnIndex % _characters.length];
    }
    return _previewed; // random: decided at pick time unless picked ahead
  }

  CharacterCard? get _previewed => _characters.where((c) => _getId(c) == _previewId).firstOrNull;

  void previewRandomSpeaker() {
    if (!isActive || _characters.isEmpty) return;
    if (_group!.turnOrder != TurnOrder.random || _previewed != null) return;
    _previewId = _getId(_characters[Random().nextInt(_characters.length)]);
    notifyListeners();
  }

  void previewSpeaker(CharacterCard character) {
    if (!isActive || _group!.turnOrder != TurnOrder.random) return;
    _previewId = _getId(character);
    notifyListeners();
  }

  CharacterCard pickNextSpeaker() {
    if (!isActive || _characters.isEmpty) {
      throw StateError('No active group');
    }

    if (_queuedSpeakerId != null) {
      final qIdx = _characters.indexWhere((c) => _getId(c) == _queuedSpeakerId);
      _queuedSpeakerId = null;
      if (qIdx >= 0) {
        if (_group!.turnOrder == TurnOrder.roundRobin) {
          _turnIndex = (qIdx + 1) % _characters.length;
        }
        notifyListeners();
        return _characters[qIdx];
      }
      notifyListeners();
    }

    if (_forcedNextSpeakerId != null) {
      final idx = _characters.indexWhere((c) => _getId(c) == _forcedNextSpeakerId);
      _forcedNextSpeakerId = null;
      if (idx >= 0 && _group!.turnOrder == TurnOrder.roundRobin) {
        _turnIndex = (idx + 1) % _characters.length;
      }
      notifyListeners();
      return _characters[idx >= 0 ? idx : 0];
    }

    if (_group!.turnOrder == TurnOrder.random) {
      final previewed = _previewed;
      _previewId = null;
      return previewed ?? _characters[Random().nextInt(_characters.length)];
    }

    final char = _characters[_turnIndex % _characters.length];
    _turnIndex = (_turnIndex + 1) % _characters.length;
    notifyListeners();
    return char;
  }

  void setNextSpeaker(CharacterCard character) {
    if (!isActive) return;

    final idx = _characters.indexWhere((c) => c.name == character.name);
    if (idx >= 0) {
      _turnIndex = idx;
      _forcedNextSpeakerId = _getId(character);
      _queuedSpeakerId = null;
      notifyListeners();
    }
  }

  void queueSpeaker(CharacterCard character) {
    if (!isActive) return;
    final id = _getId(character);
    if (!_characters.any((c) => _getId(c) == id)) return;
    _queuedSpeakerId = id;
    _forcedNextSpeakerId = null;
    notifyListeners();
  }

  void clearQueuedSpeaker() {
    if (_queuedSpeakerId != null) {
      _queuedSpeakerId = null;
      notifyListeners();
    }
  }

  void clearForcedSpeaker() {
    if (_forcedNextSpeakerId != null) {
      _forcedNextSpeakerId = null;
      notifyListeners();
    }
  }

  void advanceAfterRegeneration(CharacterCard character) {
    if (!isActive || _characters.isEmpty) return;
    if (_group!.turnOrder != TurnOrder.roundRobin) return;
    final id = _getId(character);
    final idx = _characters.indexWhere((c) => _getId(c) == id);
    if (idx < 0) return;
    _turnIndex = (idx + 1) % _characters.length;
    notifyListeners();
  }

  void beginRegeneration(CharacterCard character) {
    if (!isActive) return;
    final before = (index: _turnIndex, forcedId: _forcedNextSpeakerId, queuedId: _queuedSpeakerId);
    setNextSpeaker(character);
    final regenId = _forcedNextSpeakerId;
    if (regenId == null) return;
    _regenHold ??= (index: before.index, forcedId: before.forcedId, regenId: regenId, queuedId: before.queuedId);
  }

  void endRegeneration() {
    final hold = _regenHold;
    _regenHold = null;
    if (hold == null || _forcedNextSpeakerId != hold.regenId) return;
    restoreRotation((index: hold.index, forcedId: hold.forcedId, previewId: _previewId, queuedId: hold.queuedId));
  }

  TurnRotation get rotation => (index: _turnIndex, forcedId: _forcedNextSpeakerId, previewId: _previewId, queuedId: _queuedSpeakerId);

  void restoreRotation(TurnRotation r) {
    _turnIndex = _characters.isEmpty ? 0 : r.index % _characters.length;
    _forcedNextSpeakerId = _characters.any((c) => _getId(c) == r.forcedId) ? r.forcedId : null;
    _previewId = r.previewId;
    _queuedSpeakerId = _characters.any((c) => _getId(c) == r.queuedId) ? r.queuedId : null;
    notifyListeners();
  }

  void resetTurnState() {
    _turnIndex = 0;
    _forcedNextSpeakerId = null;
    _queuedSpeakerId = null;
    _previewId = null;
    _regenHold = null;
    notifyListeners();
  }

  void enterGroup(GroupChat group, List<CharacterCard> resolvedCharacters, {bool startInDirectorMode = false}) {
    _group = group;
    _characters = List.of(resolvedCharacters);
    _turnIndex = 0;
    _forcedNextSpeakerId = null;
    _queuedSpeakerId = null;
    _previewId = null;
    _regenHold = null;
    _observerMode = startInDirectorMode;
    _autoPlayActive = false;
    notifyListeners();
  }

  void leaveGroup() {
    _group = null;
    _characters = [];
    _turnIndex = 0;
    _forcedNextSpeakerId = null;
    _queuedSpeakerId = null;
    _previewId = null;
    _regenHold = null;
    _observerMode = false;
    _autoPlayActive = false;
    notifyListeners();
  }

  void replaceCharacterAt(int index, CharacterCard card) {
    if (index < 0 || index >= _characters.length) return;
    _characters[index] = card;
  }

  void refreshCharacters(List<CharacterCard> newResolvedList) {
    final upcoming = _characters.isEmpty ? null : _characters[_turnIndex % _characters.length];
    _characters = List.of(newResolvedList);

    final kept = upcoming == null ? -1 : _characters.indexWhere((c) => _sameMember(c, upcoming));
    if (kept >= 0) {
      _turnIndex = kept;
    } else if (_characters.isNotEmpty) {
      _turnIndex = _turnIndex % _characters.length;
    } else {
      _turnIndex = 0;
    }

    if (_forcedNextSpeakerId != null && !_characters.any((c) => _getId(c) == _forcedNextSpeakerId)) {
      _forcedNextSpeakerId = null;
    }
    if (_queuedSpeakerId != null && !_characters.any((c) => _getId(c) == _queuedSpeakerId)) {
      _queuedSpeakerId = null;
    }

    notifyListeners();
  }

  void setObserverMode(bool value) {
    if (_observerMode == value) return;
    _observerMode = value;
    if (!value) {
      _autoPlayActive = false;
    }
    notifyListeners();
  }

  void startAutoPlay() {
    if (!isActive || !_observerMode) return;
    _autoPlayActive = true;
    notifyListeners();
  }

  void stopAutoPlay() {
    if (_autoPlayActive) {
      _autoPlayActive = false;
      notifyListeners();
    }
  }

  bool _sameMember(CharacterCard a, CharacterCard b) {
    if (a.dbId != null && b.dbId != null) return a.dbId == b.dbId;
    return _getId(a) == _getId(b);
  }

  String _getId(CharacterCard card) {
    if (card.imagePath != null) {
      return card.imagePath!.split('/').last.split('\\').last.split('.').first;
    }
    return card.name.replaceAll(RegExp(r'[^\w\s]'), '').replaceAll(' ', '_');
  }
}
