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
import 'package:front_porch_ai/services/chat/enabled_needs.dart';
import 'package:front_porch_ai/services/chat/needs_impact_evaluator.dart';
import 'package:front_porch_ai/services/chat/needs_reprocess_baseline.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';
import 'package:front_porch_ai/services/chat/realism_verification.dart';

typedef NeedsReprocessTarget = ({String speaker, List<String> enabled, CharacterCard? card});

class NeedsReprocess {
  NeedsReprocess(
    this._scope, {
    required this.needsActive,
    required this.isTurnBusy,
    required this.speakerForMessage,
    required this.targetFor,
    required this.loadIntoScalars,
    required this.saveScalarsIntoGroup,
    required this.evaluator,
    required this.setVerifying,
    required this.clearEvalCancelled,
    required this.waitForEvalIdle,
  });

  final RealismScope _scope;

  final bool Function() needsActive;
  final bool Function() isTurnBusy;

  final CharacterCard? Function(ChatMessage msg) speakerForMessage;
  final NeedsReprocessTarget? Function(int index) targetFor;
  final void Function(String charId) loadIntoScalars;
  final void Function(String charId) saveScalarsIntoGroup;
  final NeedsImpactEvaluator Function() evaluator;

  final void Function(bool on, {int? pass, int? maxPasses}) setVerifying;
  final void Function() clearEvalCancelled;

  final Future<void> Function() waitForEvalIdle;

  List<ChatMessage> get _messages => _scope.session.messages;
  bool get _isTurnBusy => isTurnBusy();
  GroupChat? get _activeGroup => _scope.session.activeGroup;
  CharacterCard? get _activeCharacter => _scope.session.activeCharacter;
  set _activeCharacter(CharacterCard? c) => _scope.session.activeCharacter = c;
  NeedsSimulation get _needsSimulation => _scope.needs();
  Map<String, dynamic>? get _pendingRealismMetadata => _scope.pending();
  set _pendingRealismMetadata(Map<String, dynamic>? v) => _scope.setPending(v);
  String _getCharacterIdFromCard(CharacterCard c) => _scope.characterIdFor(c);
  String _getCurrentSpeakerIdForRealism() => _liveSpeakerWhilePinned ?? _scope.groups.currentSpeakerId();

  String? _liveSpeakerWhilePinned;
  Map<String, int> _getGroupNeeds(String id) => _scope.groups.needsOf(id);
  void _setGroupNeeds(String id, Map<String, int> needs) => _scope.groups.setNeeds(id, needs);
  void _loadGroupRealismIntoScalars(String id) => loadIntoScalars(id);
  void _saveScalarsIntoGroupRealism(String id) => saveScalarsIntoGroup(id);
  Future<void> _saveChat() => _scope.saveChat();
  void notifyListeners() => _scope.notify();

  Future<bool> manualReprocessNeeds(int index, String critique, {Set<String> onlyNeeds = const <String>{}}) =>
      _asSpeakerOf(index, () => _manualReprocessNeeds(index, critique, onlyNeeds: onlyNeeds));

  Future<bool> _asSpeakerOf(int index, Future<bool> Function() body) {
    if (_activeGroup == null || index < 0 || index >= _messages.length) {
      return body();
    }
    final card = speakerForMessage(_messages[index]);
    if (card == null) return body();
    _liveSpeakerWhilePinned = _scope.groups.currentSpeakerId();
    return _scope.groups
        .asSpeakerAsync(_getCharacterIdFromCard(card), body)
        .whenComplete(() => _liveSpeakerWhilePinned = null);
  }

