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
import 'dart:convert';

import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'package:front_porch_ai/database/database.dart' show AppDatabaseMemoryQueries, Objective, ObjectivesCompanion;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';

class ObjectiveWriter {
  ObjectiveWriter(this._door, this._d);

  final ObjectivesDoor _door;
  final ObjectiveDeps _d;

  ChatSessionState get _session => _d.session;

  bool _isGroupMember(CharacterCard? card) =>
      card != null && _session.groupCharacters.any((c) => _d.characterIdFor(c) == _d.characterIdFor(card));

  Future<void> setObjective(
    String goal, {
    bool isPrimary = true,
    CharacterCard? targetCharacter,
    bool autoGenerateTasks = false,
    bool recordTurnOps = false,
    String? servedAmbition,
    String origin = kObjectiveOriginUser,
  }) async {
    if (goal.trim().isEmpty) return;
    if (_session.currentSessionId == null) return;

    CharacterCard? target = targetCharacter;
    if (target == null) {
      if (_session.activeGroup != null) {
        if (_isGroupMember(_session.activeCharacter)) {
          target = _session.activeCharacter;
        } else {
          target = _d.hooks.nextSpeaker() ?? _session.groupCharacters.firstOrNull;
        }
      } else {
        target = _session.activeCharacter;
      }
    }
    if (target == null) return;

    final charId = _d.characterIdFor(target);
    final ops = _door.turnOps;

    if (isPrimary) {
      final existing = await _d.db.getObjectivesForCharacter(charId, chatId: _session.currentSessionId);
      for (final obj in existing) {
        if (obj.active && obj.isPrimary) {
          await _d.db.updateObjective(
            ObjectivesCompanion(id: drift.Value(obj.id), isPrimary: const drift.Value(false)),
          );
          if (recordTurnOps) {
            ops.record({'op': 'demoted', 'id': obj.id, 'charId': charId});
          }
        }
      }
    } else {
      final currentSecondaries = _door.secondaryObjectives;
      final cap = _d.maxSecondaryObjectives;
      if (currentSecondaries.length >= cap) {
        final drop = currentSecondaries.length - (cap - 1);
        for (var i = 0; i < drop; i++) {
          await _d.db.updateObjective(
            ObjectivesCompanion(id: drift.Value(currentSecondaries[i].id), active: const drift.Value(false)),
          );
          if (recordTurnOps) {
            ops.record({'op': 'evicted', 'id': currentSecondaries[i].id});
          }
        }
      }
    }

    final newId = const Uuid().v4();
    await _d.db.insertObjective(
      ObjectivesCompanion.insert(
        id: newId,
        characterId: charId,
        objective: goal.trim(),
        chatId: drift.Value(_session.currentSessionId),
        active: const drift.Value(true),
        isPrimary: drift.Value(isPrimary),
        servedAmbition: drift.Value(servedAmbition),
        origin: drift.Value(origin),
      ),
    );
    if (recordTurnOps) {
      ops.record({'op': 'created', 'id': newId, 'charId': charId, 'origin': origin, 'primary': isPrimary});
    }

    await _door.loadActiveObjectives();
    _door.messagesSinceLastCheck = 0;

    if (autoGenerateTasks) {
      try {
        final forChar = await _door.getActiveObjectivesFor(target);
        final matches = forChar.where((o) => o.id == newId);
        final addedObj = matches.isNotEmpty ? matches.first : null;
        if (addedObj != null) {
          unawaited(_door.tasks.generate(addedObj, taskCount: isPrimary ? 5 : 3, nsfw: false));
        }
      } catch (_) { /* no-op */ }
    }
  }

