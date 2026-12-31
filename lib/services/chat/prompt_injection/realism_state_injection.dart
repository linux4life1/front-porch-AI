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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/ambition_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/plan_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/behavioral_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/emotion_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/needs_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/nsfw_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/inventory_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/preferences_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/promise_debt_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/relationship_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/time_injection.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/weather_injection.dart';

class RealismStateInjection {
  final RelationshipInjection relationshipInjection;
  final EmotionInjection emotionInjection;
  final TimeInjection timeInjection;
  final WeatherInjection weatherInjection;
  final AmbitionInjection ambitionInjection;
  final PlanInjection? planInjection;
  final PreferencesInjection preferencesInjection;
  final InventoryInjection inventoryInjection;
  final PromiseDebtInjection promiseDebtInjection;
  final BehavioralInjection behavioralInjection;
  final NsfwInjection nsfwInjection;
  final NeedsInjection needsInjection;

  final bool Function() getRealismEnabled;

  final bool Function()? getClockRunningOverride;

  bool getClockRunning() =>
      (getClockRunningOverride ?? getRealismEnabled).call();

  final bool Function()? getAmbitionsEnabled;

  final String? Function()? getAbsenceNote;

  final String? Function()? getStandingMood;

  final bool Function()? getPromisesEnabled;

  final bool Function()? getOffStageLive;
  final bool Function() getIsGroupNonObserverMode;
  final String Function() getCurrentSpeakerIdForRealism;
  final List<CharacterCard> Function() getGroupCharacters;
  final CharacterCard? Function() getActiveCharacter;
  final String Function(CharacterCard) getCharacterIdFromCard;

  RealismStateInjection({
    required this.relationshipInjection,
    required this.emotionInjection,
    required this.timeInjection,
    required this.weatherInjection,
    this.getAmbitionsEnabled,
    this.getPromisesEnabled,
    required this.ambitionInjection,
    this.planInjection,
    required this.preferencesInjection,
    required this.inventoryInjection,
    required this.promiseDebtInjection,
    required this.behavioralInjection,
    required this.nsfwInjection,
    required this.needsInjection,
    required this.getRealismEnabled,
    this.getClockRunningOverride,
    this.getAbsenceNote,
    this.getStandingMood,
    this.getOffStageLive,
    required this.getIsGroupNonObserverMode,
    required this.getCurrentSpeakerIdForRealism,
    required this.getGroupCharacters,
    required this.getActiveCharacter,
    required this.getCharacterIdFromCard,
  });

  String _speakerName() {
    if (getIsGroupNonObserverMode()) {
      final id = getCurrentSpeakerIdForRealism();
      final card = getGroupCharacters()
          .where((c) => getCharacterIdFromCard(c) == id)
          .firstOrNull;
      return card?.name ?? 'the character';
    }
    return getActiveCharacter()?.name ?? 'the character';
  }

  bool get _sceneFactsEnabled => getClockRunning();

  bool get _characterStateEnabled => getRealismEnabled();

  bool get _liveStateEnabled =>
      _characterStateEnabled || (getOffStageLive?.call() ?? false);

  static const _useWhatTheyHaveLine =
      'If something they are already carrying or wearing would ease any of '
      'that, they would reach for it before looking elsewhere.';

  // Add the cue after history has been fitted. A missing state section,
  // suppressed speaker or unresolved mood placeholder stays untouched.
  String withInnerLife(String block) {
    if (!_liveStateEnabled || block.isEmpty) return block;
    final original = emotionInjection.buildEmotionInjection();
    final combined = emotionInjection.buildEmotionInjection(includeInner: true);
    if (combined == original) return block;
    if (original.isEmpty) return block.replaceFirst('\n', '\n$combined\n');
    return block.replaceFirst(original, combined);
  }

  String buildRealismStateInjection() {
    final needsLine = _liveStateEnabled
        ? needsInjection.buildNeedsInjection()
        : '';
    final inventoryLine = inventoryInjection.buildInventoryInjection();

    final fragments = <String>[
      if (_sceneFactsEnabled) timeInjection.buildTimeInjection(),
      getAbsenceNote?.call() ?? '',
      if (_sceneFactsEnabled) weatherInjection.buildWeatherInjection(),
      if (_characterStateEnabled) behavioralInjection.buildPositionInjection(),

      if (_characterStateEnabled)
        relationshipInjection.buildRelationshipInjection(),
      if (_characterStateEnabled)
        relationshipInjection.buildTrustBehaviorInjection(),
      if (_liveStateEnabled)
        relationshipInjection.buildInterCharacterFeelingsInjection(),

      if (getPromisesEnabled?.call() ?? true)
        promiseDebtInjection.buildPromiseDebtInjection(),

      if (getAmbitionsEnabled?.call() ?? true)
        ambitionInjection.buildAmbitionInjection(),
      planInjection?.buildPlanInjection() ?? '',
      preferencesInjection.buildPreferencesInjection(),

      getStandingMood?.call() ?? '',
      if (_liveStateEnabled) emotionInjection.buildEmotionInjection(),
      if (_characterStateEnabled) behavioralInjection.buildFixationInjection(),
      inventoryLine,
      needsLine,
      if (_liveStateEnabled) nsfwInjection.buildNsfwCooldownInjection(),
      if (needsLine.trim().isNotEmpty && inventoryLine.trim().isNotEmpty)
        _useWhatTheyHaveLine,
    ].where((f) => f.trim().isNotEmpty).map((f) => f.trim()).toList();

    if (fragments.isEmpty) return '';

    final name = _speakerName();
    return '[How $name is right now:\n'
        '${fragments.join('\n')}\n'
        'Express all of this only through $name\'s behavior, body language, '
        'and voice — never quote meters, scores, percentages, turn counts, '
        'or system terms.]\n';
  }
}
