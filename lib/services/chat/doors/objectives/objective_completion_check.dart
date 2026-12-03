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

import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/database/database.dart' show AppDatabaseMemoryQueries, Objective, ObjectivesCompanion;
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';

class ObjectiveCompletionCheck {
  ObjectiveCompletionCheck(this._door, this._d);

  final ObjectivesDoor _door;
  final ObjectiveDeps _d;

  ObjectiveTurnOps get _ops => _door.turnOps;

  void skip() {
    switch (_d.proposal().skipCheck()) {
      case ObjectiveSkip.notRunning:
        return;
      case ObjectiveSkip.skipped:
        _d.hooks.setStatus('Goal check skipped. Your goals stay as they were.');
      case ObjectiveSkip.tooLate:
        _d.hooks.setStatus('Too late to skip: the goal check already had its answer.');
    }
  }

  Future<void> maybeCheckSync() async {
    final active = _door.activeObjectives;
    if (!_d.hooks.objectivesActive() || active.isEmpty || !_d.hooks.hasChatModel() || _door.isCheckingCompletion) {
      return;
    }

    final time = _d.time();
    final messages = _d.session.messages;
    _door.messagesSinceLastCheck++;
    final charId = active.first.characterId;
    final replanMinutes = objectiveReplanMinutes(
      stamp: lastObjectiveSyncStamp(messages, charId),
      dayNow: time.dayCount,
      clockNow: time.clock,
    );
    final freq = _door.primaryObjective?.checkFrequency ?? active.first.checkFrequency;
    if (replanMinutes == null && _door.messagesSinceLastCheck < freq) {
      final recentLower = messages.reversed.take(8).map((m) => m.promptText).join('\n').toLowerCase();
      final quests = <String>[for (final o in active) ...openQuestMentionTexts(o.objective, _door.tasks.tasksFor(o))];
      if (!objectivesMentionedIn(recentLower, quests, ignore: _door.objectiveIgnoreTokens())) {
        return;
      }
      debugPrint('[Objective] Mention gate: quest touched — checking early');
    }
    _door.messagesSinceLastCheck = 0;
    if (replanMinutes != null) {
      debugPrint('[Objective] Story moved ${replanMinutes}m — re-planning');
    }

    _ops.armed = true;
    try {
      final outcome = await _d.proposal().checkTaskCompletionInBackground(
        elapsedSpan: replanMinutes == null ? '' : objectiveSpanLine(replanMinutes),
      );
      if (outcome == ObjectiveSyncOutcome.applied) {
        final t = _d.time();
        _d.hooks.pendingMetadata()[kObjectiveSyncStampKey] = ObjectiveSyncStamp(
          charId: charId,
          day: t.dayCount,
          clockIso: t.storyClockIso,
        ).toJson();
      }
    } finally {
      _ops.armed = false;
    }
  }

  Future<void> checkInBackground() => _d.proposal().checkTaskCompletionInBackground(countStuck: false);

  Future<void> writeSyncedTasks(Objective obj, List<Map<String, dynamic>> tasks) async {
    if (_ops.armed) {
      _ops.record({'op': 'tasks_changed', 'id': obj.id, 'prev': obj.tasks});
    }
    await _d.db.updateObjective(ObjectivesCompanion(id: drift.Value(obj.id), tasks: drift.Value(jsonEncode(tasks))));
    await _door.loadActiveObjectives();
  }

  Future<void> retireFromSync(Objective obj, ObjectiveEnd end) async {
    final cite = _ops.cite();
    if (_ops.armed) {
      _ops.record({'op': 'deactivated', 'id': obj.id, 'prevStatus': obj.status});
    }
    await _d.db.updateObjective(
      ObjectivesCompanion(
        id: drift.Value(obj.id),
        active: const drift.Value(false),
        status: drift.Value(end == ObjectiveEnd.achieved ? kObjectiveStatusDone : kObjectiveStatusOvertaken),
        endedAt: drift.Value(DateTime.now()),
      ),
    );
    await _rewardEnd(obj, end, cite);
    await _door.loadActiveObjectives();
  }

  Future<void> _rewardEnd(Objective obj, ObjectiveEnd end, List<int> cite) async {
    if (!objectiveEarnsRewards(obj)) return;
    final owner = obj.characterId;
    final group = _d.session.activeGroup != null;
    final moods = _d.mood();
    if (_d.hooks.realismActiveThisMode()) {
      final current = group ? moods.memberState(owner) : moods.state;
      final next = objectiveRewardMood(current: current, end: end, primary: obj.isPrimary, goal: obj.objective);
      if (next != null && !group) {
        moods.set(next.label, next.intensity, cause: next.cause);
      } else if (next != null) {
        if (_ops.armed) {
          _ops.record({'op': 'mood', 'charId': owner, 'prev': current.toStamp()});
        }
        moods.setMember(owner, next);
        final loaded = _d.session.activeCharacter;
        if (loaded != null && _d.characterIdFor(loaded) == owner) {
          moods.set(next.label, next.intensity, cause: next.cause);
        }
      }
    }
    final sessionId = _d.session.currentSessionId;
    final memory = _d.storage().memorySettings;
    if (!memory.journalEnabled || sessionId == null) return;
    final mood = group ? moods.memberState(owner) : moods.state;
    final time = _d.time();
    await _d.journal().addCard(
      sessionId: sessionId,
      characterId: owner,
      content: objectiveDiaryLine(end, obj.objective),
      category: 'moment',
      kind: 'goal',
      sourcePositions: cite,
      storyDay: time.dayCount,
      storyClock: time.storyClockIso,
      emotionLabel: mood.isNeutral ? null : mood.label,
      maxCards: memory.journalMaxCards,
    );
  }

  Future<void> setDormant(Objective obj, bool dormant) async {
    if (_ops.armed) {
      _ops.record({'op': 'status', 'id': obj.id, 'prev': obj.status});
    }
    await _d.db.updateObjective(
      ObjectivesCompanion(id: drift.Value(obj.id), status: drift.Value(dormant ? kObjectiveStatusDormant : null)),
    );
    await _door.loadActiveObjectives();
  }
}
