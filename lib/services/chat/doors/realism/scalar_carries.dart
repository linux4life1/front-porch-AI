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

import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';

class ScalarCarries {
  ScalarCarries(this._g);

  final RealismGraph _g;

  SessionStore get _sessions => _g.deps.doors.sessions();

  set _realismChatSwitch(bool on) => _g.controls.setChatRealism(on);

  set _needsSimEnabled(bool on) => _g.controls.needsSimEnabled = on;

  RealismDance get _realismDance => _g.dance;
  RealismSnapshot get _realismSnapshot => _g.snapshot;
  GroupRealismStore get _groupStore => _g.groups;
  Map<String, GroupMemberRealism> get _groupRealism => _g.groups.members;
  ChaosModeService get _chaosModeService => _g.chaos;
  NsfwService get _nsfwService => _g.nsfw;
  RelationshipService get _relationshipService => _g.relationship;
  MoodRegisters get _mood => _g.mood;
  StoryClockWriter get _clockWriter => _g.clockWriter;
  NeedsSimulation get _needsSimulation => _g.needs;
  set _pockets(Pockets? record) => _g.hostPockets = record;
  set _authorNote(String v) => _sessions.authorNote = v;
  set _authorNoteStrength(int v) => _sessions.authorNoteStrength = v;
  Map<String, String> get _groupAuthorNotes => _sessions.groupConfig.authorNotes;
  Map<String, int> get _groupAuthorNoteStrengths => _sessions.groupConfig.authorNoteStrengths;
  void setPocketsFor(String characterId, Pockets p) => _g.setPocketsFor(characterId, p);

  void Function() captureSurvivor(String soleId) {
    final bool wasRealismOn = _groupStore.realismOnFor(soleId);
    final bool wasNeedsOn = _groupStore.needsOnFor(soleId);
    Map<String, dynamic>? snapshot;
    if (wasRealismOn) {
      _realismDance.loadIntoScalars(soleId); // loads the survivor's per-char nsfw flag too
      snapshot = _realismSnapshot.capture();
    }
    final bool soleNsfwEnabled = _groupStore.afterglowOnFor(soleId);
    final Pockets? solePockets = _groupRealism[soleId]?.pockets;
    final bool soleChaosEnabled = _chaosModeService.chaosModeEnabled;
    final int soleChaosPressure = _chaosModeService.chaosPressure;
    final bool soleChaosNsfw = _chaosModeService.chaosNsfwEnabled;
    final String soleAuthorNote = _groupAuthorNotes[soleId] ?? '';
    final int soleAuthorStrength = _groupAuthorNoteStrengths[soleId] ?? 4;

    return () {
      _nsfwService.seedFromV2OrExt(nsfwCooldownEnabled: soleNsfwEnabled);
      final carried = snapshot;
      if (wasRealismOn && carried != null) {
        _realismChatSwitch = true;
        _needsSimEnabled = wasNeedsOn;
        _relationshipService.restoreFromMessageState(carried, restoreParkedTrust: true);
        _mood.restoreFromStamp(carried);
        _nsfwService.carry(() => _nsfwService.restoreNsfwFromMessageState(carried));
        _clockWriter.syncLoadedSlotClocks();
        if (wasNeedsOn) {
          final needs = carried['needs'];
          if (needs is Map && needs['vector'] is Map) {
            _needsSimulation.restoreFromSnapshot({'vector': Map<String, int>.from(needs['vector'] as Map)});
          } else {
            _needsSimulation.initializeFresh();
          }
        } else {
          _needsSimulation.clearVector();
        }
      }

      _pockets = solePockets;
      _chaosModeService.loadScalars(modeEnabled: soleChaosEnabled, pressure: soleChaosPressure, nsfwEnabled: soleChaosNsfw);
      _authorNote = soleAuthorNote;
      _authorNoteStrength = soleAuthorStrength;
    };
  }

  void carryHostScalars(String hostId, Map<String, dynamic> state) {
    final realismOn = state['realismOn'] as bool? ?? false;
    final needsEnabled = state['needsSimEnabled'] as bool? ?? false;
    _needsSimEnabled = needsEnabled;

    if (realismOn) {
      _realismChatSwitch = true;
      _relationshipService.restoreFromMessageState(state, restoreParkedTrust: true);
      _mood.restoreFromStamp(state);
      _nsfwService.carry(() => _nsfwService.restoreNsfwFromMessageState(state));
      _clockWriter.syncLoadedSlotClocks();
      if (needsEnabled) {
        final needs = state['needs'];
        if (needs is Map && needs['vector'] is Map) {
          _needsSimulation.restoreFromSnapshot({'vector': Map<String, int>.from(needs['vector'] as Map)});
        } else {
          _needsSimulation.initializeFresh();
        }
      } else {
        _needsSimulation.clearVector();
      }
      _realismDance.saveScalarsIntoGroup(hostId);
    }

    final hostNsfw = state['nsfwCooldownEnabled'] as bool? ?? false;
    _nsfwService.seedFromV2OrExt(nsfwCooldownEnabled: hostNsfw);
    _groupStore.memberForWrite(hostId).nsfwCooldownEnabled = hostNsfw;
    _groupStore.afterglowOn = hostNsfw;
    _g.controls.memberSwitches.reseed();
    _chaosModeService.loadScalars(
      modeEnabled: state['chaosModeEnabled'] as bool? ?? false,
      pressure: state['chaosPressure'] as int? ?? 0,
      nsfwEnabled: state['chaosNsfwEnabled'] as bool?,
    );

    final pocketsJson = state['pockets'];
    if (pocketsJson is Map) {
      setPocketsFor(hostId, Pockets.fromJson(Map<String, dynamic>.from(pocketsJson)));
    }

    final note = state['authorNote'] as String? ?? '';
    if (note.isNotEmpty && state['authorNoteEnabled'] != false) {
      _groupAuthorNotes[hostId] = note;
      _groupAuthorNoteStrengths[hostId] = state['authorNoteStrength'] as int? ?? 4;
    }
  }
}
