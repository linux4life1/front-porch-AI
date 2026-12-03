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

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/story_project.dart' as model;

class StoryRepository extends ChangeNotifier {
  AppDatabase _db;
  List<model.StoryProject> _projects = [];
  bool _isLoading = false;

  List<model.StoryProject> get projects => List.unmodifiable(_projects);
  bool get isLoading => _isLoading;

  Future<void> Function(String id)? onDelete;

  StoryRepository(this._db);

  void updateDatabase(AppDatabase db) {
    _db = db;
  }

  Future<void> loadProjects() async {
    _isLoading = true;
    notifyListeners();

    try {
      final rows = await _db.getAllStoryProjects();
      _projects = rows.map((row) {
        final project = model.StoryProject.fromJsonString(row.data);
        project.dbId = row.id;
        return project;
      }).toList();
    } catch (e) {
      debugPrint('[StoryRepo] Error loading projects: $e');
      _projects = [];
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<model.StoryProject> createProject({String title = 'Untitled Story'}) async {
    final project = model.StoryProject(title: title);
    final id = await _db.insertStoryProject(
      StoryProjectsCompanion(title: Value(title), data: Value(project.toJsonString())),
    );
    project.dbId = id;
    _projects.insert(0, project);
    notifyListeners();
    return project;
  }

  Future<void> saveProject(model.StoryProject project) async {
    project.updatedAt = DateTime.now();
    project.normalize();
    if (project.dbId == null) {
      final id = await _db.insertStoryProject(
        StoryProjectsCompanion(title: Value(project.title), data: Value(project.toJsonString())),
      );
      project.dbId = id;
      _projects.insert(0, project);
      notifyListeners();
      return;
    }
    await _db.updateStoryProject(
      StoryProjectsCompanion(
        id: Value(project.dbId!),
        title: Value(project.title),
        data: Value(project.toJsonString()),
        updatedAt: Value(project.updatedAt),
      ),
    );
    notifyListeners();
  }

  Future<void> replaceProject(model.StoryProject project) async {
    final index = _projects.indexWhere((p) => p.dbId == project.dbId);
    if (index == -1) {
      _projects.insert(0, project);
    } else {
      _projects[index] = project;
    }
    await saveProject(project);
  }

  Future<void> deleteProject(String id) async {
    await _db.deleteStoryProject(id);
    _projects.removeWhere((p) => p.dbId == id);
    notifyListeners();
    await onDelete?.call(id);
  }

  model.StoryProject? getById(String id) {
    try {
      return _projects.firstWhere((p) => p.dbId == id);
    } catch (_) {
      return null;
    }
  }
}
