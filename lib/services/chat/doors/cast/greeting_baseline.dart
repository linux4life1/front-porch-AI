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

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/chat_defaults.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';

class GreetingBaseline {
  GreetingBaseline(this._door, this._d);

  final CastDoor _door;
  final CastDeps _d;

  bool isProcessingGreeting = false;

  bool greetingEvalPending = false;

  Future<void>? _openingPostureSeed;

  String? openingPostureSeededFor;

  ChatSessionState get _session => _d.session;
  TurnEngine get _turn => _d.turn();
  RealismEvalStatus get _evalStatus => _d.graph().evalStatus;
  RealismScope get _scope => _d.realism();
  RelationshipService get _relationshipService => _scope.relationship();
  RealismEvals get _realismEvals => _d.evals();
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;

  Future<void> seedOpeningPosture() async {
    while (_openingPostureSeed != null) {
      await _openingPostureSeed;
    }
    if (!_d.graph().realismActiveThisMode) return;
    if (_relationshipService.spatialStance.isNotEmpty) return;
    final key =
        '${_session.currentSessionId ?? ''}|'
        '${_session.activeCharacter == null ? '' : _d.characterIdFor(_session.activeCharacter!)}';
    if (openingPostureSeededFor == key) return;
    openingPostureSeededFor = key;
    debugPrint('[Realism:Posture] Seeding opening position (none on record)');
    final seed = _realismEvals.evaluatePhysicalStateCall(postureOnly: true);
    _openingPostureSeed = seed.catchError((Object _) {}).whenComplete(() => _openingPostureSeed = null);
    await seed;
  }

  Future<void> runPostGreetingEval() async {
    if (!_scope.realismEnabled()) return;
    final evalChar =
        _session.activeCharacter ??
        _door.greetings.greetingOwnerCard() ??
        (_groupCharacters.isNotEmpty ? _groupCharacters.first : null);
    if (evalChar == null && _activeGroup == null) return;
    _turn.greetingEval.markEntered();
    final token = _turn.greetingEval.gen;
    final indexStamp = _door.greetings.greetingIndex;
    final previousActive = _session.activeCharacter;
    if (_session.activeCharacter == null && evalChar != null) {
      _session.activeCharacter = evalChar;
    }
    greetingEvalPending = false; // consume the pending flag
    debugPrint('[Realism] Running post-greeting baseline eval...');
    await runZoned(() async {
      isProcessingGreeting = true;
      _d.notify();
      try {
        await Future.wait([
          _realismEvals.evaluateEmotionalStateCall(),
          Future.delayed(kEvalDispatchStagger, () => _realismEvals.evaluateRelationshipCall()),
          Future.delayed(kEvalDispatchStagger * 2, () => seedOpeningPosture()),
        ]);

        if (_evalStatus.cancelled || token != _turn.greetingEval.gen || indexStamp != _door.greetings.greetingIndex) {
          debugPrint('[Realism] Post-greeting eval cancelled or stale');
          _evalStatus.cancelled = false;
          return;
        }

        if (_evalStatus.cancelled || token != _turn.greetingEval.gen || indexStamp != _door.greetings.greetingIndex) {
          debugPrint('[Realism] Post-greeting eval cancelled or stale');
          _evalStatus.cancelled = false; // Reset the flag so future messages can proceed
          return;
        }

        if (_session.messages.isNotEmpty) {
          _session.messages.first.activeMetadata ??= {};
          if (_scope.emotion().isNotEmpty) {
            _session.messages.first.activeMetadata!['emotion_label'] = _scope.emotion();
            _session.messages.first.activeMetadata!['realism_state'] = _d.snapshot().capture();
          }
        }
        if (_activeGroup != null) {
          _door.greetings.writeBackGreetingEvalToGroupSlots(evalChar);
        }
        await _d.saveChat();
        _d.notify();
        debugPrint(
          '[Realism] Post-greeting baseline: emotion=${_scope.emotion()}, bond=${_relationshipService.affectionScore}, trust=${_relationshipService.trustLevel}',
        );
      } catch (e) {
        debugPrint('[Realism] Post-greeting eval failed: $e');
      } finally {
        if (_activeGroup != null && evalChar != null && stillLentTo(_session.activeCharacter, evalChar)) {
          _session.activeCharacter = previousActive;
        }
        isProcessingGreeting = false;
        _d.notify();
      }
    }, zoneValues: _turn.greetingEval.zone(token, indexStamp));
  }

  Future<void> runRetroactiveBaselineEval() async {
    if (!_scope.realismEnabled() || _session.activeCharacter == null) return;
    debugPrint('[Realism] Running retroactive baseline scan (${_session.messages.length} messages)...');
    isProcessingGreeting = true; // reuse the greeting overlay
    _d.notify();
    try {
      if (_d.graph().controls.oneShotActive) {
        await _realismEvals.evaluateOneShotCall(); // step 10 thin (full in realism_evals)

        if (_evalStatus.cancelled) {
          debugPrint('[Realism] Retroactive scan cancelled');
          _evalStatus.cancelled = false; // Reset the flag so future messages can proceed
          return;
        }
      } else {
        await Future.wait([
          _realismEvals.evaluateRelationshipCall(),
          Future.delayed(kEvalDispatchStagger, () => _realismEvals.evaluateEmotionalStateCall()),
          Future.delayed(kEvalDispatchStagger * 2, () => _realismEvals.evaluatePhysicalStateCall()),
          Future.delayed(kEvalDispatchStagger * 3, () => _realismEvals.evaluateNarrativeCall()),
        ]);

        if (_evalStatus.cancelled) {
          debugPrint('[Realism] Retroactive scan cancelled');
          _evalStatus.cancelled = false;
          return;
        }
      }

      await seedOpeningPosture();

      if (_session.messages.isNotEmpty) {
        _session.messages.last.activeMetadata ??= {};
        _session.messages.last.activeMetadata!['emotion_label'] = _scope.emotion();
        _session.messages.last.activeMetadata!['realism_state'] = _d.snapshot().capture();
      }
      await _d.saveChat();
      _d.notify();
      debugPrint(
        '[Realism] Retroactive scan complete: emotion=${_scope.emotion()}, bond=${_relationshipService.affectionScore}, trust=${_relationshipService.trustLevel}',
      );
    } catch (e) {
      debugPrint('[Realism] Retroactive baseline scan failed: $e');
    } finally {
      isProcessingGreeting = false;
      _d.notify();
    }
  }
}
