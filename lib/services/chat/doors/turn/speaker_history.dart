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

import 'package:crypto/crypto.dart';

import 'package:front_porch_ai/models/models.dart';
import '../../group_member_realism.dart';

/// A per-turn view of source messages. Identity keeps the view aligned if
/// hydration prepends older rows while the prompt is being assembled.
class SpeakerHistory {
  SpeakerHistory({
    required this.speakerId,
    this.sessionId = '',
    this.member,
    required this.messages,
    required List<bool> visible,
    List<bool> common = const [],
    this.splitShared = false,
  }) : _visible = Set<ChatMessage>.identity(),
       _common = Set<ChatMessage>.identity() {
    for (var i = 0; i < messages.length && i < visible.length; i++) {
      if (visible[i]) {
        _visible.add(messages[i]);
        if (i < common.length && common[i]) _common.add(messages[i]);
      }
    }
  }

  final String speakerId;
  final String sessionId;
  final GroupMemberRealism? member;

  // A cursor belongs to one actor and one transcript prefix. Edits,
  // alternate swipes and changes in attendance invalidate its digest.
  String prefix(int end) => sha256.convert(utf8.encode(jsonEncode([
    sessionId, speakerId, end,
    for (var p = 0; p < end; p++) if (canCite(p)) [p, _revision(p)],
  ]))).toString();

  Map? checkpoint(String lane) {
    final saved = member?.povMemory[lane];
    if (saved is! Map) return null;
    final end = saved['end'];
    if (end is! int || end < 0 || end > messages.length ||
        saved['digest'] != prefix(end)) {
      return null;
    }
    return saved;
  }

  String get recap {
    final text = checkpoint('journal')?['recap'];
    return text is String ? text : '';
  }
  final List<ChatMessage> messages;
  final Set<ChatMessage> _visible;
  final Set<ChatMessage> _common;
  final bool splitShared;
  bool isCommon(ChatMessage message) => _common.contains(message);

  bool isVisible(ChatMessage message) => _visible.contains(message);

  bool indexVisible(int index) =>
      index >= 0 && index < messages.length && isVisible(messages[index]);

  bool rangeVisible(int from, int to) {
    if (from < 0 || to < from || to >= messages.length) return false;
    for (var p = from; p <= to; p++) {
      if (!canCite(p)) return false;
    }
    return true;
  }

  // Legacy cards with no citations remain readable. Broken evidence and
  // references outside the loaded transcript cannot grant access.
  bool citationsVisible(String? raw, [String? metadata]) {
    try {
      final positions = raw == null || raw.isEmpty ? [] : jsonDecode(raw);
      if (positions is! List ||
          !positions.every((p) => p is int && canCite(p))) {
        return false;
      }
      if (metadata == null || metadata.isEmpty) return true;
      final meta = jsonDecode(metadata);
      if (meta is! Map) return false;
      if (!meta.containsKey('povSources')) return true;
      final proof = meta['povSources'];
      if (proof is! Map || proof.isEmpty || positions.isEmpty ||
          !positions.every((p) => proof.containsKey('$p'))) {
        return false;
      }
      for (final entry in proof.entries) {
        final p = int.tryParse(entry.key.toString());
        if (p == null || !canCite(p) || entry.value != _revision(p)) return false;
      }
      return true;
    } on FormatException {
      return false;
    }
  }

  String _revision(int position) {
    final m = messages[position];
    final meta = m.activeMetadata;
    return sha256.convert(utf8.encode(jsonEncode([
      sessionId, speakerId, meta?['povEvent'], m.characterId, m.sender,
      m.isUser,
      // A new take starts at index zero, then joins the original row.
      meta?['povEvent'] == null ? m.swipeIndex : 0,
      m.promptText, meta?['group_audience'],
      meta?['memory_present'],
    ]))).toString();
  }

  Map<String, String> sources(Iterable<int> positions) => {
    for (final p in positions) if (canCite(p)) '$p': _revision(p),
  };

  List<int> delivered(int start, int length) => [
    for (var i = start; i < start + length; i++) if (canCite(i)) i,
  ];

  /// Model-proposed receipts must name actual delivered transcript rows.
  /// Unlike the legacy read gate, unknown rows are not valid new evidence.
  bool canCite(int index) =>
      index >= 0 && index < messages.length &&
      _visible.contains(messages[index]) &&
      messages[index].characterId != '__director__';

  bool validPassReceipts(Iterable<int> positions, int start, int length) =>
      positions.isNotEmpty &&
      positions.every((p) => p >= start && p < start + length && canCite(p));

  List<ChatMessage> get visibleMessages => [
    for (final m in messages)
      if (_visible.contains(m)) m,
  ];
}
