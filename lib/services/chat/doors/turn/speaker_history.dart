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

import 'dart:convert';

import 'package:front_porch_ai/models/models.dart';

/// A per-turn view of source messages. Identity keeps the view aligned if
/// hydration prepends older rows while the prompt is being assembled.
class SpeakerHistory {
  SpeakerHistory({
    required this.speakerId,
    required this.messages,
    required List<bool> visible,
  }) : _visible = Set<ChatMessage>.identity() {
    for (var i = 0; i < messages.length && i < visible.length; i++) {
      if (visible[i]) _visible.add(messages[i]);
    }
  }

  final String speakerId;
  final List<ChatMessage> messages;
  final Set<ChatMessage> _visible;

  bool isVisible(ChatMessage message) => _visible.contains(message);

  bool indexVisible(int index) =>
      index < 0 ||
      index >= messages.length ||
      _visible.contains(messages[index]);

  /// True unless a loaded row inside [from]..[to] is known missed. Positions
  /// outside the loaded window are unknown and stay readable.
  bool rangeVisible(int from, int to) {
    for (var p = from; p <= to; p++) {
      if (!indexVisible(p)) return false;
    }
    return true;
  }

  /// Cited-message JSON from journal cards and growth rings. Unparsable or
  /// empty citations carry no established missed position and stay readable.
  bool citationsVisible(String? sourceMessageIdsJson) {
    final raw = sourceMessageIdsJson;
    if (raw == null || raw.isEmpty) return true;
    final List<dynamic> parsed;
    try {
      parsed = jsonDecode(raw) as List<dynamic>;
    } catch (_) {
      return true;
    }
    for (final e in parsed) {
      if (e is num && !indexVisible(e.toInt())) return false;
    }
    return true;
  }

  List<ChatMessage> get visibleMessages => [
    for (final m in messages)
      if (_visible.contains(m)) m,
  ];
}
