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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/story/story.dart';
import 'package:front_porch_ai/services/story_pipeline/story_pipeline.dart';
import 'package:front_porch_ai/services/story_stage_params.dart';

class StoryQuickActs {
  StoryQuickActs(this._ctx, this._llm, this._planning);

  final StoryPipelineContext _ctx;
  final StoryLlmCaller _llm;
  final StoryQuickPlanning _planning;

  Future<void> fullAct(StoryProject project, int actIndex) async {
    _ctx.running = true;
    final act = project.acts[actIndex];

    try {
      if (project.scenes[actIndex] == null || project.scenes[actIndex]!.isEmpty) {
        _ctx.setStatus('Act ${act.number}: Scenes', 'Generating scenes for "${act.title}"...');
        await _planning.scenes(project, actIndex);
        _ctx.running = true;
      }

      final scenes = project.scenes[actIndex] ?? [];
      if (scenes.isEmpty) {
        throw Exception('No scenes generated for Act ${act.number}');
      }

      for (int sceneIdx = 0; sceneIdx < scenes.length; sceneIdx++) {
        final sId = '$actIndex-$sceneIdx';
        if (project.beats[sId] == null || project.beats[sId]!.isEmpty) {
          _ctx.setStatus('Act ${act.number}: Beats', 'Planning beats for scene ${sceneIdx + 1}/${scenes.length}...');
          await _planning.beats(project, actIndex, sceneIdx);
          _ctx.running = true; // same stage-finally reset as above
        }
      }

      for (int sceneIdx = 0; sceneIdx < scenes.length; sceneIdx++) {
        _ctx.setStatus('Act ${act.number}: Writing', 'Writing scene ${sceneIdx + 1}/${scenes.length}...');
        await _writeSceneProseCombined(project, actIndex, sceneIdx);
      }

      _ctx.setStatus('Act ${act.number} Complete', 'Ready for review');
      await _ctx.repository.saveProject(project);
    } catch (e) {
      _ctx.setStatus('Error', 'Act ${act.number} failed: $e');
      rethrow;
    } finally {
      _ctx.running = false;
      _ctx.notify();
    }
  }

  Future<void> regenerateScene(StoryProject project, int actIndex, int sceneIndex) async {
    _ctx.running = true;
    _ctx.setStatus('Rewriting', 'Regenerating scene ${sceneIndex + 1} prose...');
    try {
      await _writeSceneProseCombined(project, actIndex, sceneIndex);
      _ctx.setStatus('Complete', 'Scene rewrite finished!');
    } catch (e) {
      _ctx.setStatus('Error', 'Scene rewrite failed: $e');
      rethrow;
    } finally {
      _ctx.running = false;
      _ctx.notify();
    }
  }

