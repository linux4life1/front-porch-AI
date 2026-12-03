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

import 'package:front_porch_ai/database/database.dart' show AppDatabaseMemoryQueries, Objective;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objective_completion_check.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objective_deps.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objective_task_editor.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objective_turn_ops.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objective_writer.dart';

export 'package:front_porch_ai/services/chat/doors/objectives/objective_completion_check.dart';
export 'package:front_porch_ai/services/chat/doors/objectives/objective_deps.dart';
export 'package:front_porch_ai/services/chat/doors/objectives/objective_task_editor.dart';
export 'package:front_porch_ai/services/chat/doors/objectives/objective_turn_ops.dart';
export 'package:front_porch_ai/services/chat/doors/objectives/objective_writer.dart';

class ObjectivesDoor extends ChangeNotifier {
  ObjectivesDoor(this._d);

  final ObjectiveDeps _d;

  late final ObjectiveTurnOps turnOps = ObjectiveTurnOps(this, _d);
  late final ObjectiveCompletionCheck completion = ObjectiveCompletionCheck(this, _d);
  late final ObjectiveTaskEditor tasks = ObjectiveTaskEditor(this, _d);
  late final ObjectiveWriter writer = ObjectiveWriter(this, _d);

  List<Objective> activeObjectives = [];

  ObjectiveTally objectiveTally = ObjectiveTally.none;

  bool isCheckingCompletion = false;

  int messagesSinceLastCheck = 0;

  bool objectiveNsfwTasks = false;
  int objectiveTaskCount = 5;

  final Map<String, List<Objective>> groupObjectives = {};

  ChatSessionState get _session => _d.session;

  Objective? get primaryObjective => activeObjectives.where((o) => o.isPrimary).firstOrNull;
  List<Objective> get secondaryObjectives => activeObjectives.where((o) => !o.isPrimary).toList();

  bool get inObjectiveTurn => turnOps.inTurn;

  Future<void> revertTurn(ChatMessage rejected) => turnOps.revert(rejected);

  void resetForChatSwitch() {
    activeObjectives = [];
    messagesSinceLastCheck = 0;
    isCheckingCompletion = false;
  }

  CharacterCard? ownerCard(Objective obj) {
    if (_session.activeGroup == null) return _session.activeCharacter;
    for (final c in _session.groupCharacters) {
      if (_d.characterIdFor(c) == obj.characterId) return c;
    }
    return null;
  }

  Future<void> loadActiveObjectives() async {
    if (_session.activeCharacter == null && _session.activeGroup != null && _session.currentSessionId != null) {
      await loadObjectivesForCurrentSpeaker();
      return;
    }
    if (_session.activeCharacter == null || _session.currentSessionId == null) {
      activeObjectives = [];
      objectiveTally = ObjectiveTally.none;
      messagesSinceLastCheck = 0;
      isCheckingCompletion = false;
      _d.hooks.zeroSessionFlags();
      _d.hooks.clearToday();
      return;
    }
    final charId = _d.characterIdFor(_session.activeCharacter!);
    try {
      activeObjectives = await _d.db.getActiveObjectives(charId, chatId: _session.currentSessionId!);
      objectiveTally = objectiveTallyFrom(
        charId,
        await _d.db.getObjectivesForCharacter(charId, chatId: _session.currentSessionId),
      );
      for (final obj in activeObjectives) {
        debugPrint('[Objective] Loaded: ${obj.objective} (Primary: ${obj.isPrimary})');
      }
    } catch (e) {
      debugPrint('[Objective] Failed to load (will run without objectives this session): $e');
      activeObjectives = [];
    }
    await _d.hooks.rebindToday();
    notifyListeners();
  }

  Future<void> loadObjectivesForCurrentSpeaker() async {
    if (_session.activeGroup == null || _session.currentSessionId == null) {
      return;
    }
    final speaker = _d.hooks.nextSpeaker() ?? _session.groupCharacters.firstOrNull;
    if (speaker == null) {
      activeObjectives = [];
      objectiveTally = ObjectiveTally.none;
      messagesSinceLastCheck = 0;
      isCheckingCompletion = false;
      _d.hooks.zeroSessionFlags();
      notifyListeners();
      return;
    }
    await _loadAllFor(_d.characterIdFor(speaker));
  }

  Future<void> focusObjectivesForGroupCharacter(CharacterCard character) async {
    if (_session.activeGroup == null) return;
    await _loadAllFor(_d.characterIdFor(character));
  }

  Future<void> _loadAllFor(String charId) async {
    final objs = await _d.db.getObjectivesForCharacter(charId, chatId: _session.currentSessionId);
    activeObjectives = objs.where((o) => o.active).toList();
    objectiveTally = objectiveTallyFrom(charId, objs);
    await _d.hooks.rebindToday();
    notifyListeners();
  }

  List<Objective> getObjectivesForGroupCharacter(CharacterCard character) {
    if (_session.activeGroup == null) return activeObjectives;
    final id = _d.characterIdFor(character);
    return groupObjectives[id] ?? const <Objective>[];
  }

  Future<List<Objective>> getActiveObjectivesFor(CharacterCard character) async {
    if (_session.currentSessionId == null) return const [];
    final charId = _d.characterIdFor(character);
    try {
      return await _d.db.getActiveObjectives(charId, chatId: _session.currentSessionId!);
    } catch (e) {
      debugPrint('[Objective] Failed to load for ${character.name}: $e');
      return const [];
    }
  }

  void forceCheckCompletion() {
    if (!_d.hooks.objectivesActive() || activeObjectives.isEmpty) return;
    completion.checkInBackground();
    notifyListeners(); // trigger UI to show spinner
  }

  Set<String> objectiveIgnoreTokens() => <String>{
    for (final c in [?_session.activeCharacter, ..._session.groupCharacters])
      ...c.name.toLowerCase().split(RegExp(r'[^a-z0-9]+')),
    ..._d.personas().persona.name.toLowerCase().split(RegExp(r'[^a-z0-9]+')),
  }..remove('');

  Future<List<String>> recentEndedLines() async {
    final sid = _session.currentSessionId;
    final card = _session.activeCharacter;
    if (sid == null || card == null) return const [];
    try {
      final rows = await _d.db.getObjectivesForCharacter(_d.characterIdFor(card), chatId: sid);
      return recentEndedObjectiveLines(rows);
    } catch (e) {
      debugPrint('[Objective] Could not read finished goals: $e');
      return const [];
    }
  }
}
