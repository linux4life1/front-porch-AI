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

import 'package:front_porch_ai/services/chat/refractory.dart';

abstract final class GroupRealismKeys {
  static const affection = 'affection';
  static const longTermScore = 'longTermScore';
  static const trust = 'trust';
  static const fixation = 'fixation';
  static const fixationLifespan = 'fixationLifespan';
  static const spatialStance = 'spatialStance';
  static const withUser = 'withUser';

  static const awayHeld = 'awayHeld';
  static const relationshipTier = 'relationshipTier';
  static const longTermTier = 'longTermTier';
  static const turnsSinceLongTermCheck = 'turnsSinceLongTermCheck';
  static const shortTermDeltasSummary = 'shortTermDeltasSummary';
  static const turnsSinceDecayCheck = 'turnsSinceDecayCheck';
  static const trustRepairPending = 'trustRepairPending';

  // v76 trust split: the eight slot keys mirroring the sessions columns.
  static const longTermTrust = 'longTermTrust';
  static const turnsSinceTrustCheck = 'turnsSinceTrustCheck';
  static const turnsSinceTrustDecayCheck = 'turnsSinceTrustDecayCheck';
  static const turnsSinceTrustChange = 'turnsSinceTrustChange';
  static const trustCapLevel = 'trustCapLevel';
  static const trustBreachLevel = 'trustBreachLevel';
  static const turnsSinceTrustBreach = 'turnsSinceTrustBreach';
  static const trustCapHostility = 'trustCapHostility';

  static const trustRegisters = {
    longTermTrust,
    turnsSinceTrustCheck,
    turnsSinceTrustDecayCheck,
    turnsSinceTrustChange,
    trustCapLevel,
    trustBreachLevel,
    turnsSinceTrustBreach,
    trustCapHostility,
  };

  static const freshTrust = {
    longTermTrust: 0,
    turnsSinceTrustCheck: 0,
    turnsSinceTrustDecayCheck: 0,
    turnsSinceTrustChange: 0,
    trustCapLevel: 0,
    trustBreachLevel: 0,
    turnsSinceTrustBreach: 999,
    trustCapHostility: 0,
  };

  static const arousal = 'arousal'; // historical: snapshots say arousalLevel

  static const heat = 'heat';
  static const nsfwCooldownEnabled = 'nsfwCooldownEnabled';
  static const refractoryMinutesRemaining = RefractoryKeys.minutes;
  static const refractoryMinutesTotal = RefractoryKeys.total;
  static const refractoryOpened = RefractoryKeys.opened;

  static const refractorySoft = RefractoryKeys.soft;
  static const refractoryPeaks = RefractoryKeys.peaks;

  static const refractoryTail = RefractoryKeys.tail;

  static const legacyCooldownTurnsRemaining = RefractoryKeys.legacyTurns;
  static const legacyCooldownTurnsTotal = RefractoryKeys.legacyTotal;
  static const emotion = 'emotion';
  static const emotionIntensity = 'emotionIntensity';

  static const emotionCause = 'emotionCause';
  static const innerLife = 'innerLife';
  static const emotionHeldTurns = 'emotionHeldTurns';
  static const needs = 'needs';

  static const needsWearCarry = 'needsWearCarry';
  static const povMemory = 'povMemory';
  static const awayCare = 'povAwayCare';

  static const pockets = 'pockets';

  static const pocketsSwitch = 'pockets_switch';

  static const realismSwitch = 'realism_switch';
  static const needsSwitch = 'needs_switch';
  static const innerLifeSwitch = 'inner_life_switch';
  static const afterglowSwitch = 'afterglow_switch';
  static const objectivesSwitch = 'objectives_switch';

  static const bbSwitch = 'bb_switch';

  static const chaosSwitch = 'chaos_switch';
  static const chaosNsfwSwitch = 'chaos_nsfw';
  static const chaosPressure = 'chaos_pressure';
  static const chaosCooldown = 'chaos_cooldown';
  static const chaosPendingEvent = 'chaos_pending_event';
  static const chaosEventDelivered = 'chaos_delivered';
  static const relationships = 'relationships';

  static const runtime = {
    affection,
    longTermScore,
    trust,
    fixation,
    fixationLifespan,
    spatialStance,
    withUser,
    relationshipTier,
    longTermTier,
    turnsSinceLongTermCheck,
    shortTermDeltasSummary,
    turnsSinceDecayCheck,
    trustRepairPending,
    ...trustRegisters,
    arousal,
    heat,
    nsfwCooldownEnabled,
    refractoryMinutesRemaining,
    refractoryMinutesTotal,
    refractoryOpened,
    refractorySoft,
    refractoryPeaks,
    refractoryTail,
    legacyCooldownTurnsRemaining,
    legacyCooldownTurnsTotal,
    emotion,
    emotionIntensity,
    emotionCause,
    emotionHeldTurns,
    innerLife,
    needs,
    awayCare,
    povMemory,
    relationships,
  };
}
