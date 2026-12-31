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
import 'package:front_porch_ai/services/story_stage_params.dart';

class StoryQuickProse {
  StoryQuickProse(this._ctx, this._llm);

  final StoryPipelineContext _ctx;
  final StoryLlmCaller _llm;

  Future<void> draftAndEdit(StoryProject project, int actIndex, int sceneIndex, int beatIndex, {String directive = ''}) async {
    _ctx.running = true;
    final sId = '$actIndex-$sceneIndex';
    final bId = '$sId-$beatIndex';

    try {
      final sceneBeats = project.beats[sId];
      final actScenes = project.scenes[actIndex];
      if (sceneBeats == null || beatIndex < 0 || beatIndex >= sceneBeats.length || actScenes == null || sceneIndex < 0 || sceneIndex >= actScenes.length) {
        _ctx.setStatus('Drafter', 'That beat is no longer part of this scene.');
        return;
      }
      final beat = sceneBeats[beatIndex];
      final scene = actScenes[sceneIndex];

      _ctx.setStatus('Drafter', 'Writing beat ${beatIndex + 1}: ${beat.type}...');

      final prevBeatText = beatIndex > 0 ? project.prose['$sId-${beatIndex - 1}']?.final_ ?? '' : '';
      final nextBeat = beatIndex + 1 < (project.beats[sId]?.length ?? 0) ? project.beats[sId]![beatIndex + 1] : null;

      final world = _ctx.worldFor(project);
      final settingNow = StoryWorldContext.settingNow(world, scene);
      final lore = (await _ctx.loreIndex.search(
        '${scene.title}. ${scene.location}. ${beat.description}',
        StoryLoreIndex.knownAt(project, actIndex, sceneIndex),
        limit: 4,
        preferTags: StoryWorldContext.preferTags(world, scene),
      )).map((h) => '- ${h.entry.topic}: ${h.entry.detail}').join('\n');

      final voices = scene.castNames
          .map((name) {
            final char = project.cast.where((c) => c.name == name).firstOrNull;
            return char != null ? '${char.name} (${char.role}): ${char.description}' : name;
          })
          .join('\n');

      final check = project.slopCheck ? SlopCheck.forBeat(project, actIndex, sceneIndex, beatIndex) : null;
      final original = project.prose[bId];
      final source = original?.final_ ?? original?.draft ?? '';
      final drafterPrompt =
          '''${StoryPrompts.drafter(project)}

## Scene: ${scene.title}
${scene.description}

## Current Beat (${beat.type})
${beat.description}

## Emotional Shift: ${beat.emotionalShift}
## Pacing: ${beat.pacing == 0
              ? 'SLOW — atmospheric, sensory details'
              : beat.pacing == 1
              ? 'BALANCED — dialogue-heavy'
              : 'FAST — action, rapid decisions'}
## Valence: ${beat.valence}

## Characters Present
$voices
${settingNow.isEmpty ? '' : '\n## Where\n$settingNow\n'}
${lore.isEmpty ? '' : '\n## Relevant lore\n$lore\n'}
## Style & Tone
${project.style.writingGuide}

${StudioProsePrompts.bannedBlock(project)}
${check?.guidance ?? ''}
${directive.isEmpty ? '' : StudioContext.block('original_beat', source)}
${StudioContext.block('author_directive', directive)}

${prevBeatText.isNotEmpty ? '## Previous Beat Text (continue from here)\n$prevBeatText' : '## This is the FIRST beat of the scene.'}

${nextBeat != null ? '## Next Beat Preview (end just before this)\n${nextBeat.description}' : '## This is the LAST beat of the scene. Bring it to a satisfying close.'}

Write the prose now. Return ONLY the prose text, no commentary.''';

      final draft = StoryJson.stripThinkTags(
        await _llm.callLLM(
          drafterPrompt + StoryDialogue.prompt(project.cast),
          maxLength: 1024,
          stage: StoryStageParams.prose,
          project: project,
          role: StoryRole.prose,
          label: 'Drafter',
        ),
      ).trim();

      final prose = StoryDialogue.decode(draft, project.cast);
      if ((prose.draft ?? '').trim().isEmpty) throw StoryStageException('The drafter returned no prose. Try again.');
      if (original == null) project.prose[bId] = prose;
      _ctx.notify();

      _ctx.setStatus('Editor', 'Polishing beat ${beatIndex + 1}...');

      final editorPrompt =
          '''${StoryPrompts.editor(project)}

## Context
Scene: ${scene.title}
Beat: ${beat.description}
Previous beat text: ${prevBeatText.isNotEmpty ? prevBeatText.substring(0, (prevBeatText.length).clamp(0, 500)) : 'Start of scene'}
${nextBeat != null ? 'Next beat plan: ${nextBeat.description}' : 'This is the final beat.'}

${StudioContext.block('editor_suggestions', check?.notes(prose.draft!) ?? '')}
${StudioContext.block('author_directive', directive)}
## Draft to Polish:
$draft

Return ONLY the polished prose text.''';

      final edited = StoryJson.stripThinkTags(
        await _llm.callLLM(
          editorPrompt + StoryDialogue.prompt(project.cast),
          maxLength: 1024,
          stage: StoryStageParams.editing,
          project: project,
          role: StoryRole.prose,
          label: 'Editor',
        ),
      ).trim();
      final polished = StoryDialogue.decode(edited, project.cast);
      if ((polished.draft ?? '').trim().isEmpty) throw StoryStageException('The editor returned no prose. Try again.');
      prose.final_ = polished.draft;
      prose.dialogue = {...prose.dialogue, ...polished.dialogue};

      project.prose[bId] = prose;
      await _ctx.repository.saveProject(project);
      _ctx.setStatus('Editor', 'Beat ${beatIndex + 1} complete!');
    } catch (e) {
      _ctx.setStatus('Editor', 'Error: $e');
      rethrow;
    } finally {
      _ctx.running = false;
      _ctx.notify();
    }
  }

