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

class TtsVoiceInfo {
  final String id;
  final String name;
  // Preserve the undecorated name when a picker disambiguates a collision.
  final String? originalName;
  final String gender;
  final String language;
  final String engine; // 'kokoro', 'openai', 'piper'

  const TtsVoiceInfo({required this.id, required this.name, required this.gender, required this.language, required this.engine, this.originalName});
}

/// A picker can contain voices from both the active engine and a saved
/// ZONOS3 library. Reserve even the names that already look like labels.
List<TtsVoiceInfo> characterVoiceChoices(List<TtsVoiceInfo> voices) {
  String key(String text) => text.trim().toLowerCase();
  final counts = <String, int>{};
  for (final voice in voices) {
    counts.update(key(voice.name), (n) => n + 1, ifAbsent: () => 1);
  }
  final used = counts.keys.toSet();
  return voices.map((v) {
    if (counts[key(v.name)] == 1) return v;
    // Prefix the source so a narrow control cannot truncate the distinction.
    final origin = v.id.startsWith('zonos-ref-') ? 'Local' : v.engine;
    var label = '$origin · ${v.name}';
    for (var n = 2; !used.add(key(label)); n++) {
      label = '$origin $n · ${v.name}';
    }
    return TtsVoiceInfo(id: v.id, name: label, originalName: v.originalName ?? v.name, gender: v.gender, language: v.language, engine: v.engine);
  }).toList();
}
