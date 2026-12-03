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

import 'package:front_porch_ai/services/chat/weather_engine.dart';

class MoodBaseline {
  final int offset;

  final List<String> causes;

  const MoodBaseline({required this.offset, required this.causes});

  static const neutral = MoodBaseline(offset: 0, causes: []);

  bool get isNeutral => offset == 0 || causes.isEmpty;

  String get summary {
    if (isNeutral) return '';
    final head = offset <= -3
        ? 'running on empty'
        : offset < 0
        ? 'not at their best'
        : offset >= 3
        ? 'in good form'
        : 'in decent spirits';
    return '$head — ${causes.join(', ')}';
  }

  String get injection {
    if (isNeutral) return '';
    return '[Before this conversation started, ${causes.join(' and ')}. '
        'Let it colour their tone — shorter, warmer, more distracted as fits — '
        'but do NOT raise it as a topic or invent an incident to explain it. '
        'It is simply how their day has gone.]';
  }

  Map<String, dynamic> toJson() => {'offset': offset, 'causes': causes};

  static MoodBaseline? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final o = raw['offset'];
    final c = raw['causes'];
    if (o is! num) return null;
    return MoodBaseline(
      offset: o.toInt().clamp(-3, 3),
      causes: [
        for (final e in c is List ? c : const [])
          if (e is String && e.trim().isNotEmpty) e.trim(),
      ],
    );
  }
}

MoodBaseline deriveMoodBaseline({Map<String, int> needs = const {}, String timeOfDay = '', DailyWeather? weather}) {
  var offset = 0;
  final causes = <String>[];

  void need(String key, int threshold, String cause, int weight) {
    final v = needs[key];
    if (v == null || v > threshold) return;
    causes.add(cause);
    offset += weight;
  }

  need('energy', 25, 'they are exhausted', -2);
  need('hunger', 25, 'they have not eaten', -1);
  need('comfort', 20, 'they ache', -1);
  need('social', 15, 'they have been alone too long', -1);
  need('hygiene', 15, 'they feel unclean', -1);

  final energy = needs['energy'];
  final fun = needs['fun'];
  if (energy != null && energy >= 90 && (fun == null || fun >= 70)) {
    causes.add('they slept well');
    offset += 2;
  }

  if (timeOfDay == 'night' || timeOfDay == 'dawn') {
    causes.add('it is the middle of the night');
    offset -= 1;
  }

  if (weather != null) {
    const rough = {WeatherCondition.storm, WeatherCondition.rain, WeatherCondition.snow, WeatherCondition.fog};
    if (rough.contains(weather.condition)) {
      causes.add('the weather has been miserable');
      offset -= 1;
    } else if (weather.condition == WeatherCondition.clear &&
        (weather.temp == TempBand.mild || weather.temp == TempBand.warm)) {
      causes.add('it is a beautiful day');
      offset += 1;
    }
  }

  if (causes.isEmpty) return MoodBaseline.neutral;
  return MoodBaseline(offset: offset.clamp(-3, 3), causes: causes);
}
