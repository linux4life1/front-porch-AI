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

import 'package:flutter/foundation.dart' show immutable;

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/appearance_options.dart';

@immutable
class MoodLook {
  const MoodLook(this.level, this.drama);

  factory MoodLook.of(StorageService storage) => storage.realismSettings.realismAllowed
      ? MoodLook(storage.appearance.moodOnCharacter, storage.appearance.moodDrama)
      : off;

  static const MoodLook off = MoodLook(MoodOnCharacter.off, kMoodDramaDefault);

  final MoodOnCharacter level;
  final double drama;

  bool get portraitOn => level.portraitOn;

  bool get bubblesOn => level.bubblesOn;

  @override
  bool operator ==(Object other) => other is MoodLook && other.level == level && other.drama == drama;

  @override
  int get hashCode => Object.hash(level, drama);
}
