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
import 'package:front_porch_ai/services/chat/desire_eval.dart';
import 'package:front_porch_ai/services/chat/llm_eval_engine/eval_window.dart';
import 'package:front_porch_ai/services/chat/mood_effects.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';
import 'package:front_porch_ai/services/chat/mood_registers.dart';
import 'package:front_porch_ai/services/chat/realism_evals/heat_apply.dart';
import 'package:front_porch_ai/services/chat/realism_prompt_builder.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';

/// The Director Mode state judge: before a directed speaker replies, score
/// their mood from the recent scene and, when Afterglow is on for them, how
/// the scene moved their Lust (and Heat from judged contact). The user is off
/// stage; the scene window includes Director notes, narration and the cast's
/// own replies. Bond, trust and fixation stay held.
class AfterglowDesireJudge {
  AfterglowDesireJudge(
    this._scope, {
    required this.eval,
    required this.stripThinkBlocks,
    required this.extractJsonInt,
    required this.extractJsonString,
    required this.isCancelled,
    required this.getUserName,
    required this.getDossier,
    required this.getPreferences,
    required this.getMood,
    required this.captureState,
    required this.getMessages,
  });

  final RealismScope _scope;
  final DesireEval eval;
  final String Function(String) stripThinkBlocks;
  final int? Function(String, String) extractJsonInt;
  final String? Function(String, String) extractJsonString;
  final bool Function() isCancelled;
  final String Function() getUserName;
  final String Function(CharacterCard) getDossier;
  final String Function(CharacterCard) getPreferences;
  final MoodState Function(String) getMood;
  final Map<String, dynamic> Function() captureState;
  final List<ChatMessage> Function() getMessages;

  bool runsFor(CharacterCard speaker) {
    if (!_scope.observerMode() || _scope.session.activeGroup == null) {
      return false;
    }
    final id = _scope.characterIdFor(speaker);
    if (id.isEmpty) return false;
    return _scope.realismEnabledFor?.call(id) ?? _scope.realismEnabled();
  }

  bool _desireAllowedFor(String id) =>
      _scope.realismSettings().afterglowEnabled &&
      _scope.groups.afterglowOnFor(id);

  MoodState _applyMood(String text, String id) {
    final stored = getMood(id);
    final emotion = (extractJsonString(text, 'emotion') ?? '')
        .trim()
        .toLowerCase();
    final intensity = (extractJsonString(text, 'emotion_intensity') ?? '')
        .trim()
        .toLowerCase();
    MoodState next = stored;
    if (emotion.isNotEmpty) {
      next = applyMoodJudge(
        stored: stored,
        judged: MoodJudgeResult(
          label: emotion,
          intensity: intensity,
          cause: extractJsonString(text, 'emotion_cause'),
          change: parseMoodChange(extractJsonString(text, 'emotion_change')),
        ),
      );
    } else if (intensity.isNotEmpty) {
      next = stored.copyWith(intensity: intensity);
    }
    MoodRegisters(_scope).accept(stored, next, text, memberId: id, scene: '');
    if (next != stored) {
      _scope
        ..setEmotion(next.label)
        ..setIntensity(next.intensity)
        ..setCause(next.cause)
        ..setHeldTurns(next.held);
      _scope.groups.memberForWrite(id)
        ..emotion = next.label
        ..emotionIntensity = next.intensity
        ..emotionCause = next.cause
        ..emotionHeldTurns = next.held;
    }
    return next;
  }

  Future<void> evaluateForDirectedSpeaker(CharacterCard speaker) async {
    if (!runsFor(speaker)) return;
    final id = _scope.characterIdFor(speaker);
    final nsfw = _scope.nsfw();
    // The directed speaker's scalars are loaded by prepareDirectedSpeaker.
    if (nsfw.loadedMemberId != id) return;
    final scoreDesire = _desireAllowedFor(id);

    final recent = recentExchange(
      getMessages().where((m) => m.sender != 'System').toList(),
      take: 4,
    );
    final userName = getUserName().trim();
    final sessionId = _scope.session.currentSessionId;
    final raw = await eval.detect(
      charName: speaker.name,
      userName: userName.isEmpty ? 'the user' : userName,
      dossier: getDossier(speaker),
      preferences: getPreferences(speaker),
      recent: recent,
      arousalLevel: nsfw.arousalLevel,
      refractoryMinutesLeft: nsfw.refractoryMinutesRemaining,
      clockRunning: nsfw.clockRunning,
      refractorySoft: nsfw.refractory.soft,
      warmthTailMinutes: nsfw.refractoryTailMinutes,
      heatEnabled: nsfw.heatOn,
      scoreDesire: scoreDesire,
    );
    if (raw == null ||
        isCancelled() ||
        sessionId != _scope.session.currentSessionId) {
      return;
    }
    // A switch flipped or the Director left while the judge was out.
    if (!runsFor(speaker) || nsfw.loadedMemberId != id) return;

    final stripped = stripThinkBlocks(raw).trim();
    final text = stripped.isNotEmpty ? stripped : raw;
    _applyMood(text, id);
    final pending = Map<String, dynamic>.from(_scope.pending() ?? const {});
    var arousalDelta = 0;
    if (_desireAllowedFor(id)) {
      final deltaRaw = extractJsonInt(text, 'arousal_delta');
      if (deltaRaw != null) {
        arousalDelta = nsfw.applyEvalArousalDelta(
          deltaRaw.clamp(kMinArousalDelta, kMaxArousalDelta),
        );
        if (arousalDelta != 0) {
          pending['arousal_delta'] = arousalDelta;
          final reason = (extractJsonString(text, 'arousal_reason') ?? '')
              .trim();
          if (reason.isEmpty || reason.toLowerCase() == 'none') {
            pending.remove('arousal_reason');
          } else {
            pending['arousal_reason'] = reason;
          }
        }
      }
      applyJudgedHeat(nsfw, text, lustDelta: arousalDelta, pending: pending);
      // Post-generation reloads the speaker's scalars from the group store, so
      // the judged Lust/Heat must land there before the reply begins.
      nsfw.saveNsfwScalarsToGroup(id);
    }
    final mood = getMood(id);
    pending['emotion_label'] = mood.label;
    pending['realism_state'] = captureState();
    _scope.setPending(pending);

    debugPrint(
      '[Afterglow:Desire] ${speaker.name}: arousal $arousalDelta '
      '→ ${nsfw.arousalLevel}, heat ${nsfw.heatLevel}'
      '${nsfw.refractoryMinutesRemaining > 0 ? ' (refractory ${nsfw.refractoryMinutesRemaining} min)' : ''}'
      ', mood ${moodDisplayLine(mood)}',
    );
    _scope.notify();
  }
}
