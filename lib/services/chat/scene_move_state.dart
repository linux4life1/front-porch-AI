// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Slice 6: the state half of confirmed scene moves — where the clock judge's
// arrival answer waits for the author. The service NEVER applies a move;
// this object holds the offer, remembers declines for the CURRENT setting
// only, and is emptied the moment the Setting changes (a declined Tea Rooms
// under one setting must be offerable again once the scene has moved,
// because arrival is re-judged from a new place).

import 'scene_mint_state.dart';

class PendingPlaceMove {
  const PendingPlaceMove({required this.id, required this.name});
  final String id;
  final String name;
}

class SceneMoveState {
  PendingPlaceMove? pending;

  final SceneMintState mints = SceneMintState();

  final Set<String> _declined = {};
  String? _declineScope;

  bool isDeclined(String id) => _declined.contains(id);

  void decline(String id, String? currentSettingId) {
    if (_declineScope != currentSettingId) {
      _declined.clear();
      _declineScope = currentSettingId;
    }
    _declined.add(id);
    pending = null;
  }

  void settingChanged() {
    _declined.clear();
    _declineScope = null;
    pending = null;
  }

  void reset() {
    pending = null;
    _declined.clear();
    _declineScope = null;
    mints.reset();
  }
}
