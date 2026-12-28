// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../models/models.dart';
import '../chat_service.dart';
import 'scenario_turn.dart';

/// Only an explicit confirmation can cross from audio into a character turn.
Future<void> inviteCastRole(ChatService chat, ScenarioTurn turn, VoiceRole role) async {
  if (!turn.current || chat.isTurnBusy || chat.isGuestBusy) throw StateError('Wait for the turn to finish and reopen Cast voices.');
  bool matches(String name) => role.names.contains(name.trim().toLowerCase());
  final existing = chat.cast.where((p) => matches(p.name)).toList();
  if (existing.isNotEmpty) throw StateError('Already in the scene. Use Promote on the guest to give them a full role.');
  final options = chat.joinableGuestCharacters.where((c) => matches(c.name) && !c.isScenarioCard).toList();
  if (options.length > 1) throw StateError('Several cards match. Use /join to choose the right one.');
  if (options.isEmpty) {
    throw StateError('No matching library card. Use /create ${role.name}: a guest in this scene, then Promote from the roster.');
  }
  await chat.joinSceneGuest(options.single);
  if (chat.guestActivityIsError) throw StateError(chat.guestActivityStatus ?? 'Could not invite this guest.');
}