  Future<String?> insertTodaySideQuest(String goal, {String? id}) async {
    if (goal.trim().isEmpty || _session.currentSessionId == null) return null;
    CharacterCard? target;
    if (_session.activeGroup != null) {
      final replyId = _session.messages.reversed
          .where((m) => !m.isUser && m.sender != 'System')
          .firstOrNull
          ?.characterId;
      final groupCharacters = _session.groupCharacters;
      target =
          groupCharacters.where((c) => _d.characterIdFor(c) == replyId).firstOrNull ??
          (_isGroupMember(_session.activeCharacter)
              ? _session.activeCharacter
              : (_d.hooks.nextSpeaker() ?? groupCharacters.firstOrNull));
    } else {
      target = _session.activeCharacter;
    }
    if (target == null) return null;
    final newId = id ?? const Uuid().v4();
    await _d.db.insertObjective(
      ObjectivesCompanion.insert(
        id: newId,
        characterId: _d.characterIdFor(target),
        objective: goal.trim(),
        chatId: drift.Value(_session.currentSessionId),
        active: const drift.Value(true),
        isPrimary: const drift.Value(false),
        servedAmbition: const drift.Value(null),
        origin: const drift.Value(kObjectiveOriginPlanner),
      ),
    );
    if (_door.inObjectiveTurn) {
      _door.turnOps.record({'op': 'created', 'id': newId});
    }
    await _d.hooks.holdToday(newId);
    await _door.loadActiveObjectives();
    return newId;
  }

  Future<void> promote(Objective obj) async {
    if (_session.currentSessionId == null) return;
    final existing = await _d.db.getObjectivesForCharacter(obj.characterId, chatId: _session.currentSessionId);
    for (final o in existing) {
      if (o.active && o.isPrimary && o.id != obj.id) {
        await _d.db.updateObjective(ObjectivesCompanion(id: drift.Value(o.id), isPrimary: const drift.Value(false)));
      }
    }
    await _d.db.updateObjective(ObjectivesCompanion(id: drift.Value(obj.id), isPrimary: const drift.Value(true)));
    await _d.hooks.releaseToday(obj.id);
    await _door.loadActiveObjectives();
  }

  Future<void> clear(Objective obj) async {
    await _d.db.updateObjective(ObjectivesCompanion(id: drift.Value(obj.id), active: const drift.Value(false)));
    await _door.loadActiveObjectives();
    _door.messagesSinceLastCheck = 0;
  }

  void importAuthoredTask(FrontPorchExtensions? ext, {CharacterCard? target}) {
    final task = ext?.currentTask.trim() ?? '';
    if (task.isEmpty) return;
    Future.microtask(() async {
      final who = target ?? _session.activeCharacter;
      if (who != null) {
        final open = await _door.getActiveObjectivesFor(who);
        final same = task.toLowerCase();
        if (open.any((o) => o.objective.trim().toLowerCase() == same)) return;
      }
      await setObjective(task, isPrimary: true, targetCharacter: target, origin: kObjectiveOriginCard);
      debugPrint(
        '[Objective] Imported authored task'
        '${target != null ? ' for ${target.name}' : ''}: $task',
      );
    });
  }

  Future<void> seedImportedMemberObjectivesIfPresent() async {
    if (_session.activeGroup == null || _session.currentSessionId == null) {
      return;
    }

    try {
      final stateJson = _session.activeGroup!.defaultMemberRealismState;
      if (stateJson.isEmpty || stateJson == '{}') return;

      final map = jsonDecode(stateJson);
      if (map is! Map) return;

      final importedObj = map['imported_member_objectives'];
      if (importedObj is! Map) return;

      for (final entry in importedObj.entries) {
        final charId = entry.key.toString();
        final list = entry.value as List? ?? [];
        for (final objData in list) {
          final objMap = objData as Map<String, dynamic>? ?? {};
          await _d.db.insertObjective(
            ObjectivesCompanion.insert(
              id: const Uuid().v4(),
              characterId: charId,
              chatId: drift.Value(_session.currentSessionId!),
              objective: objMap['objective']?.toString() ?? 'Imported objective',
              tasks: drift.Value(objMap['tasks']?.toString() ?? '[]'),
              active: const drift.Value(true),
              isPrimary: drift.Value(objMap['isPrimary'] == true),
              checkFrequency: drift.Value((objMap['checkFrequency'] as num?)?.toInt() ?? 3),
              injectionDepth: drift.Value((objMap['injectionDepth'] as num?)?.toInt() ?? 4),
              origin: drift.Value(objMap['origin'] as String? ?? kObjectiveOriginCard),
            ),
          );
        }
      }

      map.remove('imported_member_objectives');
      _session.activeGroup!.defaultMemberRealismState = jsonEncode(map);
      await _d.hooks.groupRepository()?.save(_session.activeGroup!);
      await _d.saveChat();
    } catch (e) {
      debugPrint('[Objective] Imported member objectives seed failed: $e');
    }
  }
}
