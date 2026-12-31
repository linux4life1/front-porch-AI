// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/group_realism_store.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';
import 'package:front_porch_ai/services/chat/nsfw_service.dart';
import 'package:front_porch_ai/services/chat/relationship_service.dart';
import 'package:front_porch_ai/services/chat/session_state.dart';
import 'package:front_porch_ai/services/chat/time_service.dart';
import 'package:front_porch_ai/services/storage/settings/realism_settings.dart';

class RealismScope {
  const RealismScope.of({
    required this.session,
    this.turnTranscript,
    required this.observerMode,
    required this.realismEnabled,
    this.realismEnabledFor,
    required this.needsSimEnabled,
    required this.realismSettings,
    required this.clockRunning,
    required this.characterIdFor,
    required this.groups,
    required this.needs,
    required this.relationship,
    required this.nsfw,
    required this.time,
    required this.pending,
    required this.setPending,
    required this.emotion,
    required this.setEmotion,
    required this.intensity,
    required this.setIntensity,
    required this.cause,
    required this.setCause,
    required this.heldTurns,
    required this.setHeldTurns,
    required this.saveChat,
    required this.notify,
  });

  final ChatSessionState session;
  final List<ChatMessage>? Function()? turnTranscript;

  // Use only for speaker-facing judgments. Stamps and memory citations
  // still refer to the original positions in the shared transcript.
  List<ChatMessage> get speakerMessages => turnTranscript?.call() ?? session.messages;

  final bool Function() observerMode;

  final bool Function() realismEnabled;

  final bool Function(String? memberId)? realismEnabledFor;

  final bool Function() needsSimEnabled;
  final RealismSettings Function() realismSettings;

  final bool Function() clockRunning;
  final String Function(CharacterCard) characterIdFor;
  final GroupRealismStore groups;
  final NeedsSimulation Function() needs;
  final RelationshipService Function() relationship;
  final NsfwService Function() nsfw;
  final TimeService Function() time;

  final Map<String, dynamic>? Function() pending;
  final void Function(Map<String, dynamic>?) setPending;
  final String Function() emotion;
  final void Function(String) setEmotion;
  final String Function() intensity;
  final void Function(String) setIntensity;

  final String Function() cause;
  final void Function(String) setCause;
  final int Function() heldTurns;
  final void Function(int) setHeldTurns;
  final Future<void> Function() saveChat;
  final void Function() notify;
}
