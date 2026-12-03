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

import 'package:front_porch_ai/services/chat/pass_support.dart';
import 'package:front_porch_ai/services/chat/story_clock.dart';
import 'package:front_porch_ai/services/chat/time_service/time_service.dart';
import 'package:front_porch_ai/services/chat/time_skip/skip_verdict.dart';

export 'package:front_porch_ai/services/chat/time_service/time_service.dart';

class TimeService {
  final VoidCallback onNotify;
  final Future<void> Function() onSaveChat;

  final void Function(String key, dynamic value) onSetPendingRealismMetadata;
  final void Function(String timeOfDay, int dayCount, String storyClockIso) onPatchLastMessageRealismState;

  final FutureOr<void> Function()? onStoryDayChanged;

  final bool Function()? getPorchLifePassageOfTime;

  final bool Function()? getPlannerEnabled;

  final FutureOr<void> Function(String line)? onTodayEval;

  final List<({String id, String label})>? Function()? getScenePlaceOffer;
  final void Function(String id)? onScenePlace;
  final void Function(String name, String descriptor)? onNewPlace;

  final TimeClockState _state = TimeClockState();
  late final TimeClockApplier _applier = TimeClockApplier(
    state: _state,
    isPassageOfTimeEnabled: () => passageOfTimeEnabled,
    onNotify: onNotify,
    onSetPendingRealismMetadata: onSetPendingRealismMetadata,
    onPatchLastMessageRealismState: onPatchLastMessageRealismState,
    onDayChanged: _ifDayChanged,
  );
  late final SceneTimeEvaluator _evaluator = SceneTimeEvaluator(
    state: _state,
    applier: _applier,
    isPassageOfTimeEnabled: () => passageOfTimeEnabled,
    getClockGateSource: () => clockGateSource,
    getPorchLifePassageOfTime: getPorchLifePassageOfTime,
    getPlannerEnabled: getPlannerEnabled,
    onTodayEval: onTodayEval,
    fireToolEval: fireToolEval,
    probe: probe,
    getBackendIdentity: getBackendIdentity,
    getScenePlaceOffer: getScenePlaceOffer,
    onScenePlace: onScenePlace,
    onNewPlace: onNewPlace,
  );

  int get bodyWearMinutes => _state.bodyWearMinutes;

  int takeBodyWearMinutes() => _state.takeBodyWearMinutes();

  bool get bodyBeatOffScreen => _state.bodyBeatOffScreen;

  bool get bodyBeatLongSkip => _state.bodyBeatLongSkip;

  bool get bodyBeatSlept => _state.bodyBeatSlept;

  bool get bodyBeatLivedOwed => _state.bodyBeatLivedOwed;

  String? get bodyTimeLabel => _state.bodyTimeLabel;

  String? get needsSpanLabel => _state.needsSpanLabel;

  void clearBodyBeat() => _state.clearBodyBeat();

  String? todayLine;

  void clearTodayLine() {
    todayLine = null;
  }

  Future<void> _ifDayChanged(int dayBefore, {bool manual = false}) async {
    if (dayCount == dayBefore) return;
    clearTodayLine();
    await onStoryDayChanged?.call();
    final days = dayCount - dayBefore;
    if (days > 0) await onStoryDaysCrossed?.call(days, manual: manual);
  }

  final FutureOr<void> Function(int days, {bool manual})? onStoryDaysCrossed;

  final Object? fireToolEval;
  final ToolTransportProbe? probe;
  final String Function()? getBackendIdentity;

  TimeService({
    required this.onNotify,
    required this.onSaveChat,
    required this.onSetPendingRealismMetadata,
    required this.onPatchLastMessageRealismState,
    this.onStoryDayChanged,
    this.onStoryDaysCrossed,
    this.fireToolEval,
    this.probe,
    this.getBackendIdentity,
    this.getPorchLifePassageOfTime,
    this.getPlannerEnabled,
    this.onTodayEval,
    this.getScenePlaceOffer,
    this.onScenePlace,
    this.onNewPlace,
  });

  Future<void> evaluateTimeProgressAndPostureIfNeeded({
    required String charName,
    required String recent,
    required String shortTermTierName,
    required void Function(String)? onChunk,
    required Future<String?> Function(String prompt, {void Function(String)? onChunk}) fireLLMEval,
    required String Function(String) stripThinkBlocks,
    required bool? Function(String, String) extractJsonBool,
    required void Function(String) setSpatialStance,
    required String Function() getCurrentSpatialStance,
    required String Function() getCharacterEmotion,
    required String Function() getEmotionIntensity,
    bool oneShotMode = false,
    String? oneShotText,
    bool timeOnly = false,
    bool postureOnly = false,
    bool skipClockAdvance = false,
    bool skipTodayEval = false,
    bool sceneMovesAllowed = true,
  }) => _evaluator.evaluateTimeProgressAndPostureIfNeeded(
    charName: charName,
    recent: recent,
    shortTermTierName: shortTermTierName,
    onChunk: onChunk,
    fireLLMEval: fireLLMEval,
    stripThinkBlocks: stripThinkBlocks,
    extractJsonBool: extractJsonBool,
    setSpatialStance: setSpatialStance,
    getCurrentSpatialStance: getCurrentSpatialStance,
    getCharacterEmotion: getCharacterEmotion,
    getEmotionIntensity: getEmotionIntensity,
    oneShotMode: oneShotMode,
    oneShotText: oneShotText,
    timeOnly: timeOnly,
    postureOnly: postureOnly,
    skipClockAdvance: skipClockAdvance,
    skipTodayEval: skipTodayEval,
    sceneMovesAllowed: sceneMovesAllowed,
  );

