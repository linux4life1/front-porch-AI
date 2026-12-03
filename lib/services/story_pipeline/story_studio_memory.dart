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
import 'package:front_porch_ai/services/story/story.dart';
import 'package:front_porch_ai/services/story_pipeline/story_pipeline.dart';

class StoryStudioMemory {
  StoryStudioMemory(this._ctx, this._llm);

  final StoryPipelineContext _ctx;
  final StoryLlmCaller _llm;

  Future<void> archive(StoryProject project, int act, int index) async {
    final text = project.sceneText(act, index);
    if (text.isEmpty) return;
    final scene = project.scenes[act]![index];
    final stage = 'Archivist: ${project.sceneLabel(act, index)}';
    _ctx.running = true;
    _ctx.setStatus(stage, 'Noting what "${scene.title}" established…');
    try {
      StoryContinuity.forgetScene(project, scene.id);
      final reply = await _llm.callLLM(
        StudioArchivePrompts.archivist(project, act, index, text),
        maxLength: 2048,
        project: project,
        role: StoryRole.review,
        label: stage,
        tool: StoryTools.archive,
      );
      StudioParseProse.applyArchive(project, act, index, StoryXml.clean(reply));
      await _ctx.repository.saveProject(project);
      _ctx.setStatus(stage, 'World updated!');
    } on StoryStoppedException {
      rethrow;
    } catch (e) {
      debugPrint('[StoryPipeline] Studio archivist failed: $e');
      _ctx.setStatus(stage, 'Could not archive this scene: $e');
    } finally {
      _ctx.running = false;
      _ctx.notify();
    }
  }

  Future<void> archiveMissed(StoryProject project) async {
    for (final ref in project.orderedScenes) {
      final count = project.beats[StoryProjectShape.sceneKey(ref.act, ref.index)]?.length ?? 0;
      if (count == 0 || project.beatsWritten(ref.act, ref.index) < count || ref.scene.summary.isNotEmpty) {
        continue;
      }
      await archive(project, ref.act, ref.index);
    }
  }

  Future<void> sequenceSummary(StoryProject project, int number) async {
    final sequence = project.sequenceByNumber(number);
    final act = project.actIndexForSequence(number);
    if (sequence == null || act < 0 || sequence.summary.isNotEmpty) return;
    final indexes = project.sceneIndexesInSequence(number);
    if (indexes.isEmpty) return;
    final scenes = project.scenes[act]!;
    final done = indexes.every((i) {
      final count = project.beats[StoryProjectShape.sceneKey(act, i)]?.length ?? 0;
      return count > 0 && project.beatsWritten(act, i) == count;
    });
    if (!done) return;
    final stage = 'Story so far: Sequence $number';
    _ctx.running = true;
    _ctx.setStatus(stage, 'Summing up "${sequence.title}"…');
    try {
      final summaries = indexes
          .map((i) {
            final s = scenes[i];
            return '${project.sceneLabel(act, i)} ${s.title}: '
                '${s.summary.isEmpty ? s.description : s.summary}';
          })
          .join('\n');
      final reply = await _llm.callLLM(
        StudioArchivePrompts.sequenceSummary(project, sequence, summaries),
        maxLength: 768,
        project: project,
        role: StoryRole.review,
        label: stage,
        tool: StoryTools.sequenceSummary,
      );
      final cleaned = StoryXml.clean(reply);
      final summary = StoryXml.tag(cleaned, 'story_so_far');
      sequence.summary = summary.isNotEmpty ? summary : StoryXml.strip(cleaned);
      await _ctx.repository.saveProject(project);
    } on StoryStoppedException {
      rethrow;
    } catch (e) {
      debugPrint('[StoryPipeline] Sequence summary failed: $e');
    } finally {
      _ctx.running = false;
      _ctx.notify();
    }
  }

  Future<int> addLoreDocument(StoryProject project, String name, String text) async {
    final tag = 'file:$name';
    project.lore.removeWhere((l) => l.relatedTo.contains(tag));
    final entries = StoryLoreIndex.chunkDocument(name, text);
    project.lore.addAll(entries);
    await _ctx.repository.saveProject(project);
    _ctx.notify();
    return entries.length;
  }

  Future<List<LoreHit>> searchLore(StoryProject project, String query, {int? act, int? index}) => _ctx.loreIndex.search(
    query,
    act == null || index == null ? project.lore : StoryLoreIndex.knownAt(project, act, index),
    limit: 6,
  );

  bool get loreSearchIsSemantic => _ctx.loreIndex.semantic;
}
