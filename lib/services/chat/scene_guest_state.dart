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

import 'dart:async';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/cast_detector.dart';
import 'package:front_porch_ai/services/chat/scene_guest_director.dart';

class SceneGuestState {
  final List<String> ids = [];
  final List<CharacterCard> cards = [];

  String? pendingDeparture;

  void queueHold(CharacterCard card, {String? hostDbId}) {
    nextQueuedSpeakerId = card.dbId != null && card.dbId != hostDbId && cards.any((c) => c.dbId == card.dbId) ? card.dbId : null;
  }

  CharacterCard? resolveHold() {
    final id = nextQueuedSpeakerId;
    if (id == null) return null;
    final guest = cards.where((c) => c.dbId == id).firstOrNull;
    if (guest == null) nextQueuedSpeakerId = null;
    return guest;
  }

  CharacterCard? takeHold() {
    final guest = resolveHold();
    nextQueuedSpeakerId = null;
    return guest;
  }

  String? nextQueuedSpeakerId;

  String? pendingPickerFilter;
  bool pendingPickerFull = false;

  String? activityStatus;
  bool activityIsError = false;
  bool activityAtComposer = false;
  Timer? statusClearTimer;

  bool busy = false;

  String? avatarEvictPath;

  CharacterCard? exitUndoGuest;
  ChatMessage? exitUndoMessage;
  String? _exitUndoOfferName;
  String? get exitUndoOfferName => _exitUndoOfferName;

  set exitUndoOfferName(String? name) {
    _exitUndoOfferName = name;
    if (name != null) exitUndoName = name;
  }

  String? exitUndoName;

  bool exitUndoUserStep = false;

  CharacterCard? pendingMemberExit;

  SceneGuestDirector? director;

  int turnsSinceCastScan = 0;

  DetectedCharacter? pendingDetection;

  final Set<String> offeredOrIgnoredNames = {};

  CastDetector? castDetector;

  bool resolving = false;
  bool resolvePending = false;
}
