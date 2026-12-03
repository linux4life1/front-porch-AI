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

import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/ui/theme/appearance_options.dart';
import 'scene_gate.dart';
import 'scene_sky.dart';
import 'scene_sound.dart';
import 'scene_tokens.dart';

SceneTokens? sceneTokensFor(ChatService chat) => _sceneOf(chat)(chat.appearance.isDark);

Map<String, Object>? sceneWireFor(ChatService chat) {
  final at = _sceneOf(chat);
  final dark = at(true);
  final light = at(false);
  if (dark == null || light == null) return null;
  return {
    ...SceneTokens.wireOf(dark: dark, light: light),
    'sound': sceneSoundWire(
      on: chat.appearance.sceneSound,
      volume: chat.appearance.sceneSoundVolume,
      base: dark.base?.kind == SceneSoundSourceKind.bundled ? dark.base!.file : null,
      overlay: dark.overlay?.kind == SceneSoundSourceKind.bundled ? dark.overlay!.file : null,
      baseUrl: dark.base?.kind == SceneSoundSourceKind.device ? '/api/user/audio/${dark.base!.file}' : null,
    ),
  };
}

SceneTokens? Function(bool dark) _sceneOf(ChatService chat) {
  final appearance = chat.appearance;
  final segment = appearance.ambientScene == AmbientScene.off ? null : chat.currentSegmentWeather;
  final daypart = chat.timeService.timeOfDay;
  final sessionSeed = chat.currentSessionId ?? '';
  final dayCount = chat.timeService.dayCount;
  final clock = chat.timeService.clock;
  final minute = sceneMinuteOf(clock);
  final moonPhase = moonPhaseFor(clock);
  final primaryId = chat.chatPrimaryWorldId;
  final settingWorld = primaryId == null || primaryId.isEmpty
      ? null
      : chat.realism.deps.services.worlds.worldById(primaryId);
  final ambience = sceneAmbienceFor(
    condition: segment?.condition.name ?? '',
    daypart: daypart,
    placePreset: settingWorld?.ambience,
    customFile: settingWorld?.customAmbience,
  );
  return (dark) {
    final scene = SceneGate.resolve(
      level: appearance.ambientScene,
      theme: appearance.theme,
      day: segment?.day,
      segment: segment,
      daypart: daypart,
      dark: dark,
      minute: minute,
      moonPhase: moonPhase,
      sessionSeed: sessionSeed,
      dayCount: dayCount,
      pauseWhileGenerating: appearance.pauseEffectsWhileGenerating,
    );
    if (scene == null) return null;
    return scene.withAmbience(ambience.base, ambience.overlay);
  };
}
