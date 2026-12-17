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

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';

class RealismRestores {
  RealismRestores(this._g);

  final RealismGraph _g;

  ChatSessionState get _session => _g.session;
  GroupChat? get _activeGroup => _session.activeGroup;
  GroupRealismStore get _groupStore => _g.groups;
  NeedsSimulation get _needsSimulation => _g.needs;
  TimeService get _timeService => _g.time;
  RealismDance get _realismDance => _g.dance;
  String _getCharacterIdFromCard(CharacterCard card) =>
      _g.session.characterIdFor(card);

  bool get _needsSimEnabled => _g.controls.needsSimEnabled;

  bool _storedNeedsOn(String? sid) {
    if (_activeGroup == null || sid == null) return _needsSimEnabled;
    return _groupStore.needsOnFor(sid);
  }

  Map<String, dynamic> baselineSeedFor(CharacterCard character) {
    if (_activeGroup == null) return {};
    final charId = _getCharacterIdFromCard(character);
    try {
      final json = jsonDecode(_activeGroup!.baselineRealismState);
      if (json is Map && json.containsKey(charId)) {
        final data = json[charId] as Map<String, dynamic>? ?? {};
        return {
          'affection': (data['affection'] as num?)?.toInt() ?? 50,
          'trust': (data['trust'] as num?)?.toInt() ?? 50,
          'emotion': (data['emotion'] as String?) ?? 'neutral',
          'emotionIntensity':
              (data['emotionIntensity'] as String?) ?? 'moderate',
          'timeOfDay': (data['timeOfDay'] as String?) ?? 'morning',
          'dayCount': (data['dayCount'] as num?)?.toInt() ?? 1,
        };
      }
    } catch (_) {
      /* no-op */
    }
    return {
      'affection': 50,
      'trust': 50,
      'emotion': 'neutral',
      'emotionIntensity': 'moderate',
      'timeOfDay': 'morning',
      'dayCount': 1,
    };
  }

  void keepingLiveSpeaker(void Function() body) {
    final live = _session.activeCharacter;
    if (_activeGroup == null ||
        !_g.deps.doors.turn().isTurnBusy ||
        live == null) {
      body();
      return;
    }
    final sid = _getCharacterIdFromCard(live);
    if (sid.isEmpty) {
      body();
      return;
    }
    _realismDance.saveScalarsIntoGroup(sid);
    try {
      body();
    } finally {
      _realismDance.loadIntoScalars(sid);
    }
  }

  void forSpeaker(ChatMessage msg, {bool restoreClock = false}) {
    if (_activeGroup == null) {
      fromMessage(msg, restoreClock: restoreClock);
      return;
    }
    final speaker = _g.speakerFor(msg);
    if (speaker == null) return;
    final sid = _getCharacterIdFromCard(speaker);
    if (sid.isEmpty) return;
    final hadStoredNeeds = _groupStore.needsOf(sid).isNotEmpty;
    final state = msg.activeMetadata?['realism_state'];
    final stampHasNeeds = state is Map && state['needs'] is Map;
    _realismDance.loadIntoScalars(sid);
    fromMessage(msg, groupSpeakerId: sid, restoreClock: restoreClock);
    if (!hadStoredNeeds && !stampHasNeeds) {
      _needsSimulation.restoreFromSnapshot(const {'vector': <String, int>{}});
    }
    _realismDance.saveScalarsIntoGroup(sid);
  }

  void fromMessage(
    ChatMessage? msg, {
    String? groupSpeakerId,
    bool restoreClock = false,
    bool restoreParkedTrust = false,
  }) {
    if (msg == null) return;

    final meta = msg.activeMetadata;
    final rawState = meta?['realism_state'];
    final state = rawState is Map ? Map<String, dynamic>.from(rawState) : null;

    if (restoreClock) {
      _g.clockReader.applyTipClock();
    }

    if (state == null) {
      debugPrint(
        '[Realism] No time-travel snapshot found in message. Legacy state kept.',
      );
      return;
    }

    // Directing holds bond, trust, mood and fixation; only the body and Needs
    // rewind from a directed reply's stamp.
    final directing = _activeGroup != null && _g.scope.observerMode();
    if (!directing) {
      _g.relationship.restoreFromMessageState(
        state,
        groupSpeakerId: groupSpeakerId,
        restoreParkedTrust: restoreParkedTrust,
      );
      _g.mood.restoreFromStamp(state);
    }

    _g.nsfw.restoreNsfwFromRealismState(state);

    if (state.containsKey('needs') &&
        state['needs'] is Map &&
        _storedNeedsOn(groupSpeakerId)) {
      final needsData = state['needs'] as Map;
      _needsSimulation.restoreFromSnapshot(needsData);
    }

    final pocketsSnap = state['pockets'];
    if (pocketsSnap is Map) {
      final ownerId = (groupSpeakerId != null && groupSpeakerId.isNotEmpty)
          ? groupSpeakerId
          : (_session.activeCharacter != null
                ? _getCharacterIdFromCard(_session.activeCharacter!)
                : '');
      if (ownerId.isNotEmpty && _g.pocketsLedger.pocketsWriteAllowed(ownerId)) {
        _g.setPocketsFor(ownerId, Pockets.fromJson(pocketsSnap));
      }
    }

    debugPrint(
      '[Realism] Engine state successfully rolled back to match timeline.',
    );
  }

  Future<void> runPostGenNeedsChecks(String responseText) async {
    final wasAfk = _g.deps.doors.cast().idle.pendingIdleCue != null;
    final registers = _g.registers;
    if (wasAfk) {
      registers.pending ??= {};
      registers.pending!['_afk_needs_vector'] = Map<String, int>.from(
        _needsSimulation.vector,
      );
    }
    _g.needsImpact.beatNote = needsBeatNote(
      _timeService.needsSpanLabel,
      longSkip: _timeService.bodyBeatLongSkip,
      rested: _timeService.bodyBeatSlept,
    );
    await _g.needsImpact.evaluateAndApply(responseText, isAfk: wasAfk);
    if (wasAfk) {
      _needsSimulation.clearLastSceneReason();
    }
  }

  void applyMoodDecay() {
    _g.relationship.applyShortTermDecay();
    // Trust split drift: its own entry point right after bond decay. Never
    // inside applyShortTermDecay, which early-returns until its own 10-turn
    // counter fires (spec 4.5, round-3 hostile fix).
    if (!_g.relationship.skipTrustDriftForReplay) {
      _g.relationship.applyShortTermTrustDrift();
    }
  }
}
