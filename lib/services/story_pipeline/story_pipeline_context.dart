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
import 'package:front_porch_ai/database/database.dart' hide StoryProject;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/story/story.dart';
import 'package:front_porch_ai/services/story_pipeline/story_pipeline.dart';
import 'package:front_porch_ai/services/story_repository.dart';

class StoryPipelineContext {
  StoryPipelineContext({
    required this.repository,
    required this.llmService,
    required this.db,
    required this.store,
    required this.lanes,
    required this.loreIndex,
    required VoidCallback notify,
    StoryWorldBrief Function(String worldId)? worldBrief,
  }) : _notify = notify,
       _worldBrief = worldBrief ?? _noWorld;

  static StoryWorldBrief _noWorld(String _) => StoryWorldBrief(chain: const [], places: const []);

  final StoryWorldBrief Function(String worldId) _worldBrief;

  StoryWorldBrief worldFor(StoryProject project) => briefFor(project.worldId ?? '');

  StoryWorldBrief briefFor(String worldId) => worldId.isEmpty ? _noWorld('') : _worldBrief(worldId);

  final StoryRepository repository;
  final LLMService llmService;

  AppDatabase db;

  final StoryStudioStore store;
  final StoryLanes? lanes;
  final StoryLoreIndex loreIndex;
  final VoidCallback _notify;

  bool running = false;
  String currentStep = '';
  String statusMessage = '';
  String streamingText = '';
  int tokenCount = 0;

  int depth = 0;
  bool stopRequested = false;

  bool get isRunning => running || depth > 0;

  void setStatus(String step, String message) {
    currentStep = step;
    statusMessage = message;
    notify();
  }

  void notify() => _notify();
}