  Future<bool> _manualReprocessNeeds(int index, String critique, {Set<String> onlyNeeds = const <String>{}}) async {
    if (index < 0 || index >= _messages.length) return false;
    if (_isTurnBusy) return false;

    final msg = _messages[index];
    if (msg.isUser || msg.sender == 'System') return false;

    final meta = msg.activeMetadata;
    if (meta == null || !meta.containsKey('realism_state')) return false;

    final preState = meta['realism_state'];
    if (preState is! Map || preState['needs'] == null) return false;

    final oldNeedsDeltas = <String, int>{};
    Map<String, dynamic>? originalNeedsDeltasForStash;
    if (meta.containsKey('needs_deltas')) {
      final oldMap = meta['needs_deltas'] as Map;
      originalNeedsDeltasForStash = Map<String, dynamic>.from(oldMap);
      for (final k in oldMap.keys) {
        if (oldMap[k] is Map && oldMap[k]['delta'] is num) {
          oldNeedsDeltas[k.toString()] = (oldMap[k]['delta'] as num).toInt();
        }
      }
    }

    final hasPrior = originalNeedsDeltasForStash != null;

    final bool isLast = index == _messages.length - 1;
    final bool isGroupTurn = _activeGroup != null;
    String? sid;
    CharacterCard? targetSpeakerCard;
    if (isGroupTurn) {
      targetSpeakerCard = speakerForMessage(msg);
      if (targetSpeakerCard == null) return false;
      sid = _getCharacterIdFromCard(targetSpeakerCard);
    }

    final Map<String, int> preOpLive;
    String? preOpActiveSid;
    final CharacterCard? preActiveChar = _activeCharacter;
    if (isGroupTurn) {
      preOpActiveSid = _getCurrentSpeakerIdForRealism();
      preOpLive = Map<String, int>.from(_getGroupNeeds(preOpActiveSid));
    } else {
      preOpLive = Map<String, int>.from(_needsSimulation.vector);
    }

    final Map<String, int> livePreClick;
    if (isGroupTurn && sid != null && sid.isNotEmpty) {
      livePreClick = Map<String, int>.from(_getGroupNeeds(sid));
    } else {
      livePreClick = Map<String, int>.from(_needsSimulation.vector);
    }

    if (isGroupTurn && sid != null && sid.isNotEmpty) {
      if (targetSpeakerCard != null) {
        _activeCharacter = targetSpeakerCard;
      }
      _loadGroupRealismIntoScalars(sid);
    }

    final target = targetFor(index);
    final enabled = target?.enabled.toSet() ?? const <String>{};
    final Set<String> scope;
    if (target == null) {
      scope = const <String>{};
    } else if (onlyNeeds.isEmpty) {
      scope = enabled;
    } else {
      scope = onlyNeeds.intersection(enabled);
    }
    if (target == null || (onlyNeeds.isNotEmpty && scope.isEmpty)) {
      if (isGroupTurn && preOpActiveSid != null && preOpActiveSid.isNotEmpty) {
        _loadGroupRealismIntoScalars(preOpActiveSid);
      } else if (isGroupTurn && sid != null && sid.isNotEmpty) {
        _setGroupNeeds(sid, livePreClick);
      }
      _activeCharacter = preActiveChar;
      return false;
    }
    final allOn = enabled.length == NeedsSimulation.needKeys.length && enabled.containsAll(NeedsSimulation.needKeys);
    final evalOnly = (onlyNeeds.isEmpty && allOn) ? const <String>{} : scope;

    final Map<String, int> baseline = needsPreImpactBaseline(meta, preState);
    _needsSimulation.restoreFromSnapshot({'vector': baseline});
    final Map<String, int> restoredPreVector = Map<String, int>.from(_needsSimulation.vector);

    if (isLast) {
      setVerifying(true, pass: 1, maxPasses: 1);
      notifyListeners();
    }

    _pendingRealismMetadata = null;
    clearEvalCancelled();
    await waitForEvalIdle();

    final bool reprocessOk = await evaluator().reprocessWithUserCritique(
      msg.displayText,
      oldNeedsDeltas,
      critique,
      onlyNeeds: evalOnly,
    );

    if (!reprocessOk) {
      if (isGroupTurn && preOpActiveSid != null && preOpActiveSid.isNotEmpty) {
        _loadGroupRealismIntoScalars(preOpActiveSid);
      } else if (isGroupTurn && sid != null && sid.isNotEmpty) {
        _setGroupNeeds(sid, livePreClick); // fallback
      } else {
        _needsSimulation.restoreFromSnapshot({'vector': preOpLive});
      }
      _activeCharacter = preActiveChar;
      if (isLast) {
        setVerifying(false);
        _pendingRealismMetadata = null;
        await _saveChat();
        notifyListeners();
      } else {
        _pendingRealismMetadata = null;
      }
      return false;
    }

    final updatedMeta = Map<String, dynamic>.from(meta);
    updatedMeta['needs_pre_impact'] = baseline;
    final computed = _needsSimulation.computeNeedsDeltasWithReasons(restoredPreVector);
    computed.removeWhere((key, _) => !visibleNeedsFor({key: 1}, target.card).containsKey(key));
    updatedMeta['needs_deltas'] = computed;

    if (needsActive() && updatedMeta['realism_state'] is Map) {
      final postReprocessVector = Map<String, int>.from(_needsSimulation.vector);
      final rs = Map<String, dynamic>.from(updatedMeta['realism_state'] as Map);
      final needsSnap = <String, dynamic>{'vector': postReprocessVector};
      if (computed.isNotEmpty) {
        needsSnap['deltas'] = computed;
      }
      rs['needs'] = needsSnap;
      updatedMeta['realism_state'] = rs;
    }

    if (hasPrior) {
      updatedMeta['needs_deltas_pre_reprocess'] = originalNeedsDeltasForStash;
    }
    final verifMeta = (updatedMeta[RealismVerification.kMetaKey] as Map<String, dynamic>?) ?? <String, dynamic>{};
    verifMeta['reprocess_critique'] = critique;
    updatedMeta[RealismVerification.kMetaKey] = verifMeta;

    if (_pendingRealismMetadata != null) {
      for (final e in _pendingRealismMetadata!.entries) {
        updatedMeta[e.key] = e.value;
      }
    }

    msg.swipeMetadata[msg.swipeIndex] = updatedMeta;

    if (isLast) {
      if (isGroupTurn && sid != null && sid.isNotEmpty) {
        _saveScalarsIntoGroupRealism(sid);
      }
      _activeCharacter = preActiveChar;
      setVerifying(false);
      _pendingRealismMetadata = null;
    } else {
      if (isGroupTurn && preOpActiveSid != null && preOpActiveSid.isNotEmpty) {
        _loadGroupRealismIntoScalars(preOpActiveSid);
      } else if (!isGroupTurn) {
        _needsSimulation.restoreFromSnapshot({'vector': preOpLive});
      }
      _activeCharacter = preActiveChar;
      _pendingRealismMetadata = null;
    }
    await _saveChat();
    notifyListeners();
    return true;
  }

