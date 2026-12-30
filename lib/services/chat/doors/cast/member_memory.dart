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

import 'package:uuid/uuid.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_deps.dart';
import 'package:front_porch_ai/services/chat/at_mention_text.dart';
import 'package:front_porch_ai/services/chat/scene_guest_director.dart';
import 'package:front_porch_ai/services/chat/doors/cast/away_pulse_runner.dart';
import 'package:front_porch_ai/services/chat/group_memory.dart';
import 'package:front_porch_ai/services/chat/presence_derive.dart';

class MemberMemory {
  MemberMemory(this._away, this._d);

  final AwayPulseRunner _away;
  final CastDeps _d;

  List<CharacterCard> get _library =>
      _d.characters()?.characters ?? const <CharacterCard>[];

  String keyFor(CharacterCard card) => memoryKeyFor(card, _library);

  Set<String> rosterKeys() => {
    if (_d.session.activeGroup != null)
      for (final c in _d.session.groupCharacters) keyFor(c),
  };

  Set<String> presentKeys({CharacterCard? speaker}) {
    final out = <String>{};
    for (final c in _d.session.groupCharacters) {
      final where = _away.groupMemberPresence(_d.characterIdFor(c));
      if (where == null || !groupTurnSkips(where)) out.add(keyFor(c));
    }
    if (speaker != null) out.add(keyFor(speaker));
    return out;
  }

  void stamp(ChatMessage msg, {CharacterCard? speaker, bool private = false}) {
    if (_d.session.activeGroup == null) return;
    final meta = msg.activeMetadata ?? <String, dynamic>{};
    if (private && speaker != null) {
      meta[kMemoryPresentMeta] = [keyFor(speaker)];
      meta[kGroupAudienceMeta] = [_d.characterIdFor(speaker)];
      meta['povEvent'] = const Uuid().v4();
      msg.activeMetadata = meta;
      return;
    }
    meta[kMemoryPresentMeta] = presentKeys(speaker: speaker).toList()..sort();
    if (_d.storage.memorySettings.groupPresenceContextEnabled) {
      meta.putIfAbsent('povEvent', () => const Uuid().v4());
      meta[kGroupAudienceMeta] = [
        for (final c in _d.session.groupCharacters)
          if (_isPresent(c) ||
              (speaker != null &&
                  _d.characterIdFor(c) == _d.characterIdFor(speaker)))
            _d.characterIdFor(c),
      ]..sort();
    }
    msg.activeMetadata = meta;
  }

  bool _isPresent(CharacterCard card) {
    final where = _away.groupMemberPresence(_d.characterIdFor(card));
    return where == null || !groupTurnSkips(where);
  }

  /// Intersect existing views for layout only. Unstamped history can be
  /// readable by everyone, but after a private event it inherits that
  /// audience. Never infer a new receipt or widen any speaker's view.
  List<bool> commonAudience() {
    final cast = _d.session.groupCharacters;
    final common = [
      for (final message in _d.session.messages)
        cast.isNotEmpty &&
            message.characterId != '__director__' &&
            message.activeMetadata?['povHidden'] == null,
    ];
    for (final speaker in cast) {
      final visible = speakerVisibility(speaker);
      for (var i = 0; i < common.length; i++) {
        if (!visible[i]) common[i] = false;
      }
    }
    return common;
  }

  // Disabling future cutaways must not make a saved private one public.
  bool get needsView =>
      _d.session.activeGroup != null &&
      (_d.storage.memorySettings.groupPresenceContextEnabled || _d.session.messages.any((m) => m.isPrivateCutaway));

  /// Original transcript positions are retained, including unknown old rows.
  List<bool> speakerVisibility(CharacterCard speaker, {bool privateScene = false}) {
    final id = _d.characterIdFor(speaker);
    final key = keyFor(speaker);
    final uniqueKey = _d.session.groupCharacters.where((c) => keyFor(c) == key).length == 1;
    final enforcePresence = privateScene || _d.storage.memorySettings.groupPresenceContextEnabled;
    final uniqueId = id.isNotEmpty && _d.session.groupCharacters.where((c) => _d.characterIdFor(c) == id).length == 1;
    bool? last;
    final visible = <bool>[];
    for (final message in _d.session.messages) {
      final meta = message.activeMetadata;
      final audience = meta?[kGroupAudienceMeta];
      final legacy = meta?[kMemoryPresentMeta];
      if (message.isPrivateCutaway) {
        // Portable transcripts can lack local receipts. Do not inherit the
        // preceding audience, or pass this private audience on to a scene.
        final hidden = meta?['povHidden'];
        visible.add(
          uniqueId &&
              message.characterId == id &&
              (audience is! List || audience.contains(id)) &&
              !(hidden is Map && hidden.containsKey(id)),
        );
        continue;
      }
      if (!enforcePresence) {
        visible.add(true);
        continue;
      }
      if (audience is List) {
        last = audience.contains(id);
      } else if (legacy is List) {
        last = uniqueKey ? legacy.contains(key) : null;
      }
      final hidden = meta?['povHidden'];
      final exclusions = hidden is Map ? hidden[id] : null;
      visible.add((last ?? true) && !(exclusions is List && exclusions.isNotEmpty));
    }
    return visible;
  }

  /// A direct return grants only its own user line, once the selected speaker
  /// is known. The receipt survives a failed reply once the return occurred.
  bool acceptInvitationFor(
    CharacterCard speaker, {
    required bool returningByAddress,
    required bool enabled,
  }) {
    if (!enabled ||
        _d.session.activeGroup == null ||
        _d.session.messages.isEmpty) {
      return false;
    }
    final msg = _d.session.messages.last;
    if (!msg.isUser) return false;
    final target = SceneGuestDirector.atMentionedCard(
      _d.session.groupCharacters,
      AtMentionText.routingText(msg),
    );
    final id = _d.characterIdFor(speaker);
    if (target == null ||
        _d.characterIdFor(target) != id ||
        !returningByAddress && !_isPresent(speaker)) {
      return false;
    }
    final meta = msg.activeMetadata;
    final raw = meta?[kGroupAudienceMeta];
    if (raw is! List || raw.contains(id)) return false;
    final next = Map<String, dynamic>.from(meta!);
    next[kGroupAudienceMeta] = [...raw, id]..sort();
    msg.activeMetadata = next;
    return true;
  }
}
