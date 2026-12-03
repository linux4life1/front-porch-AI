// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Condition skins made real (living-worlds.md §3, phase 2 step ④): a custom
// climate may RENAME a condition ("rain" → "Dust Squall"), and the rename
// carries a mandatory stance that drives CODE-OWNED behavior text — the
// safety net that stops acid rain being danced in. Pure helpers shared by
// the prompt injection, the sidebar chip, and the web facade, so every
// surface renames identically (parity by construction). Words only — the
// prompt contract holds for skinned weather too.

import 'package:front_porch_ai/services/chat/weather_biomes.dart';
import 'package:front_porch_ai/services/chat/weather_engine.dart';
import 'package:front_porch_ai/services/chat/weather_segments.dart';

ConditionSkin? skinFor(Biome biome, WeatherCondition c) {
  final skin = biome.conditionSkin[c.name];
  if (skin == null || skin.label.trim().isEmpty) return null;
  return skin;
}

String skinnedConditionLabel(Biome biome, WeatherCondition c) {
  final skin = skinFor(biome, c);
  if (skin != null) return skin.label.trim();
  return switch (c) {
    WeatherCondition.clear => 'Clear',
    WeatherCondition.cloudy => 'Partly cloudy',
    WeatherCondition.overcast => 'Overcast',
    WeatherCondition.fog => 'Foggy',
    WeatherCondition.rain => 'Rain',
    WeatherCondition.storm => 'Storm',
    WeatherCondition.snow => 'Snow',
  };
}

String skinnedEmoji(Biome biome, WeatherCondition c) {
  final skin = skinFor(biome, c);
  final e = skin?.emoji?.trim();
  return (e != null && e.isNotEmpty) ? e : WeatherEngine.emoji(c);
}

String skinnedChipLabel(SegmentWeather w, Biome biome, {required bool fahrenheit}) {
  final skin = skinFor(biome, w.condition);
  if (skin == null) return WeatherSegments.label(w, fahrenheit: fahrenheit);
  return '${skin.label.trim()} · '
      '${WeatherSegments.formatTemp(w.tempC, fahrenheit: fahrenheit)}';
}

String? stanceLine(WeatherStance s) => switch (s) {
  WeatherStance.pleasant || WeatherStance.ordinary => null,
  WeatherStance.harsh =>
    'It is rough out in this — being outside is unpleasant and people cut '
        'it short.',
  WeatherStance.dangerous =>
    'Being caught out in this is genuinely harmful; characters shelter, '
        'and going outside is a deliberate risk.',
  WeatherStance.deadly =>
    'Exposure to this kills. Nobody goes out unprotected, and shelter is '
        'the only sane plan.',
};

String? _cappedFlavour(ConditionSkin skin) {
  final f = skin.flavour?.trim();
  if (f == null || f.isEmpty) return null;
  return f.length > 140 ? f.substring(0, 140).trimRight() : f;
}

String skinnedProse(SegmentWeather w, Biome biome) {
  final skin = skinFor(biome, w.condition);
  if (skin == null) return WeatherSegments.prose(w);

  final label = skin.label.trim();
  final when = switch (w.segment) {
    DaySegment.morning => 'this morning',
    DaySegment.afternoon => 'this afternoon',
    DaySegment.evening => 'this evening',
    DaySegment.night => 'tonight',
  };
  final parts = <String>[];
  final behaviour = stanceLine(skin.stance);
  final dangerous = skin.stance == WeatherStance.dangerous || skin.stance == WeatherStance.deadly;
  if (!dangerous) {
    parts.add('Outside it is ${WeatherSegments.dressCue(w.day.temp)}.');
  }
  parts.add('$label $when.');
  final flavour = _cappedFlavour(skin);
  if (flavour != null) parts.add(flavour);
  if (behaviour != null) parts.add(behaviour);
  return parts.join(' ');
}

String skinnedTransition(SegmentWeather prev, SegmentWeather now, Biome biome) {
  if (prev.condition == now.condition) return '';
  final prevSkin = skinFor(biome, prev.condition);
  final nowSkin = skinFor(biome, now.condition);
  if (prevSkin == null && nowSkin == null) {
    return WeatherSegments.transition(prev, now);
  }
  final from = skinnedConditionLabel(biome, prev.condition);
  final to = skinnedConditionLabel(biome, now.condition);
  return 'The $from has given way to $to since earlier.';
}

String skinnedForeshadow(DailyWeather today, DailyWeather tomorrow, Biome biome) {
  if (tomorrow.condition != today.condition) {
    final skin = skinFor(biome, tomorrow.condition);
    if (skin != null) {
      final label = skin.label.trim();
      if (skin.stance == WeatherStance.dangerous || skin.stance == WeatherStance.deadly) {
        return 'The signs say the $label comes tomorrow — whatever matters '
            'outside happens today, and cover is arranged before it arrives.';
      }
      return 'The signs point to $label tomorrow.';
    }
  }
  return WeatherEngine.foreshadow(today, tomorrow);
}
