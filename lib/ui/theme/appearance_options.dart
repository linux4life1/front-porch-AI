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

enum AppThemeMode {
  dark('dark', 'Dark'),
  light('light', 'Light'),
  system('system', 'Match system');

  const AppThemeMode(this.key, this.label);

  final String key;
  final String label;

  static AppThemeMode fromKey(String? key) => values.firstWhere((m) => m.key == key, orElse: () => dark);
}

enum UiFont {
  inter('inter', 'Inter', 'Inter'),
  system('system', 'System', null),
  atkinson('atkinson', 'Atkinson', 'Atkinson Hyperlegible Next'),
  literata('literata', 'Literata', 'Literata');

  const UiFont(this.key, this.label, this.fontFamily);

  final String key;
  final String label;

  final String? fontFamily;

  static UiFont fromKey(String? key) => values.firstWhere((f) => f.key == key, orElse: () => inter);
}

enum UiCorners {
  sharp('sharp', 'Sharp', 0.25),
  standard('default', 'Default', 1),
  round('round', 'Round', 1.6);

  const UiCorners(this.key, this.label, this.scale);

  final String key;
  final String label;

  final double scale;

  static UiCorners fromKey(String? key) => values.firstWhere((c) => c.key == key, orElse: () => standard);
}

enum AmbientScene {
  off('off', 'Off'),
  tint('tint', 'Tint only'),
  effects('effects', 'Tint and effects');

  const AmbientScene(this.key, this.label);

  final String key;
  final String label;

  static AmbientScene fromKey(String? key) => values.firstWhere((s) => s.key == key, orElse: () => off);
}

enum MoodOnCharacter {
  off('off', 'Off'),
  portrait('portrait', 'Portrait and needs'),
  all('all', 'Portrait, needs and bubbles');

  const MoodOnCharacter(this.key, this.label);

  final String key;
  final String label;

  bool get portraitOn => this != off;

  bool get bubblesOn => this == all;

  static MoodOnCharacter fromKey(String? key) => values.firstWhere((s) => s.key == key, orElse: () => off);
}

const double kMoodDramaMin = 0.4;
const double kMoodDramaMax = 1.6;
const double kMoodDramaDefault = 1.0;
