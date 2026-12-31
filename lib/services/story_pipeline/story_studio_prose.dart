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

class StoryStudioProse {
  StoryStudioProse(this._ctx, this._llm, this._agent, this._memory);

  final StoryPipelineContext _ctx;
  final StoryLlmCaller _llm;
  final StoryAgent _agent;
  final StoryStudioMemory _memory;

  static const _minBeatWords = 60;

  static const _bannedTolerance = 2;

  Future<String> _loreFor(StoryProject project, int act, int index, int beat, StoryWorldBrief world) async {
    final scene = project.scenes[act]![index];
    final plan = project.beats[StoryProjectShape.sceneKey(act, index)]![beat];
    final hits = await _ctx.loreIndex.search(
      '${scene.title}. ${scene.location}. ${plan.description}',
      StoryLoreIndex.knownAt(project, act, index),
      limit: 4,
      preferTags: StoryWorldContext.preferTags(world, scene),
    );
    return hits.map((h) => '- ${h.entry.topic}: ${h.entry.detail}').join('\n');
  }

  Future<void> writeBeat(StoryProject project, int act, int index, int beat, {String directive = ''}) async {
    _ctx.running = true;
    final key = StoryProjectShape.sceneKey(act, index);
    try {
      final beats = project.beats[key];
      final scenes = project.scenes[act];
      if (beats == null || scenes == null || index < 0 || index >= scenes.length || beat < 0 || beat >= beats.length) {
        _ctx.setStatus('Writing', 'That beat is no longer part of this scene.');
        return;
      }
      final label = project.sceneLabel(act, index);
      final stage = 'Writing $label · beat ${beat + 1}';
      final previousProse = StoryAgent.proseBefore(project, act, index, beat);
      final world = _ctx.worldFor(project);
      final settingNow = StoryWorldContext.settingNow(world, scenes[index]);
      final lore = await _loreFor(project, act, index, beat, world);
      final small = project.promptTier == PromptTier.smallLocal;

      final script = project.storyFormat == StoryFormat.audioDrama;
      final slop = project.slopCheck ? SlopCheck.forBeat(project, act, index, beat) : null;
      final original = project.prose['$key-$beat'];
      String writePrompt(String? previous, String? feedback) =>
          StudioProsePrompts.write(
            project,
            act,
            index,
            beat,
            previousProse: previousProse,
            lore: lore,
            settingNow: settingNow,
            directive: directive,
            original: original?.final_ ?? original?.draft ?? '',
            guidance: StudioContext.join([slop?.guidance ?? '', if (previous != null) slop?.notes(StoryDialogue.visible(previous)) ?? '']),
            previous: previous,
            feedback: feedback,
          ) +
          StoryDialogue.prompt(project.cast, script: script);

      final raw = await _agent.run(
        project,
        stage: stage,
        status: 'Writing beat ${beat + 1} of ${beats.length}…',
        role: StoryRole.prose,
        params: StoryStageParams.prose,
        maxLength: small ? 2048 : 3072,
        attempts: 2,
        validate: (output) => countWords(StoryDialogue.visible(StudioParseProse.prose(output))) < _minBeatWords
            ? 'The passage is far too short. Write the full beat, about '
                  '${StoryPacing.wordsPerBeat} words, inside <prose_text>.'
            : null,
        prompt: writePrompt,
      );
      var directed = StoryDialogue.decode(StudioParseProse.prose(raw), project.cast, script: script);
      final draft = directed.draft!;
      var text = draft;
      ContinuityFix? fix;

      if (project.reviewEnabled) {
        _ctx.setStatus(stage, 'Checking continuity…');
        final check = await _llm.invoke(
          StudioProsePrompts.continuityReview(project, act, index, beat, previousProse: previousProse, prose: text, settingNow: settingNow),
          maxLength: 1536,
          project: project,
          role: StoryRole.review,
          label: 'Continuity $label · beat ${beat + 1}',
          tool: StoryTools.continuity,
        );
        final verdict = StoryReview.parse(check.text);
        check.entry
          ..verdict = verdict.pass ? 'PASS' : 'FAIL'
          ..note = verdict.feedback;
        await _llm.log(project, check.entry);
        if (!verdict.pass && verdict.reasons.isNotEmpty) {
          final patched = await _fix(project, stage: stage, prose: text, previousProse: previousProse, verdict: verdict);
          if (patched != null) {
            fix = patched.fix;
            text = patched.text;
          } else {
            _ctx.setStatus(stage, 'Rewriting the beat with the fixes…');
            final again = StudioParseProse.prose(
              await _llm.callLLM(
                writePrompt(draft, verdict.feedback),
                maxLength: small ? 2048 : 3072,
                stage: StoryStageParams.prose,
                project: project,
                role: StoryRole.prose,
                label: '$stage (rewrite)',
              ),
            );
            final rewrite = StoryDialogue.decode(again, project.cast, script: script);
            if (countWords(rewrite.draft!) >= _minBeatWords) {
              directed = rewrite;
              text = rewrite.draft!;
            }
          }
        }
        text = await _scrubBanned(project, stage, text, slop);
      }

      project.prose['$key-$beat'] = directed
        ..final_ = text
        ..draft = draft
        ..fix = fix;
      await _ctx.repository.saveProject(project);
      _ctx.setStatus(stage, 'Beat ${beat + 1} complete!');
    } catch (e) {
      _ctx.setStatus('Writing', 'Error: $e');
      rethrow;
    } finally {
      _ctx.running = false;
      _ctx.notify();
    }
  }