  Future<void> setClockDirect(DateTime newClock) => _applier.setClockDirect(newClock);

  void captureLiveClock({String? sessionId}) => _state.captureLiveClock(sessionId: sessionId);

  void restoreCapturedClock({String? sessionId}) => _state.restoreCapturedClock(sessionId: sessionId);

  void clearCapturedClock() => _state.clearCapturedClock();

  void rewindToBeforeIso(String? beforeIso) => _state.rewindToBeforeIso(beforeIso);

  void holdNamedReconcileExact() => _state.namedReconcileExact = true;

  void applySlotClock({DateTime? resolved, String? after}) {
    final clock = resolved ?? StoryClock.parse(after);
    if (clock == null) return;
    _state.clock = DateTime.utc(clock.year, clock.month, clock.day, clock.hour, clock.minute);
  }

  void seedFromV2OrExt({
    required int dayCount,
    required String timeOfDay,
    String? storyStartDate,
    String? storyStartTime,
    bool? passageOfTimeEnabled,
  }) {
    _state.seedFromV2OrExt(
      dayCount: dayCount,
      timeOfDay: timeOfDay,
      storyStartDate: storyStartDate,
      storyStartTime: storyStartTime,
      passageOfTimeEnabled: passageOfTimeEnabled,
    );
    todayLine = null;
  }

  void loadTimeScalars({
    required String timeOfDay,
    required int dayCount,
    required int startDayOfWeek,
    String? storyClock,
    String? storyStartDate,
  }) {
    clearTodayLine();
    _state.loadTimeScalars(
      timeOfDay: timeOfDay,
      dayCount: dayCount,
      startDayOfWeek: startDayOfWeek,
      storyClock: storyClock,
      storyStartDate: storyStartDate,
    );
  }

  Future<void> nudgeTimePeriod(int delta) => _applier.nudgeTimePeriod(delta);

  Future<void> applyFailureDrift({int? minutes}) => _applier.applyFailureDrift(minutes: minutes);

  void reclaimSkipOwnership() => _applier.reclaimSkipOwnership();

  bool get skipOwnsTurn => _state.oocSkipMovedClockThisTurn;

  void releaseSkipOwnership() => _state.oocSkipMovedClockThisTurn = false;

  int takeReplySkipMinutes() => _applier.takeReplySkipMinutes();

  Future<void> applyReconciledClock(DateTime newClock) => _applier.applyReconciledClock(newClock);

  void setStartDate(DateTime newStart) => _applier.setStartDate(newStart);

  void advanceTimePeriods(int count) => _applier.advanceTimePeriods(count);

  Future<int> applyUserSkip(SkipVerdict verdict) => _applier.applyUserSkip(verdict);

  void renoteSkip(int minutes, {String? to, bool slept = false}) =>
      _applier.renoteSkip(minutes, destination: to, slept: slept);

  DateTime get clock => _state.clock;
  DateTime get startDate => _state.startDate;
  String get timeOfDay => _state.timeOfDay;

  int get clockMinutes => _state.clock.hour * 60 + _state.clock.minute;
  int get dayCount => _state.dayCount;

  int get morningAnchoredDayCount => StoryClock.morningDayCountFor(_state.clock, _state.startDate);
  bool get passageOfTimeEnabled => getPorchLifePassageOfTime?.call() ?? _state.passageOfTimeEnabled;
  String get clockGateSource {
    final porch = getPorchLifePassageOfTime?.call() ?? _state.passageOfTimeEnabled;
    if (_state.clockGateLeftover != null) {
      return 'porch_life leftover=${_state.clockGateLeftover} ignored '
          'porchLife=$porch';
    }
    return '${_state.clockGateSource} porchLife=$porch';
  }

  void markClockGateSource(String source) => _state.clockGateSource = source;

  void markClockGateLeftover(bool leftover) => _state.clockGateLeftover = leftover;
  String get narrativeWeekday => _state.narrativeWeekday;

  int get startDayOfWeekAnchor => _state.startDate.weekday;

  String get storyClockIso => _state.storyClockIso;
  String get storyStartDateIso => StoryClock.serializeDate(_state.startDate);

  bool get canonicalClockWasSynthesised => _state.canonicalClockWasSynthesised;

  String get displayClock => _state.displayClock;
  String get displayShortDate => _state.displayShortDate;
  String get displayDate => StoryClock.formatDate(
    _state.clock,
    realYear: StoryClock.yearAnchorFor(_state.clock, _state.startDate, realYear: StoryClock.todayAnchor().year),
  );

  void setPassageOfTimeEnabled(bool enabled) {
    _state.passageOfTimeEnabled = enabled;
    if (getPorchLifePassageOfTime == null) {
      _state.clockGateSource = 'porch_life';
    }
  }

  void resetForFreshChat() {
    _state.resetForFreshChat();
    todayLine = null;
  }
}
