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

import 'package:front_porch_ai/database/database.dart' show AppDatabaseMemoryQueries, Objective, ObjectivesCompanion;
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';

class ObjectiveTaskEditor {
  ObjectiveTaskEditor(this._door, this._d);

  final ObjectivesDoor _door;
  final ObjectiveDeps _d;

  List<Map<String, dynamic>> tasksFor(Objective obj) {
    try {
      return (jsonDecode(obj.tasks) as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  Future<void> generate(Objective obj, {int taskCount = 5, bool nsfw = false}) =>
      _d.proposal().generateObjectiveTasks(obj, taskCount: taskCount, nsfw: nsfw);

  Future<void> updateCheckFrequency(Objective obj, int frequency) async {
    await _d.db.updateObjective(ObjectivesCompanion(id: drift.Value(obj.id), checkFrequency: drift.Value(frequency)));
    await _door.loadActiveObjectives();
  }

  Future<void> toggle(Objective obj, int taskIndex) async {
    final tasks = tasksFor(obj);
    if (taskIndex < 0 || taskIndex >= tasks.length) return;
    tasks[taskIndex]['completed'] = !(tasks[taskIndex]['completed'] as bool);
    await _write(obj, tasks);
  }

  Future<void> update(Objective obj, int taskIndex, String description) async {
    final tasks = tasksFor(obj);
    if (taskIndex < 0 || taskIndex >= tasks.length) return;
    if (description.trim().isEmpty) return;
    tasks[taskIndex]['description'] = description.trim();
    tasks[taskIndex].remove(kStuckChecksKey);
    await _write(obj, tasks);
  }

  Future<void> add(Objective obj, String description) async {
    if (description.trim().isEmpty) return;
    final tasks = tasksFor(obj);
    tasks.add({'description': description.trim(), 'completed': false});
    await _write(obj, tasks);
  }

  Future<void> remove(Objective obj, int taskIndex) async {
    final tasks = tasksFor(obj);
    if (taskIndex < 0 || taskIndex >= tasks.length) return;
    tasks.removeAt(taskIndex);
    await _write(obj, tasks);
  }

  Future<void> _write(Objective obj, List<Map<String, dynamic>> tasks) async {
    await _d.db.updateObjective(ObjectivesCompanion(id: drift.Value(obj.id), tasks: drift.Value(jsonEncode(tasks))));
    await _door.loadActiveObjectives();
  }
}