  Future<({String text, ContinuityFix fix})?> _fix(
    StoryProject project, {
    required String stage,
    required String prose,
    required String previousProse,
    required ReviewVerdict verdict,
  }) async {
    _ctx.setStatus(stage, 'Patching a continuity slip…');
    final call = await _llm.invoke(
      StudioProsePrompts.fix(prose: prose, problems: verdict.feedback, previousProse: previousProse),
      maxLength: 1536,
      stage: StoryStageParams.editing,
      project: project,
      tool: StoryTools.edits,
      role: StoryRole.prose,
      label: '$stage (continuity fix)',
    );
    final report = StoryEdits.apply(prose, StoryEdits.parse(call.text));
    final ok = report.changed && StoryEdits.changeRatio(prose, report.text) <= StoryEdits.maxChangeRatio;
    call.entry
      ..verdict = ok ? 'PASS' : 'FAIL'
      ..note = ok ? '${report.applied.length} edit(s) applied.' : 'No usable edit (${report.failed.length} could not be placed).';
    await _llm.log(project, call.entry);
    if (!ok) return null;
    return (
      text: report.text,
      fix: ContinuityFix(reason: (verdict.problems.isNotEmpty ? verdict.problems : verdict.reasons).join(' '), before: prose, edits: report.applied),
    );
  }

  Future<String> _scrubBanned(StoryProject project, String stage, String text, SlopCheck? slop) async {
    final banned = [...project.bannedPhrases, ...project.autoBannedPhrases];
    final found = StoryQuality.analyze(text, bannedPhrases: banned);
    if (found.bannedCount <= _bannedTolerance) return text;
    _ctx.setStatus(stage, 'Freshening worn-out phrases…');
    final call = await _llm.invoke(
      StudioProsePrompts.bannedFix(prose: text, phrases: found.bannedMatches, suggestions: slop?.notes(text) ?? ''),
      maxLength: 1536,
      stage: StoryStageParams.editing,
      project: project,
      tool: StoryTools.edits,
      role: StoryRole.review,
      label: '$stage (phrase cleanup)',
    );
    final report = StoryEdits.apply(text, StoryEdits.parse(call.text));
    final ok = report.changed && StoryEdits.changeRatio(text, report.text) <= StoryEdits.maxChangeRatio;
    call.entry
      ..verdict = ok ? 'PASS' : 'FAIL'
      ..note = '${report.applied.length} edit(s) applied.';
    await _llm.log(project, call.entry);
    return ok ? report.text : text;
  }

  Future<void> writeScene(StoryProject project, int act, int index) async {
    final key = StoryProjectShape.sceneKey(act, index);
    final count = project.beats[key]?.length ?? 0;
    if (count == 0) return;
    final scene = project.scenes[act]![index];

    project.autoBannedPhrases = StoryQuality.overusedPhrases(
      StoryQuality.recentProse(project, act, index),
      exclude: [...project.cast.map((c) => c.name), ...project.bannedPhrases],
    );

    var wrote = false;
    for (var beat = 0; beat < count; beat++) {
      if (project.beatText(act, index, beat) != null) continue;
      await writeBeat(project, act, index, beat);
      wrote = true;
    }
    if (project.beatsWritten(act, index) == count && (wrote || scene.summary.isEmpty)) {
      await _memory.archive(project, act, index);
    }
  }

  Future<void> undoContinuityFix(StoryProject project, int act, int index, int beat) async {
    final prose = project.prose[StoryProjectShape.beatKey(act, index, beat)];
    final fix = prose?.fix;
    if (prose == null || fix == null) return;
    prose.final_ = fix.before;
    prose.fix = null;
    await _ctx.repository.saveProject(project);
    _ctx.notify();
  }
}
