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
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/embedding_service.dart';
import 'package:front_porch_ai/services/story/story.dart';
import 'package:front_porch_ai/services/story_pipeline/story_pipeline.dart';
import 'package:front_porch_ai/services/story_repository.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import 'package:front_porch_ai/database/database.dart' hide StoryProject;

export 'package:front_porch_ai/services/story_pipeline/story_lanes.dart';
export 'package:front_porch_ai/services/story_pipeline/story_studio_bible.dart' show StoryPipelineStudioBible;

class StoryPipelineService extends ChangeNotifier {
  final MemoryService _memoryService; // ignore: unused_field - Reserved for future story RAG / memory injection

  final StoryStudioStore store;
  late final StoryPipelineContext _ctx;
  late final StoryPipelineRunner _run;

  bool get isRunning => _ctx.isRunning;
  bool get stopRequested => _ctx.stopRequested;
  String get currentStep => _ctx.currentStep;
  String get statusMessage => _ctx.statusMessage;
  String get streamingText => _ctx.streamingText;
  int get tokenCount => _ctx.tokenCount;

  StoryPipelineService(
    StoryRepository repository,
    LLMService llmService,
    this._memoryService,
    AppDatabase db, {
    StoryStudioStore? store,
    StoryLanes? lanes,
    EmbeddingService? embeddings,
    StoryWorldBrief Function(String worldId)? worldBrief,
  }) : store = store ?? StoryStudioStore() {
    _ctx = StoryPipelineContext(
      repository: repository,
      llmService: llmService,
      db: db,
      store: this.store,
      lanes: lanes,
      loreIndex: StoryLoreIndex(embeddings),
      notify: notifyListeners,
      worldBrief: worldBrief,
    );
    _run = StoryPipelineRunner(_ctx);
    repository.onDelete = this.store.deleteProject;
  }

  void requestStop() => _run.requestStop();

  void updateDatabase(AppDatabase db) {
    _ctx.db = db;
  }

  Future<List<String>> getChatPreviewMessages(StoryProject project) => _run.history.previewMessages(project);

  Future<List<StoryChatSourceRow>> chatSources() => _run.history.chatSources();

  Future<List<StoryChatMember>> groupRoster(String groupId, {String? groupsDir}) => _run.history.groupRoster(groupId, groupsDir: groupsDir);

  Future<void> restoreLaneHosts() => _run.llm.restoreLaneHosts();

  StoryWorldBrief worldBriefFor(String placeId) => _ctx.briefFor(placeId);

  Future<String?> chatSettingId(String sessionId) async => (await _ctx.db.getChatWorldAttachments(sessionId)).primaryId;

  Future<void> runChatDistiller(StoryProject project) => _run.runChatDistiller(project);

  Future<void> runStoryArchitect(StoryProject project) => _run.runStoryArchitect(project);

  Future<void> runActStructurer(StoryProject project) => _run.runActStructurer(project);

  Future<void> runSceneWeaver(StoryProject project, int actIndex) => _run.runSceneWeaver(project, actIndex);

  Future<void> runBeatDirector(StoryProject project, int actIndex, int sceneIndex) => _run.runBeatDirector(project, actIndex, sceneIndex);

  Future<void> runDraftAndEdit(StoryProject project, int actIndex, int sceneIndex, int beatIndex) =>
      _run.runDraftAndEdit(project, actIndex, sceneIndex, beatIndex);

  Future<void> rewriteBeat(StoryProject project, int actIndex, int sceneIndex, int beatIndex, {String directive = ''}) =>
      _run.rewriteBeat(project, actIndex, sceneIndex, beatIndex, directive: directive);

  Future<String?> suggestNarration(StoryProject project, int act, int scene, int beat, String source, String note) =>
      _run.suggestNarration(project, act, scene, beat, source, note);

  Future<void> autoWriteScene(StoryProject project, int actIndex, int sceneIndex) => _run.autoWriteScene(project, actIndex, sceneIndex);

  Future<void> generateFullAct(StoryProject project, int actIndex) => _run.generateFullAct(project, actIndex);

  Future<void> regenerateSceneProse(StoryProject project, int actIndex, int sceneIndex) => _run.regenerateSceneProse(project, actIndex, sceneIndex);

  Future<void> runAutopilot(StoryProject project) => _run.runAutopilot(project);

  Future<bool> writeNextScene(StoryProject project) => _run.writeNextScene(project);

  Future<void> runStoryArc(StoryProject project) => _run.runStoryArc(project);

  Future<void> runCharacterInterview(StoryProject project, String name) => _run.runCharacterInterview(project, name);

  Future<void> planSequenceScenes(StoryProject project, int number) => _run.planSequenceScenes(project, number);

  Future<bool> runBeatValidator(StoryProject project, int actIndex, int sceneIndex, int beatIndex) =>
      _run.quickProse.runBeatValidator(project, actIndex, sceneIndex, beatIndex);

  Future<void> undoContinuityFix(StoryProject project, int act, int index, int beat) => _run.studioProse.undoContinuityFix(project, act, index, beat);

  Future<void> runDirectorPlan(StoryProject project, String directive, {required bool protectWrittenProse, String refinement = ''}) =>
      _run.runDirectorPlan(project, directive, protectWrittenProse: protectWrittenProse, refinement: refinement);

  Future<void> applyDirectorPlan(StoryProject project) => _run.applyDirectorPlan(project);

  Future<void> setDirectorProtection(StoryProject project, bool protect) => _run.director.setProtection(project, protect);

  Future<void> setDirectorActionEnabled(StoryProject project, int index, bool enabled) => _run.director.setActionEnabled(project, index, enabled);

  Future<void> discardDirectorPlan(StoryProject project) => _run.director.discard(project);

  Future<bool> undoDirectorPlan(StoryProject project) => _run.director.undo(project);

  Future<int> addLoreDocument(StoryProject project, String name, String text) => _run.memory.addLoreDocument(project, name, text);

  Future<List<LoreHit>> searchLore(StoryProject project, String query, {int? act, int? index}) =>
      _run.memory.searchLore(project, query, act: act, index: index);

  bool get loreSearchIsSemantic => _run.memory.loreSearchIsSemantic;

  static List<Map<String, String>> generateArchetypes({int count = 10}) => StoryArchetypes.generate(count: count);

  static Map<String, dynamic>? parseJson(String raw) => StoryJson.parseJson(raw);

  String exportAsText(StoryProject project) => StoryContext.exportText(project);

  String exportAsMarkdown(StoryProject project) => StoryContext.exportMarkdown(project);
}
