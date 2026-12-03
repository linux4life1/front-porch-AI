// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Per-card Discussion opt-in. The hub/API field is not deployed yet — this
// is the client-side store the detail page, upload draft, and mock client
// read. Default is OFF (omitted / missing => false).
//
// Field name (sketch for a future hub column, same shape as `nsfw`):
//   commentsEnabled: bool  // default false
//
// Sent on upload/update as payload['commentsEnabled']. Parsed on
// StoopCardDetail / StoopCharacter when/if the API echoes it. Live owner
// kill-switch writes [_live] only — comment rows stay in the mock DB.

import 'package:flutter/foundation.dart' show visibleForTesting;

class StoopCommentsOptIn {
  StoopCommentsOptIn();

  static final StoopCommentsOptIn instance = StoopCommentsOptIn();

  final Map<String, bool> _published = {};
  final Map<String, bool> _live = {};

  bool published(String cardId, {bool fromCard = false}) => _published[cardId] ?? fromCard;

  bool live(String cardId, {bool fromCard = false}) => _live[cardId] ?? published(cardId, fromCard: fromCard);

  void setPublished(String cardId, bool value) {
    if (cardId.isEmpty) return;
    _published[cardId] = value;
    _live[cardId] = value;
  }

  void setLive(String cardId, bool value) {
    if (cardId.isEmpty) return;
    _live[cardId] = value;
  }

  @visibleForTesting
  void reset() {
    _published.clear();
    _live.clear();
  }
}
