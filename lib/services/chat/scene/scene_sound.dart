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

library;

enum SceneLoop {
  rain('rain'),
  stormRain('storm_rain'),
  wind('wind'),
  birds('birds'),
  crickets('crickets'),
  fog('fog');

  const SceneLoop(this.file);

  final String file;
}

enum ScenePlaceLoop {
  forest('forest', 'Forest clearing'),
  shore('shore', 'Seaside shore'),
  cave('cave', 'Cave / cavern'),
  village('village', 'Village street');

  const ScenePlaceLoop(this.file, this.label);

  final String file;

  final String label;
}

const Map<String, String> kScenePlaceLoopFeel = {
  'forest': 'Wind in the pines, distant birdsong, a cool creek.',
  'shore': 'Waves on the shore and gull calls over them.',
  'cave': 'Low echoes and slow drips off the stone.',
  'village': 'Footsteps, voices and the rhythm of everyday work.',
};

const String kSceneSoundExt = 'mp3';

String sceneSoundAsset(String file) => 'audio/scene/$file.$kSceneSoundExt';

enum SceneSoundSourceKind { bundled, device, url }

class SceneSoundSource {
  const SceneSoundSource.bundled(this.file) : kind = SceneSoundSourceKind.bundled;

  const SceneSoundSource.device(this.file) : kind = SceneSoundSourceKind.device;

  const SceneSoundSource.url(this.file) : kind = SceneSoundSourceKind.url;

  final SceneSoundSourceKind kind;
  final String file;

  SceneLoop? get bundledLoop {
    if (kind != SceneSoundSourceKind.bundled) return null;
    for (final l in SceneLoop.values) {
      if (l.file == file) return l;
    }
    return null;
  }

  @override
  bool operator ==(Object other) => other is SceneSoundSource && other.kind == kind && other.file == file;

  @override
  int get hashCode => Object.hash(kind, file);
}

String? sceneSoundSourcePath(SceneSoundSource source) => switch (source.kind) {
  SceneSoundSourceKind.bundled => sceneSoundAsset(source.file),
  SceneSoundSourceKind.device || SceneSoundSourceKind.url => source.file,
};

ScenePlaceLoop? scenePlaceLoopFor(String? presetId) {
  if (presetId == null || presetId.isEmpty) return null;
  for (final p in ScenePlaceLoop.values) {
    if (p.file == presetId) return p;
  }
  return null;
}

Map<String, Object> sceneSoundWire({
  required bool on,
  required double volume,
  String? base,
  String? overlay,
  String? baseUrl,
}) => {
  'on': on,
  'volume': volume.isNaN ? 0.0 : volume.clamp(0.0, 1.0),
  if (base != null && base.isNotEmpty) 'base': base,
  if (overlay != null && overlay.isNotEmpty) 'overlay': overlay,
  if (baseUrl != null && baseUrl.isNotEmpty) 'baseUrl': baseUrl,
};

const List<String> kSceneThunder = ['thunder_1', 'thunder_2', 'thunder_3'];

const Set<String> kSceneDayparts = {'dawn', 'morning', 'late_morning', 'afternoon'};
const Set<String> kSceneNightparts = {'evening', 'night'};

SceneLoop? sceneLoopFor({required String condition, required String daypart}) => switch (condition) {
  'rain' => SceneLoop.rain,
  'storm' => SceneLoop.stormRain,
  'snow' => SceneLoop.wind,
  'fog' => SceneLoop.fog,
  'clear' when kSceneDayparts.contains(daypart) => SceneLoop.birds,
  'clear' when kSceneNightparts.contains(daypart) => SceneLoop.crickets,
  _ => null,
};

({SceneSoundSource? base, SceneSoundSource? overlay}) sceneAmbienceFor({
  required String condition,
  required String daypart,
  String? placePreset,
  String? customFile,
}) {
  final weather = sceneLoopFor(condition: condition, daypart: daypart);
  final place = customFile == null || customFile.isEmpty ? scenePlaceLoopFor(placePreset) : null;
  final SceneSoundSource? base;
  final SceneSoundSource? overlay;
  if (place != null) {
    base = SceneSoundSource.bundled(place.file);
    overlay = weather == null || weather == SceneLoop.birds || weather == SceneLoop.crickets
        ? null
        : SceneSoundSource.bundled(weather.file);
  } else if (customFile != null && customFile.isNotEmpty) {
    base = SceneSoundSource.device(customFile);
    overlay = weather == null || weather == SceneLoop.birds || weather == SceneLoop.crickets
        ? null
        : SceneSoundSource.bundled(weather.file);
  } else {
    base = weather == null ? null : SceneSoundSource.bundled(weather.file);
    overlay = null;
  }
  return (base: base, overlay: overlay);
}

const double kThunderDelayMin = 0.4;
const double kThunderDelayMax = 1.8;

Duration thunderDelayFor(double rumbleDelay) {
  final s = rumbleDelay.isNaN ? kThunderDelayMin : rumbleDelay.clamp(kThunderDelayMin, kThunderDelayMax);
  return Duration(milliseconds: (s * 1000).round());
}

String thunderFor(double rumbleDelay) {
  const span = kThunderDelayMax - kThunderDelayMin;
  final t = rumbleDelay.isNaN ? 0.0 : ((rumbleDelay - kThunderDelayMin) / span).clamp(0.0, 1.0);
  final i = (t * kSceneThunder.length).floor();
  return kSceneThunder[i.clamp(0, kSceneThunder.length - 1)];
}

const double kSceneDuck = 0.3;

double sceneLoopGain({required double volume, required bool speaking, bool visible = true}) {
  if (!visible) return 0;
  final v = volume.isNaN ? 0.0 : volume.clamp(0.0, 1.0);
  return speaking ? v * kSceneDuck : v;
}

const Duration kSceneRampFull = Duration(milliseconds: 600);

const Duration kSceneRampStep = Duration(milliseconds: 40);

Duration sceneRampLength(double from, double to) {
  final d = (to - from).abs().clamp(0.0, 1.0);
  return Duration(microseconds: (kSceneRampFull.inMicroseconds * d).round());
}

double sceneRampAt({required double from, required double to, required Duration elapsed}) {
  final total = sceneRampLength(from, to);
  if (total == Duration.zero || elapsed >= total) return to.clamp(0.0, 1.0);
  final t = elapsed.isNegative ? 0.0 : elapsed.inMicroseconds / total.inMicroseconds;
  return (from + (to - from) * t).clamp(0.0, 1.0);
}