  Future<void> _archivist(StoryProject project, int actIndex, int sceneIndex) async {
    _ctx.running = true;
    _ctx.setStatus('Archivist', 'Archiving world updates...');

    try {
      final sId = '$actIndex-$sceneIndex';
      final sceneText = StringBuffer();
      for (int i = 0; i < (project.beats[sId]?.length ?? 0); i++) {
        final prose = project.prose['$sId-$i'];
        if (prose?.final_ != null) sceneText.writeln(prose!.final_);
      }

      if (sceneText.isEmpty) return;

      final prompt =
          '''${StoryPrompts.archivist(project.promptTier)}

## Text to Analyze:
${sceneText.toString().substring(0, sceneText.length.clamp(0, 3000))}

## Current Cast: ${project.cast.map((c) => c.name).join(', ')}
## Existing Lore: ${project.lore.map((l) => l.topic).join(', ')}''';

      final response = await _llm.callLLM(prompt, maxLength: 2048, project: project, label: 'Archivist');
      final json = StoryQuickXml.parse('archivist', response);

      if (json != null) {
        if (json['cast_updates'] != null) {
          for (final up in json['cast_updates'] as List) {
            final name = up['name'];
            final idx = project.cast.indexWhere((c) => c.name == name);
            if (idx != -1) {
              final char = project.cast[idx];
              if (up['append_history'] != null) {
                char.details['history'] = '${char.details['history'] ?? ''}\n${up['append_history']}';
              }
              if (up['append_story_events'] != null) {
                char.details['story_events'] = '${char.details['story_events'] ?? ''}\n- ${up['append_story_events']}';
              }
              if (up['update_goals'] != null) {
                char.details['goals'] = up['update_goals'];
              }
            }
          }
        }

        if (json['lore_updates'] != null) {
          for (final up in json['lore_updates'] as List) {
            final entry = StoryLoreEntry.fromJson(up);
            entry.validFromAct = actIndex + 1;
            entry.validFromScene =
                (project.scenes[actIndex]?.indexOf(project.scenes[actIndex]!.firstWhere((s) => true, orElse: () => project.scenes[actIndex]!.first)) ?? 0) + 1;
            if (!project.lore.any((l) => l.topic == entry.topic)) {
              project.lore.add(entry);
            }
          }
        }

        await _ctx.repository.saveProject(project);
      }

      _ctx.setStatus('Archivist', 'World updated!');
    } catch (e) {
      _ctx.setStatus('Archivist', 'Error: $e');
    } finally {
      _ctx.running = false;
      _ctx.notify();
    }
  }

  Future<bool> runBeatValidator(StoryProject project, int actIndex, int sceneIndex, int beatIndex) async {
    final sId = '$actIndex-$sceneIndex';
    final nextBeatIndex = beatIndex + 1;
    if (nextBeatIndex >= (project.beats[sId]?.length ?? 0)) return true;

    _ctx.setStatus('Validator', 'Checking continuity...');

    try {
      final prose = project.prose['$sId-$beatIndex']?.final_ ?? '';
      final nextBeat = project.beats[sId]![nextBeatIndex];
      final scene = project.scenes[actIndex]![sceneIndex];

      final prompt =
          '''${StoryPrompts.beatValidator(project.promptTier)}

Scene Goal: ${scene.description}
Written Prose Summary: ${prose.substring(0, prose.length.clamp(0, 500))}
Next Beat Plan: ${nextBeat.description}''';

      final response = await _llm.callLLM(prompt, maxLength: 2048, project: project, label: 'Beat Validator');
      final json = StoryQuickXml.parse('validator', response);

      if (json != null && json['valid'] == false && json['rectified_beats'] != null) {
        final rectified = (json['rectified_beats'] as List).map((b) => StoryBeat.fromJson(b)).toList();

        final currentBeats = project.beats[sId]!;
        final keptBeats = currentBeats.sublist(0, beatIndex + 1);
        project.beats[sId] = [...keptBeats, ...rectified];

        await _ctx.repository.saveProject(project);
        return false;
      }

      return true;
    } catch (e) {
      debugPrint('[StoryPipeline] Validator error: $e');
      return true; // Continue if validator fails
    }
  }

  Future<void> autoWriteScene(StoryProject project, int actIndex, int sceneIndex) async {
    final sId = '$actIndex-$sceneIndex';
    if (project.beats[sId]?.isEmpty ?? true) return;

    final beatCeiling = (project.beats[sId]?.length ?? 0) + 24;
    project.autoBannedPhrases = StoryQuality.overusedPhrases(
      StoryQuality.recentProse(project, actIndex, sceneIndex),
      exclude: [...project.cast.map((c) => c.name), ...project.bannedPhrases],
    );
    for (int i = 0; i < (project.beats[sId]?.length ?? 0) && i < beatCeiling; i++) {
      final bId = '$sId-$i';
      if (project.prose[bId]?.final_ != null) continue; // Skip already written

      await draftAndEdit(project, actIndex, sceneIndex, i);
      _ctx.running = true;

      if (i < (project.beats[sId]?.length ?? 0) - 1) {
        await runBeatValidator(project, actIndex, sceneIndex, i);
      }
    }

    await _archivist(project, actIndex, sceneIndex);
  }
}
