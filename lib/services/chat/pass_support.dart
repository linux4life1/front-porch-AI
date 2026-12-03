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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/tool_verdict_stamp.dart';
import 'package:front_porch_ai/services/services.dart' show OneShotMode;
import 'package:front_porch_ai/services/storage/storage.dart' show ToolVerdictSettings;
import 'package:front_porch_ai/utils/utils.dart' show namesUnknownLocalModel;

export 'package:front_porch_ai/services/chat/pass_support/structured_eval_fire.dart';

List<CharacterCard> resolvePassOwners({
  required List<ChatMessage> window,
  required GroupChat? group,
  required List<CharacterCard> members,
  required CharacterCard? active,
  required String Function(CharacterCard) idOf,
  List<CharacterCard> guests = const [],
}) {
  if (group == null) {
    final owners = <CharacterCard>[?active];
    final activeId = active == null ? null : idOf(active);
    for (final guest in guests) {
      final gid = idOf(guest);
      if (gid.isEmpty || gid == activeId) continue;
      final spoke = window.any((m) => !m.isUser && m.characterId == gid);
      if (spoke) owners.add(guest);
    }
    return owners;
  }
  final owners = <CharacterCard>[];
  final seen = <String>{};
  for (final m in window) {
    if (m.isUser || m.characterId == '__director__') continue;
    final id = m.characterId;
    if (id == null || id.isEmpty || seen.contains(id)) continue;
    for (final c in members) {
      if (idOf(c) == id) {
        owners.add(c);
        seen.add(id);
        break;
      }
    }
  }
  if (owners.isEmpty) {
    if (active != null && members.contains(active)) return [active];
  }
  return owners;
}

enum ToolCallSupport { untested, supported, unsupported }

typedef StudioToolCheck = ({ToolCallSupport support, bool testing, bool backendReady});

String evalBackendIdentityFor({
  required String backendName,
  required String remoteApiUrl,
  required String remoteModelName,
  required String? modelPath,
}) => '$backendName|${remoteApiUrl.trim()}|$remoteModelName|${modelPath ?? ''}';

bool resolveOneShotMode({
  required OneShotMode mode,
  required bool isLocal,
  required ToolCallSupport toolSupport,
  bool callMode = false,
  bool preferTextEvals = false,
}) {
  final toolsInUse = !preferTextEvals && toolSupport == ToolCallSupport.supported;
  return switch (mode) {
    OneShotMode.on => true,
    OneShotMode.off => callMode && !isLocal && toolsInUse,
    OneShotMode.auto => !isLocal && toolsInUse,
  };
}

class ToolTransportProbe extends ChangeNotifier {
  ToolVerdictSettings? store;

  final Map<String, bool> _verdicts = {};
  final Set<String> _skipThisSend = {};
  final Map<String, int> _consecutiveInconclusive = {};
  final Set<String> _pausedUntilPing = {};
  bool _inUserSend = false;

  String Function(String identity)? stampFor;

  bool? _verdictFor(String id) {
    final run = _verdicts[id];
    if (run != null) return run;
    final kept = store?.verdictFor(id);
    if (kept == false && !_keptNoStands(id)) return null;
    return kept;
  }

  bool _keptNoStands(String id) {
    final now = stampFor?.call(id);
    if (now == null) return true;
    return toolVerdictStampHolds(store?.stampFor(id) ?? '', now);
  }

  bool _keepable(String id) => !namesUnknownLocalModel(id);

  bool isXmlOnly(String backendIdentity) => _verdictFor(backendIdentity) == false;

  bool isKept(String backendIdentity) =>
      !_verdicts.containsKey(backendIdentity) && _verdictFor(backendIdentity) != null;

  bool isPausedUntilPing(String backendIdentity) => _pausedUntilPing.contains(backendIdentity);

  bool isSkippedThisSend(String backendIdentity) => _skipThisSend.contains(backendIdentity);

  void markXmlOnly(String backendIdentity) {
    if (_verdictFor(backendIdentity) == false) return;
    _verdicts[backendIdentity] = false;
    if (_keepable(backendIdentity)) {
      store?.remember(backendIdentity, false, stamp: stampFor?.call(backendIdentity) ?? '');
    }
    notifyListeners();
  }

  bool shouldFireTools(String id, {required bool preferTextEvals}) {
    if (preferTextEvals) return false;
    return shouldPostAfterIdle(id);
  }

  bool shouldPostAfterIdle(String id) {
    if (isXmlOnly(id)) return false;
    if (_pausedUntilPing.contains(id)) return false;
    if (_inUserSend && _skipThisSend.contains(id)) return false;
    return true;
  }

  void beginUserSend() {
    _inUserSend = true;
    _skipThisSend.clear();
  }

  void endUserSend(String id) {
    if (_skipThisSend.contains(id)) {
      final n = (_consecutiveInconclusive[id] ?? 0) + 1;
      _consecutiveInconclusive[id] = n;
      if (n >= 2) {
        _pausedUntilPing.add(id);
        notifyListeners();
      }
    } else {
      _consecutiveInconclusive[id] = 0;
    }
    _skipThisSend.clear();
    _inUserSend = false;
  }

  void noteInconclusive(String id) {
    final wasEmpty = _skipThisSend.isEmpty;
    _skipThisSend.add(id);
    if (wasEmpty) notifyListeners();
  }

  void markSupported(String backendIdentity) {
    _consecutiveInconclusive[backendIdentity] = 0;
    _skipThisSend.remove(backendIdentity);
    if (_verdictFor(backendIdentity) == true) return;
    _verdicts[backendIdentity] = true;
    if (_keepable(backendIdentity)) store?.remember(backendIdentity, true);
    notifyListeners();
  }

  void reset(String backendIdentity) {
    final droppedVerdict = (_verdicts.remove(backendIdentity) != null) | (store?.forget(backendIdentity) ?? false);
    final droppedSkip = _skipThisSend.remove(backendIdentity);
    final droppedPause = _pausedUntilPing.remove(backendIdentity);
    final droppedConsecutive = _consecutiveInconclusive.remove(backendIdentity) != null;
    if (droppedVerdict | droppedSkip | droppedPause | droppedConsecutive) {
      notifyListeners();
    }
  }

  ToolCallSupport supportFor(String backendIdentity) => switch (_verdictFor(backendIdentity)) {
    true => ToolCallSupport.supported,
    false => ToolCallSupport.unsupported,
    null => ToolCallSupport.untested,
  };
}