  Future<bool> revertNeedsReprocess(int index) => _asSpeakerOf(index, () => _revertNeedsReprocess(index));

  Future<bool> _revertNeedsReprocess(int index) async {
    if (!needsActive()) return false;
    if (index < 0 || index >= _messages.length) return false;
    if (_isTurnBusy) return false;
    final msg = _messages[index];
    final meta = msg.activeMetadata;
    if (meta == null || !meta.containsKey('needs_deltas_pre_reprocess')) {
      return false;
    }
    final preState = meta['realism_state'];
    if (preState is! Map || preState['needs'] == null) return false;

    final stashedDeltasMap = meta['needs_deltas_pre_reprocess'] as Map;
    final oldDeltas = <String, int>{};
    stashedDeltasMap.forEach((k, v) {
      if (v is Map && v['delta'] is num) {
        oldDeltas[k.toString()] = (v['delta'] as num).toInt();
      }
    });

    final bool isLast = index == _messages.length - 1;
    final bool isGroupTurn = _activeGroup != null;
    String? sid;
    CharacterCard? targetSpeakerCard;
    if (isGroupTurn) {
      targetSpeakerCard = speakerForMessage(msg);
      if (targetSpeakerCard == null) return false;
      sid = _getCharacterIdFromCard(targetSpeakerCard);
    }

    final CharacterCard? preActiveChar = _activeCharacter;
    Map<String, int> preOpLive = {};
    String? preOpSid;
    if (isGroupTurn) {
      preOpSid = _getCurrentSpeakerIdForRealism();
      preOpLive = Map<String, int>.from(_getGroupNeeds(preOpSid));
    } else {
      preOpLive = Map<String, int>.from(_needsSimulation.vector);
    }

    if (isGroupTurn && sid != null && sid.isNotEmpty) {
      if (targetSpeakerCard != null) _activeCharacter = targetSpeakerCard;
      _loadGroupRealismIntoScalars(sid);
    }
    final Map<String, int> baseline = needsPreImpactBaseline(meta, preState);
    _needsSimulation.restoreFromSnapshot({'vector': baseline});

    if (oldDeltas.isNotEmpty) {
      String? reasonToRestore;
      final values = (stashedDeltasMap as Map?)?.values ?? const [];
      for (final v in values) {
        if (v is Map && v['reason'] is String && (v['reason'] as String).isNotEmpty) {
          reasonToRestore = v['reason'] as String;
          break;
        }
      }
      _needsSimulation.applySceneImpact(NeedsImpact(deltas: oldDeltas, reason: reasonToRestore));
    }

    final updated = Map<String, dynamic>.from(meta);
    updated['needs_deltas'] = stashedDeltasMap;
    updated.remove('needs_deltas_pre_reprocess');
    updated['needs_pre_impact'] = baseline;
    if (needsActive() && updated['realism_state'] is Map) {
      final postRevertVector = Map<String, int>.from(_needsSimulation.vector);
      final rs = Map<String, dynamic>.from(updated['realism_state'] as Map);
      final needsSnap = <String, dynamic>{'vector': postRevertVector};
      if (stashedDeltasMap.isNotEmpty) {
        needsSnap['deltas'] = stashedDeltasMap;
      }
      rs['needs'] = needsSnap;
      updated['realism_state'] = rs;
    }
    msg.swipeMetadata[msg.swipeIndex] = updated;

    if (isLast) {
      if (isGroupTurn && sid != null && sid.isNotEmpty) {
        _saveScalarsIntoGroupRealism(sid);
      }
      _activeCharacter = preActiveChar;
    } else {
      if (isGroupTurn && preOpSid != null && preOpSid.isNotEmpty) {
        _loadGroupRealismIntoScalars(preOpSid);
      } else if (!isGroupTurn) {
        _needsSimulation.restoreFromSnapshot({'vector': preOpLive});
      }
      _activeCharacter = preActiveChar;
    }

    await _saveChat();
    notifyListeners();
    return true;
  }
}
