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

import 'package:front_porch_ai/services/storage/settings/generation_settings.dart';

const int kMaxLocalServerStops = 16;

List<String> buildPrioritizedStops({
  required List<String> configured,
  required String userName,
  bool impersonating = false,
  List<String> characterNames = const [],
  String? continueSpeakerName,
}) {
  final ordered = <String>{};

  if (!impersonating) {
    ordered.add('\nUser:');
    final trimmedName = userName.trim();
    if (trimmedName.isNotEmpty) ordered.add('\n$trimmedName:');
  }

  const defaults = GenerationSettings.kDefaultStopSequences;
  for (final s in configured) {
    if (!defaults.contains(s)) ordered.add(s);
  }

  for (final name in characterNames) {
    if (continueSpeakerName != null && name == continueSpeakerName) continue;
    ordered.add('\n$name:');
  }

  for (final s in configured) {
    if (defaults.contains(s)) ordered.add(s);
  }

  return ordered.toList();
}