  Future<void> _writeSceneProseCombined(StoryProject project, int actIndex, int sceneIndex) async {
    final sId = '$actIndex-$sceneIndex';
    final scenes = project.scenes[actIndex] ?? [];
    if (sceneIndex >= scenes.length) return;
    final scene = scenes[sceneIndex];
    final beats = project.beats[sId] ?? [];
    if (beats.isEmpty) return;

    final allWritten = beats.asMap().entries.every((e) {
      final bId = '$sId-${e.key}';
      return project.prose[bId]?.final_ != null;
    });
    if (allWritten) return;

    final act = project.acts[actIndex];
    final tier = project.promptTier;

    final castInfo = scene.castNames.isNotEmpty ? 'Characters present: ${scene.castNames.join(", ")}' : '';

    String previousSceneText = '';
    if (sceneIndex > 0) {
      final prevSId = '$actIndex-${sceneIndex - 1}';
      final prevBeats = project.beats[prevSId] ?? [];
      for (int b = prevBeats.length - 1; b >= 0; b--) {
        final prevProse = project.prose['$prevSId-$b']?.final_;
        if (prevProse != null && prevProse.isNotEmpty) {
          previousSceneText = prevProse.length > 600 ? prevProse.substring(prevProse.length - 600) : prevProse;
          break;
        }
      }
    } else if (actIndex > 0) {
      final prevActScenes = project.scenes[actIndex - 1] ?? [];
      if (prevActScenes.isNotEmpty) {
        final lastSceneIdx = prevActScenes.length - 1;
        final prevSId = '${actIndex - 1}-$lastSceneIdx';
        final prevBeats = project.beats[prevSId] ?? [];
        for (int b = prevBeats.length - 1; b >= 0; b--) {
          final prevProse = project.prose['$prevSId-$b']?.final_;
          if (prevProse != null && prevProse.isNotEmpty) {
            previousSceneText = prevProse.length > 600 ? prevProse.substring(prevProse.length - 600) : prevProse;
            break;
          }
        }
      }
    }

    final isFirstScene = actIndex == 0 && sceneIndex == 0;
    final pov = project.pov;
    final world = _ctx.worldFor(project);
    final settingNow = StoryWorldContext.settingNow(world, scene);
    final whereBlock = settingNow.isEmpty ? '' : 'Where: $settingNow';
    project.autoBannedPhrases = StoryQuality.overusedPhrases(
      StoryQuality.recentProse(project, actIndex, sceneIndex),
      exclude: [...project.cast.map((c) => c.name), ...project.bannedPhrases],
    );
    final bannedBlock = StudioProsePrompts.bannedBlock(project);
    final pace = project.narrativePace;
    final dialogue = project.dialogueDensity;
    final styleGuide = project.writingStyle.isNotEmpty ? 'Writing Style: ${project.writingStyle}.' : '';
    final maturity = project.maturityRating;

    String runningContext = previousSceneText; // Carries forward from scene to scene

    for (int beatIdx = 0; beatIdx < beats.length; beatIdx++) {
      final bId = '$sId-$beatIdx';

      if (project.prose[bId]?.final_ != null) {
        runningContext = project.prose[bId]!.final_!;
        if (runningContext.length > 600) {
          runningContext = runningContext.substring(runningContext.length - 600);
        }
        continue;
      }

      final beat = beats[beatIdx];
      final isFirstBeat = beatIdx == 0;
      final isOpeningBeat = isFirstScene && isFirstBeat;

      _ctx.setStatus('Writing', 'Scene ${sceneIndex + 1}, Beat ${beatIdx + 1}/${beats.length}: ${beat.type}...');

      String forwardHint = '';
      final isLastBeat = beatIdx == beats.length - 1;
      if (isLastBeat) {
        StoryScene? nextScene;
        if (sceneIndex + 1 < scenes.length) {
          nextScene = scenes[sceneIndex + 1];
        } else if (actIndex + 1 < project.acts.length) {
          final nextActScenes = project.scenes[actIndex + 1] ?? [];
          if (nextActScenes.isNotEmpty) nextScene = nextActScenes[0];
        }
        if (nextScene != null) {
          forwardHint =
              '\nTRANSITION HINT — The NEXT scene is: "${nextScene.title}" at ${nextScene.location}.\n${nextScene.description}\nEnd this beat in a way that naturally leads into the next scene. Do NOT start the next scene — just set up the transition.';
        }
      }

      final lore = (await _ctx.loreIndex.search(
        '${scene.title}. ${scene.location}. ${beat.description}',
        StoryLoreIndex.knownAt(project, actIndex, sceneIndex),
        limit: 4,
        preferTags: StoryWorldContext.preferTags(world, scene),
      )).map((h) => '- ${h.entry.topic}: ${h.entry.detail}').join('\n');

      final prompt =
          '''You are a skilled novelist writing one section of a larger scene.

Story: ${project.concept}
Act ${act.number}: ${act.title} -- ${act.description}
Scene ${scene.number}: ${scene.title}
Location: ${scene.location}
$whereBlock
$castInfo
Scene description: ${scene.description}
${lore.isEmpty ? '' : 'Lore that applies here:\n$lore'}
${StoryContext.previousActs(project, actIndex)}

YOUR CURRENT TASK: Write the prose for Beat ${beatIdx + 1} of ${beats.length} in this scene.
Beat type: ${beat.type}
Beat description: ${beat.description}
${isOpeningBeat ? '''

IMPORTANT -- THIS IS THE OPENING OF THE NOVEL:
- Introduce the protagonist naturally through action and description.
- Ground the reader in the world: where are we? what era? what is the atmosphere?
- Do NOT assume the reader knows anything about the characters or setting.
- Open with a hook that draws the reader in immediately.''' : ''}

CONTENT MATURITY: $maturity
${maturity == 'Explicit'
              ? 'This is an UNRESTRICTED adult story. Write graphic violence, sexual content, dark themes, and profanity naturally as the story demands. Do NOT censor, fade to black, or skip over explicit scenes. Write them in full vivid detail.'
              : maturity == 'Mature'
              ? 'This is a mature adult story. Include realistic violence, strong language, and suggestive/sexual themes where appropriate. You may be moderately graphic but avoid excessive gratuitous detail.'
              : 'This is a clean story suitable for all audiences. No graphic violence, sexual content, or strong language.'}

WRITING RULES:
1. Use $pov point of view consistently. ${pov == 'First Person' ? 'The narrator IS the protagonist. Use "I", "my", "me".' : 'NEVER use first person ("I", "my").'}
2. Use SHORT PARAGRAPHS -- 2-4 sentences maximum per paragraph. Separate paragraphs with blank lines.
3. Dialogue density: $dialogue. ${dialogue == 'Dialogue-Heavy'
              ? 'Characters should talk frequently. Dialogue drives the scene.'
              : dialogue == 'Sparse'
              ? 'Minimal dialogue. Focus on internal narrative and action.'
              : 'Balance dialogue with prose.'}
4. Narrative pace: $pace. ${pace == 'Slow Burn'
              ? 'Linger on atmosphere and sensory details.'
              : pace == 'Fast-Paced'
              ? 'Tight sentences. Favor action. No lingering.'
              : 'Balance reflection with momentum.'}
5. Write 400-800 words of rich, detailed prose for this beat.
6. Vary sentence length. Mix short punchy sentences with longer descriptive ones.
$styleGuide
$bannedBlock
${runningContext.isNotEmpty ? '\nCONTINUITY — The story so far ends with:\n"""\n...$runningContext\n"""\nYour prose MUST continue seamlessly from this text. The reader should feel zero discontinuity.' : ''}
$forwardHint

Output ONLY the prose text for this single beat, nothing else. No labels, no headers.''';

      final response = await _llm.callLLM(
        prompt + StoryDialogue.prompt(project.cast),
        maxLength: tier == PromptTier.smallLocal ? 4096 : 8192,
        stage: StoryStageParams.prose,
        project: project,
        role: StoryRole.prose,
        label: 'Writing',
      );
      final cleanedResponse = StoryJson.stripThinkTags(response).trim();

      final prose = StoryDialogue.decode(cleanedResponse, project.cast);
      runningContext = prose.draft!;
      project.prose[bId] = prose..final_ = runningContext;
      if (runningContext.length > 600) {
        runningContext = runningContext.substring(runningContext.length - 600);
      }

      await _ctx.repository.saveProject(project);
    }
  }
}
